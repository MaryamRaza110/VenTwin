
import 'dart:async';
import 'dart:convert';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'mqtt_service.dart';

class VenTwinDashboardScreen extends StatefulWidget {
  final MqttService mqtt;
  final String email;

  const VenTwinDashboardScreen({
    super.key,
    required this.mqtt,
    required this.email,
  });

  @override
  State<VenTwinDashboardScreen> createState() =>
      _VenTwinDashboardScreenState();
}

class _VenTwinDashboardScreenState
    extends State<VenTwinDashboardScreen>
    with SingleTickerProviderStateMixin {
  late final MqttService _mqtt = widget.mqtt;

  final PageController _pageController = PageController();
  final math.Random _random = math.Random();

  bool _isConnected = false;
  bool _isConnecting = false;
  bool _isLoadingRooms = false;
  bool _isSimulating = false;

  bool _realFanOn = false;
  bool? _requestedFanState;

  double _realTemperature = 0;
  double _realHumidity = 0;

  String _buttonStatus = 'NOT PRESSED';
  String _controlMode = 'AUTOMATIC';

  Map<String, dynamic>? _latestRealTelemetry;
  DateTime? _lastRealSensorUpdate;

  List<Map<String, dynamic>> _roomRecords = [];
  List<String> _roomNames = ['Room 1'];

  List<double> _virtualTemperatures = [0.0];
  List<double> _virtualHumidities = [0.0];
  List<bool> _virtualFanStates = [false];

  int _currentRoomIndex = 0;
  bool _roomsLoading = true;

  // Thresholds are loaded from the latest Edit Setup record.
  double? _temperatureThreshold;
  double? _humidityThreshold;

  String? _currentUserId;
  String? _currentUserEmail;

  StreamSubscription<Map<String, dynamic>>? _telemetrySubscription;

  Timer? _mqttRetryTimer;
  Timer? _realSensorTimer;
  Timer? _roomRefreshTimer;
  Timer? _roomDebounceTimer;
  Timer? _virtualSimulationTimer;

  RealtimeChannel? _roomsChannel;
  RealtimeChannel? _editSetupChannel;

  late final AnimationController _fanController;

  bool get _isRealRoom => _currentRoomIndex == 0;

  bool get _currentFanOn {
    if (_isRealRoom) return _realFanOn;

    if (_currentRoomIndex >= _virtualFanStates.length) {
      return false;
    }

    return _virtualFanStates[_currentRoomIndex];
  }

  double get _currentTemperature {
    if (_isRealRoom) return _realTemperature;

    if (_currentRoomIndex >= _virtualTemperatures.length) {
      return 0;
    }

    return _virtualTemperatures[_currentRoomIndex];
  }

  double get _currentHumidity {
    if (_isRealRoom) return _realHumidity;

    if (_currentRoomIndex >= _virtualHumidities.length) {
      return 0;
    }

    return _virtualHumidities[_currentRoomIndex];
  }

  @override
  void initState() {
    super.initState();

    _fanController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1400),
    );

    _telemetrySubscription =
        _mqtt.dataStream.listen(_handleTelemetry);

    _loadRooms();
    _startRoomRealtimeUpdates();
    _connectMqtt();

    _mqttRetryTimer = Timer.periodic(
      const Duration(seconds: 5),
      (_) {
        if (!mounted) return;

        if (!_mqtt.isConnected && !_isConnecting) {
          _connectMqtt();
        } else if (_mqtt.isConnected && !_isConnected) {
          setState(() => _isConnected = true);
        } else if (!_mqtt.isConnected && _isConnected) {
          setState(() => _isConnected = false);
        }
      },
    );

    _realSensorTimer = Timer.periodic(
      const Duration(seconds: 10),
      (_) => _applyLatestRealSensorData(),
    );

    // Backup room refresh.
    _roomRefreshTimer = Timer.periodic(
      const Duration(seconds: 5),
      (_) => _loadRooms(showLoader: false),
    );

    // Update virtual sensor readings and automatic fan status
    // every 30 seconds.
    _virtualSimulationTimer = Timer.periodic(
      const Duration(seconds: 30),
      (_) => _runVirtualRoomSimulation(),
    );
  }

  // =====================================================
  // RANDOM SENSOR VALUES FOR VIRTUAL ROOMS
  // =====================================================

  double _randomTemperature() {
    // Random temperature between 18.0 and 34.0 Celsius.
    return 18.0 + _random.nextDouble() * 16.0;
  }

  double _randomHumidity() {
    // Random humidity between 35% and 90%.
    return 35.0 + _random.nextDouble() * 55.0;
  }

  // =====================================================
  // AUTOMATIC FAN LOGIC FOR VIRTUAL ROOMS
  // =====================================================

  bool _calculateVirtualFanState({
    required double temperature,
    required double humidity,
    required bool previousFanState,
  }) {
    final tempThreshold = _temperatureThreshold;
    final humidityThreshold = _humidityThreshold;

    // Turn ON when either configured threshold is reached.
    // Each threshold works independently.
    final temperatureReached =
        tempThreshold != null && temperature >= tempThreshold;
    final humidityReached =
        humidityThreshold != null && humidity >= humidityThreshold;

    if (temperatureReached || humidityReached) {
      return true;
    }

    // Turn OFF only after every configured measurement has
    // fallen below its hysteresis OFF threshold.
    final temperatureBelowOff = tempThreshold == null ||
        temperature <= tempThreshold - 1.0;
    final humidityBelowOff = humidityThreshold == null ||
        humidity <= humidityThreshold - 5.0;

    final hasAtLeastOneThreshold =
        tempThreshold != null || humidityThreshold != null;

    if (hasAtLeastOneThreshold &&
        temperatureBelowOff &&
        humidityBelowOff) {
      return false;
    }

    // Between ON and OFF thresholds, retain the previous state.
    return previousFanState;
  }

  // =====================================================
  // LOAD USER SETTINGS FROM LATEST EDIT SETUP
  // =====================================================

  Future<Map<String, dynamic>?> _loadLatestEditSetup(
    SupabaseClient supabase,
    User user,
  ) async {
    final response = await supabase
        .from('Edit Setup')
        .select(
          'user_id, user_email, number_of_rooms, room_names, '
          'set_temperature, set_humidity, created_at',
        )
        .eq('user_id', user.id)
        .order('created_at', ascending: false)
        .limit(1);

    if (response.isEmpty) return null;

    final setup = Map<String, dynamic>.from(response.first);

    _temperatureThreshold =
        _toDouble(setup['set_temperature']);

    _humidityThreshold =
        _toDouble(setup['set_humidity']);

    _currentUserId = user.id;

    _currentUserEmail =
        setup['user_email']?.toString().trim().isNotEmpty == true
            ? setup['user_email'].toString().trim()
            : (user.email ?? widget.email);

    debugPrint('Latest Edit Setup: $setup');
    debugPrint(
      'Temperature threshold: $_temperatureThreshold',
    );
    debugPrint(
      'Humidity threshold: $_humidityThreshold',
    );

    return setup;
  }

  // =====================================================
  // GET ROOM NAMES FROM EDIT SETUP
  // =====================================================

  List<String> _extractRoomNames(dynamic rawRoomNames) {
    dynamic value = rawRoomNames;

    if (value is String) {
      try {
        value = jsonDecode(value);
      } catch (e) {
        debugPrint('Could not decode room_names: $e');
      }
    }

    final List<String> names = [];

    if (value is List) {
      for (final item in value) {
        final name = item.toString().trim();

        if (name.isNotEmpty &&
            !names.any(
              (existing) =>
                  existing.toLowerCase() == name.toLowerCase(),
            )) {
          names.add(name);
        }
      }
    }

    return names;
  }

  // =====================================================
  // LOAD ROOMS AND CREATE MISSING DATABASE RECORDS
  //
  // PRIORITY 1: ventwin_rooms
  // PRIORITY 2: Edit Setup room_names
  // =====================================================

  Future<void> _loadRooms({
    bool showLoader = true,
  }) async {
    if (_isLoadingRooms) return;

    _isLoadingRooms = true;

    if (showLoader && mounted) {
      setState(() => _roomsLoading = true);
    }

    try {
      final supabase = Supabase.instance.client;
      final user = supabase.auth.currentUser;

      if (user == null) {
        debugPrint('No logged-in user found.');
        return;
      }

      String? previousRoomName;

      if (_currentRoomIndex >= 0 &&
          _currentRoomIndex < _roomNames.length) {
        previousRoomName = _roomNames[_currentRoomIndex];
      }

      // Load latest Edit Setup settings first so that
      // thresholds are available when new rooms are created.
      Map<String, dynamic>? setup;

      try {
        setup = await _loadLatestEditSetup(supabase, user);
      } catch (e) {
        debugPrint('Error loading Edit Setup: $e');
      }

      // -------------------------------------------------
      // 1. LOAD EXISTING ventwin_rooms RECORDS
      // -------------------------------------------------

      final response = await supabase
          .from('ventwin_rooms')
          .select(
            'id, user_id, user_email, room_name, '
            'current_temperature, current_humidity, '
            'room_fan_status, created_at',
          )
          .eq('user_id', user.id)
          .order('id', ascending: true);

      List<Map<String, dynamic>> records =
          List<Map<String, dynamic>>.from(response);

      // -------------------------------------------------
      // 2. GET ROOM NAMES FROM EDIT SETUP
      // -------------------------------------------------

      final editRoomNames = setup == null
          ? <String>[]
          : _extractRoomNames(setup['room_names']);

      final existingNames = records
          .map(
            (room) => (room['room_name'] ?? '')
                .toString()
                .trim()
                .toLowerCase(),
          )
          .where((name) => name.isNotEmpty)
          .toSet();

      // -------------------------------------------------
      // 3. INSERT MISSING ROOMS INTO ventwin_rooms
      // -------------------------------------------------

      for (final roomName in editRoomNames) {
        final normalizedName = roomName.toLowerCase().trim();

        if (existingNames.contains(normalizedName)) {
          continue;
        }

        final temperature = _randomTemperature();
        final humidity = _randomHumidity();

        final initialFanState = _calculateVirtualFanState(
          temperature: temperature,
          humidity: humidity,
          previousFanState: false,
        );

        final newRoom = {
          'user_id': user.id,
          'user_email': _currentUserEmail ?? widget.email,
          'room_name': roomName,
          'current_temperature': temperature,
          'current_humidity': humidity,
          'room_fan_status': initialFanState ? 'ON' : 'OFF',
        };

        try {
          await supabase
              .from('ventwin_rooms')
              .insert(newRoom);

          existingNames.add(normalizedName);

          debugPrint(
            'New room inserted into ventwin_rooms: $newRoom',
          );
        } catch (e) {
          debugPrint(
            'Could not insert room $roomName: $e',
          );
        }
      }

      // -------------------------------------------------
      // 4. READ ventwin_rooms AGAIN AFTER INSERTION
      // -------------------------------------------------

      final refreshedResponse = await supabase
          .from('ventwin_rooms')
          .select(
            'id, user_id, user_email, room_name, '
            'current_temperature, current_humidity, '
            'room_fan_status, created_at',
          )
          .eq('user_id', user.id)
          .order('id', ascending: true);

      records = List<Map<String, dynamic>>.from(
        refreshedResponse,
      );

      // -------------------------------------------------
      // 5. BUILD DASHBOARD ROOM DATA
      // -------------------------------------------------

      final List<String> names = [];
      final List<double> temperatures = [];
      final List<double> humidities = [];
      final List<bool> fanStates = [];

      for (int i = 0; i < records.length; i++) {
        final room = records[i];

        final roomName =
            room['room_name']?.toString().trim() ?? '';

        names.add(
          roomName.isEmpty ? 'Room ${names.length + 1}' : roomName,
        );

        double temperature =
            _toDouble(room['current_temperature']) ?? 0.0;
        double humidity =
            _toDouble(room['current_humidity']) ?? 0.0;

        final fanStatus =
            room['room_fan_status']
                ?.toString()
                .trim()
                .toUpperCase();

        bool fanOn = fanStatus == 'ON';

        // Room index 0 is the physical ESP32 room.
        // Never simulate or overwrite its sensor/fan values.
        if (i > 0) {
          final readingsWereMissing =
              room['current_temperature'] == null ||
              room['current_humidity'] == null;

          if (readingsWereMissing) {
            temperature = _randomTemperature();
            humidity = _randomHumidity();
          }

          final evaluatedFanOn = _calculateVirtualFanState(
            temperature: temperature,
            humidity: humidity,
            previousFanState: fanOn,
          );

          final evaluatedStatus = evaluatedFanOn ? 'ON' : 'OFF';
          final savedStatus = fanOn ? 'ON' : 'OFF';

          // Persist immediately when readings were initialized or
          // when the saved fan status does not match the threshold.
          if (readingsWereMissing || evaluatedStatus != savedStatus) {
            final roomId = room['id'];

            if (roomId != null) {
              try {
                await supabase
                    .from('ventwin_rooms')
                    .update({
                      'user_email': _currentUserEmail ?? widget.email,
                      'current_temperature': temperature,
                      'current_humidity': humidity,
                      'room_fan_status': evaluatedStatus,
                    })
                    .eq('id', roomId)
                    .eq('user_id', user.id);

                room['current_temperature'] = temperature;
                room['current_humidity'] = humidity;
                room['room_fan_status'] = evaluatedStatus;
                fanOn = evaluatedFanOn;

                debugPrint(
                  'Loaded virtual room ${names.last}: '
                  'temperature=$temperature, humidity=$humidity, '
                  'threshold=$_temperatureThreshold, '
                  'fan=$evaluatedStatus saved to Supabase.',
                );
              } catch (e) {
                debugPrint(
                  'Could not save automatic fan status for '
                  '${names.last}: $e',
                );
              }
            }
          } else {
            // Even when no database write is needed, use the
            // calculated state for the screen.
            fanOn = evaluatedFanOn;
          }
        }

        temperatures.add(temperature);
        humidities.add(humidity);
        fanStates.add(fanOn);
      }

      // Fallback if no room is found in either table.
      if (names.isEmpty) {
        names.add('Room 1');
        temperatures.add(0.0);
        humidities.add(0.0);
        fanStates.add(false);

        records.add({
          'id': null,
          'user_id': user.id,
          'user_email': _currentUserEmail ?? widget.email,
          'room_name': 'Room 1',
          'current_temperature': null,
          'current_humidity': null,
          'room_fan_status': 'OFF',
        });
      }

      int newCurrentIndex = 0;

      if (previousRoomName != null) {
        final index = names.indexOf(previousRoomName);

        if (index >= 0) {
          newCurrentIndex = index;
        }
      }

      if (!mounted) return;

      setState(() {
        _roomRecords = records;
        _roomNames = names;
        _virtualTemperatures = temperatures;
        _virtualHumidities = humidities;
        _virtualFanStates = fanStates;
        _currentRoomIndex = newCurrentIndex;
        _roomsLoading = false;
      });

      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted || !_pageController.hasClients) return;

        final currentPage = _pageController.page?.round();

        if (currentPage != _currentRoomIndex) {
          _pageController.jumpToPage(_currentRoomIndex);
        }
      });

      _syncFanAnimation();

      debugPrint('Dashboard rooms: $_roomNames');
      debugPrint('Dashboard room records: $_roomRecords');
    } catch (e) {
      debugPrint('Error loading rooms: $e');
    } finally {
      _isLoadingRooms = false;

      if (mounted && _roomsLoading) {
        setState(() => _roomsLoading = false);
      }
    }
  }

  // =====================================================
  // SIMULATE VIRTUAL ROOM SENSORS AND AUTOMATIC FANS
  // =====================================================

  Future<void> _runVirtualRoomSimulation() async {
    if (_isSimulating || !mounted) return;

    final user = Supabase.instance.client.auth.currentUser;

    if (user == null) return;

    if (_temperatureThreshold == null &&
        _humidityThreshold == null) {
      debugPrint(
        'Virtual automatic control waiting for saved thresholds.',
      );
      return;
    }

    if (_roomRecords.length <= 1) return;

    _isSimulating = true;

    try {
      final supabase = Supabase.instance.client;

      final updatedTemperatures =
          List<double>.from(_virtualTemperatures);

      final updatedHumidities =
          List<double>.from(_virtualHumidities);

      final updatedFanStates =
          List<bool>.from(_virtualFanStates);

      // Start from index 1 because index 0 is the
      // physical room connected to the ESP32.
      for (int i = 1; i < _roomRecords.length; i++) {
        final room = _roomRecords[i];
        final roomId = room['id'];

        if (roomId == null) continue;

        final newTemperature = _randomTemperature();
        final newHumidity = _randomHumidity();

        final previousFanState =
            i < updatedFanStates.length
                ? updatedFanStates[i]
                : false;

        final newFanState = _calculateVirtualFanState(
          temperature: newTemperature,
          humidity: newHumidity,
          previousFanState: previousFanState,
        );

        updatedTemperatures[i] = newTemperature;
        updatedHumidities[i] = newHumidity;
        updatedFanStates[i] = newFanState;

        // Update the database immediately.
        await supabase
            .from('ventwin_rooms')
            .update({
              'user_email': _currentUserEmail ?? widget.email,
              'current_temperature': newTemperature,
              'current_humidity': newHumidity,
              'room_fan_status': newFanState ? 'ON' : 'OFF',
            })
            .eq('id', roomId)
            .eq('user_id', user.id);

        debugPrint(
          'Virtual room ${_roomNames[i]} updated: '
          'Temperature=$newTemperature, '
          'Humidity=$newHumidity, '
          'Fan=${newFanState ? 'ON' : 'OFF'}',
        );
      }

      if (!mounted) return;

      setState(() {
        _virtualTemperatures = updatedTemperatures;
        _virtualHumidities = updatedHumidities;
        _virtualFanStates = updatedFanStates;

        // Keep local records consistent with the database.
        for (int i = 1; i < _roomRecords.length; i++) {
          _roomRecords[i]['current_temperature'] =
              updatedTemperatures[i];

          _roomRecords[i]['current_humidity'] =
              updatedHumidities[i];

          _roomRecords[i]['room_fan_status'] =
              updatedFanStates[i] ? 'ON' : 'OFF';
        }
      });

      _syncFanAnimation();
    } catch (e) {
      debugPrint(
        'Virtual room simulation/database update error: $e',
      );
    } finally {
      _isSimulating = false;
    }
  }

  // =====================================================
  // SUPABASE REALTIME LISTENERS
  // =====================================================

  void _startRoomRealtimeUpdates() {
    final supabase = Supabase.instance.client;
    final user = supabase.auth.currentUser;

    if (user == null) return;

    _roomsChannel = supabase
        .channel('dashboard_ventwin_rooms_${user.id}')
        .onPostgresChanges(
          event: PostgresChangeEvent.all,
          schema: 'public',
          table: 'ventwin_rooms',
          filter: PostgresChangeFilter(
            type: PostgresChangeFilterType.eq,
            column: 'user_id',
            value: user.id,
          ),
          callback: (payload) {
            debugPrint('ventwin_rooms changed.');
            _scheduleRoomRefresh();
          },
        )
        .subscribe();

    _editSetupChannel = supabase
        .channel('dashboard_edit_setup_${user.id}')
        .onPostgresChanges(
          event: PostgresChangeEvent.all,
          schema: 'public',
          table: 'Edit Setup',
          filter: PostgresChangeFilter(
            type: PostgresChangeFilterType.eq,
            column: 'user_id',
            value: user.id,
          ),
          callback: (payload) {
            debugPrint('Edit Setup changed.');
            _scheduleRoomRefresh();
          },
        )
        .subscribe();
  }

  void _scheduleRoomRefresh() {
    if (!mounted) return;

    _roomDebounceTimer?.cancel();

    _roomDebounceTimer = Timer(
      const Duration(milliseconds: 500),
      () {
        if (mounted) {
          _loadRooms(showLoader: false);
        }
      },
    );
  }

  // =====================================================
  // MQTT CONNECTION
  // =====================================================

  Future<void> _connectMqtt() async {
    if (_isConnecting || _mqtt.isConnected) return;

    _isConnecting = true;

    if (mounted) setState(() {});

    try {
      debugPrint('Attempting MQTT connection...');

      final connected = await _mqtt.connect();

      if (!mounted) return;

      setState(() => _isConnected = connected);

      debugPrint(
        connected
            ? 'MQTT connected successfully!'
            : 'MQTT connection failed.',
      );
    } catch (e) {
      debugPrint('MQTT connection error: $e');

      if (mounted) {
        setState(() => _isConnected = false);
      }
    } finally {
      _isConnecting = false;

      if (mounted) setState(() {});
    }
  }

  // =====================================================
  // RECEIVE REAL ESP32 MQTT TELEMETRY
  // =====================================================

  void _handleTelemetry(Map<String, dynamic> data) {
    if (!mounted) return;

    debugPrint('Dashboard received telemetry: $data');

    _latestRealTelemetry = Map<String, dynamic>.from(data);

    final dynamic fanValue =
        data['fan'] ?? data['fan_status'];

    final fanStatus =
        fanValue?.toString().trim().toUpperCase() ?? '';

    setState(() {
      _isConnected = true;

      if (fanStatus == 'ON' || fanStatus == 'OFF') {
        final telemetryFanState = fanStatus == 'ON';

        if (_requestedFanState != null) {
          if (telemetryFanState == _requestedFanState) {
            _requestedFanState = null;
            _realFanOn = telemetryFanState;
          }
        } else {
          _realFanOn = telemetryFanState;
        }
      }

      _buttonStatus =
          data['button']?.toString() ?? _buttonStatus;

      _controlMode =
          data['mode']?.toString() ?? _controlMode;
    });

    if (_lastRealSensorUpdate == null) {
      _applyLatestRealSensorData();
    }

    _syncFanAnimation();
  }

  // =====================================================
  // APPLY REAL MQTT SENSOR READINGS
  // =====================================================

  void _applyLatestRealSensorData() {
    if (!mounted || _latestRealTelemetry == null) return;

    final data = _latestRealTelemetry!;

    final temp = _toDouble(data['temperature']);
    final humidity = _toDouble(data['humidity']);

    if (temp == null || humidity == null) return;

    setState(() {
      _realTemperature = temp;
      _realHumidity = humidity;
      _lastRealSensorUpdate = DateTime.now();
    });
  }

  double? _toDouble(dynamic value) {
    if (value is num) return value.toDouble();

    return double.tryParse(value?.toString() ?? '');
  }

  // =====================================================
  // FAN ANIMATION
  // =====================================================

  void _syncFanAnimation() {
    if (!mounted) return;

    if (_currentFanOn) {
      if (!_fanController.isAnimating) {
        _fanController.repeat();
      }
    } else {
      _fanController.stop();
      _fanController.reset();
    }
  }

  // =====================================================
  // FAN CONTROL
  // =====================================================

  void _toggleFan() {
    if (_isRealRoom) {
      _toggleRealFan();
    } else {
      _toggleVirtualFan();
    }
  }

  // =====================================================
  // REAL FAN CONTROL THROUGH MQTT
  // =====================================================

  void _toggleRealFan() {
    if (!_mqtt.isConnected || !_isConnected) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('MQTT is not connected.'),
        ),
      );
      return;
    }

    final requestedState = !_realFanOn;

    _requestedFanState = requestedState;

    setState(() => _realFanOn = requestedState);

    _syncFanAnimation();

    try {
      _mqtt.publishFanCommand(requestedState);

      debugPrint(
        'Real fan command sent: '
        '${requestedState ? 'ON' : 'OFF'}',
      );
    } catch (e) {
      _requestedFanState = null;

      debugPrint('MQTT publishing error: $e');

      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Unable to send fan command: $e'),
          ),
        );
      }
    }
  }

  // =====================================================
  // VIRTUAL FAN MANUAL CONTROL
  // =====================================================

  void _toggleVirtualFan() {
    final index = _currentRoomIndex;

    if (index <= 0 || index >= _roomRecords.length) {
      return;
    }

    final newState = !_virtualFanStates[index];

    setState(() {
      _virtualFanStates[index] = newState;
    });

    _syncFanAnimation();

    _saveVirtualFanState(index, newState);
  }

  // =====================================================
  // SAVE VIRTUAL FAN STATUS
  // =====================================================

  Future<void> _saveVirtualFanState(
    int index,
    bool fanOn,
  ) async {
    if (index <= 0 || index >= _roomRecords.length) {
      return;
    }

    try {
      final supabase = Supabase.instance.client;
      final user = supabase.auth.currentUser;

      if (user == null) return;

      final roomId = _roomRecords[index]['id'];

      if (roomId == null) return;

      await supabase
          .from('ventwin_rooms')
          .update({
            'user_email': _currentUserEmail ?? widget.email,
            'room_fan_status': fanOn ? 'ON' : 'OFF',
          })
          .eq('id', roomId)
          .eq('user_id', user.id);

      _roomRecords[index]['room_fan_status'] =
          fanOn ? 'ON' : 'OFF';

      debugPrint(
        'Virtual room ${_roomNames[index]} fan saved: '
        '${fanOn ? 'ON' : 'OFF'}',
      );
    } catch (e) {
      debugPrint('Error saving virtual fan status: $e');

      if (!mounted) return;

      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Could not save virtual fan status: $e'),
        ),
      );
    }
  }

  // =====================================================
  // CHANGE ROOM
  // =====================================================

  void _onRoomChanged(int index) {
    if (!mounted) return;

    setState(() => _currentRoomIndex = index);

    _syncFanAnimation();
  }

  // =====================================================
  // DISPOSE
  // =====================================================

  @override
  void dispose() {
    _mqttRetryTimer?.cancel();
    _realSensorTimer?.cancel();
    _roomRefreshTimer?.cancel();
    _roomDebounceTimer?.cancel();
    _virtualSimulationTimer?.cancel();

    _telemetrySubscription?.cancel();

    if (_roomsChannel != null) {
      Supabase.instance.client.removeChannel(_roomsChannel!);
    }

    if (_editSetupChannel != null) {
      Supabase.instance.client.removeChannel(_editSetupChannel!);
    }

    _pageController.dispose();
    _fanController.dispose();

    super.dispose();
  }

  // =====================================================
  // DASHBOARD UI
  // =====================================================

  @override
  Widget build(BuildContext context) {
    const navyColor = Color(0xFF0E3460);
    const mutedText = Color(0xFF5D6B7E);
    const greenDot = Color(0xFF158A3E);

    return Scaffold(
      backgroundColor: const Color(0xFFF6F9FE),
      body: Stack(
        children: [
          Positioned.fill(
            child: CustomPaint(
              painter: _DashboardBackgroundPainter(),
            ),
          ),
          SafeArea(
            bottom: false,
            child: Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 480),
                child: Column(
                  children: [
                    Padding(
                      padding: const EdgeInsets.fromLTRB(
                        16, 10, 16, 12,
                      ),
                      child: Row(
                        children: [
                          const _MiniBrandMark(size: 62),
                          const SizedBox(width: 10),
                          const Expanded(
                            child: Column(
                              crossAxisAlignment:
                                  CrossAxisAlignment.start,
                              children: [
                                Text(
                                  'VenTwin',
                                  style: TextStyle(
                                    fontSize: 32,
                                    fontWeight: FontWeight.w700,
                                    color: navyColor,
                                    height: 1.05,
                                    letterSpacing: -0.4,
                                  ),
                                ),
                                SizedBox(height: 3),
                                Text(
                                  'Smart Ventilation System',
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                    fontSize: 14,
                                    color: mutedText,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(width: 8),
                          GestureDetector(
                            onTap: _connectMqtt,
                            child: Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 12,
                                vertical: 9,
                              ),
                              decoration: BoxDecoration(
                                color: _isConnected
                                    ? const Color(0xFFDFF3E3)
                                    : const Color(0xFFFEE2E2),
                                borderRadius: BorderRadius.circular(24),
                                border: Border.all(
                                  color: _isConnected
                                      ? const Color(0xFFC7E7CE)
                                      : const Color(0xFFFECACA),
                                ),
                              ),
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Container(
                                    width: 9,
                                    height: 9,
                                    decoration: BoxDecoration(
                                      color: _isConnected
                                          ? greenDot
                                          : const Color(0xFFDC2626),
                                      shape: BoxShape.circle,
                                    ),
                                  ),
                                  const SizedBox(width: 7),
                                  Text(
                                    _isConnecting
                                        ? 'Connecting'
                                        : (_isConnected
                                            ? 'Connected'
                                            : 'Offline'),
                                    style: TextStyle(
                                      fontSize: 13,
                                      fontWeight: FontWeight.w500,
                                      color: _isConnected
                                          ? navyColor
                                          : const Color(0xFF991B1B),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                    if (_roomsLoading)
                      const Expanded(
                        child: Center(
                          child: CircularProgressIndicator(),
                        ),
                      )
                    else if (_roomNames.isEmpty)
                      const Expanded(
                        child: Center(
                          child: Text('No rooms available.'),
                        ),
                      )
                    else
                      Expanded(
                        child: PageView.builder(
                          controller: _pageController,
                          itemCount: _roomNames.length,
                          onPageChanged: _onRoomChanged,
                          itemBuilder: (context, index) {
                            return _buildRoomPage(index);
                          },
                        ),
                      ),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  // =====================================================
  // INDIVIDUAL ROOM PAGE
  // =====================================================

  Widget _buildRoomPage(int index) {
    final bool isReal = index == 0;

    final bool fanOn = isReal
        ? _realFanOn
        : _virtualFanStates[index];

    final double temperature = isReal
        ? _realTemperature
        : _virtualTemperatures[index];

    final double humidity = isReal
        ? _realHumidity
        : _virtualHumidities[index];

    final room = index < _roomRecords.length
        ? _roomRecords[index]
        : <String, dynamic>{};

    final roomEmail =
        room['user_email']?.toString() ??
        _currentUserEmail ??
        widget.email;

    final roomUserId =
        room['user_id']?.toString() ??
        _currentUserId ??
        '';

    const navyColor = Color(0xFF0E3460);
    const mutedText = Color(0xFF5D6B7E);
    const greenDot = Color(0xFF158A3E);

    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // ROOM NAME AND TYPE
          Container(
            padding: const EdgeInsets.symmetric(
              horizontal: 18,
              vertical: 14,
            ),
            decoration: BoxDecoration(
              color: Colors.white.withValues(alpha: 0.94),
              borderRadius: BorderRadius.circular(18),
              border: Border.all(
                color: const Color(0xFFDCE7F5),
              ),
            ),
            child: Row(
              children: [
                const Icon(
                  Icons.meeting_room_outlined,
                  color: Color(0xFF2858B8),
                  size: 25,
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    _roomNames[index],
                    style: const TextStyle(
                      fontSize: 21,
                      fontWeight: FontWeight.w700,
                      color: navyColor,
                    ),
                  ),
                ),
                
              ],
            ),
          ),

          const SizedBox(height: 10),

          
          // FAN CONTROL CARD
          Container(
            padding: const EdgeInsets.fromLTRB(16, 20, 16, 22),
            decoration: BoxDecoration(
              color: const Color(0xFFE5EEFA)
                  .withValues(alpha: 0.88),
              borderRadius: BorderRadius.circular(26),
              boxShadow: [
                BoxShadow(
                  color: const Color(0xFF1A3B6E)
                      .withValues(alpha: 0.06),
                  blurRadius: 20,
                  offset: const Offset(0, 8),
                ),
              ],
            ),
            child: Column(
              children: [
                SizedBox(
                  height: 215,
                  child: Center(
                    child: CustomPaint(
                      size: const Size(310, 210),
                      painter: _AirflowArcsPainter(active: fanOn),
                      child: Center(
                        child: _FanDialWidget(
                          controller: _fanController,
                          isFanOn: fanOn,
                        ),
                      ),
                    ),
                  ),
                ),

                const SizedBox(height: 14),

                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 24,
                    vertical: 9,
                  ),
                  decoration: BoxDecoration(
                    color: fanOn
                        ? const Color(0xFFD6EEDB)
                        : const Color(0xFFE2E8F0),
                    borderRadius: BorderRadius.circular(24),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Container(
                        width: 11,
                        height: 11,
                        decoration: BoxDecoration(
                          color: fanOn
                              ? greenDot
                              : const Color(0xFF64748B),
                          shape: BoxShape.circle,
                        ),
                      ),
                      const SizedBox(width: 10),
                      Text(
                        fanOn ? 'Fan is ON' : 'Fan is OFF',
                        style: const TextStyle(
                          fontSize: 21,
                          fontWeight: FontWeight.w600,
                          color: navyColor,
                        ),
                      ),
                    ],
                  ),
                ),

                const SizedBox(height: 16),

                SizedBox(
                  width: double.infinity,
                  height: 58,
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(29),
                      gradient: const LinearGradient(
                        begin: Alignment.centerLeft,
                        end: Alignment.centerRight,
                        colors: [
                          Color(0xFF2858B8),
                          Color(0xFF3E7BF0),
                        ],
                      ),
                      boxShadow: [
                        BoxShadow(
                          color: const Color(0xFF2858B8)
                              .withValues(alpha: 0.28),
                          blurRadius: 14,
                          offset: const Offset(0, 6),
                        ),
                      ],
                    ),
                    child: ElevatedButton(
                      onPressed: isReal
                          ? (_isConnected ? _toggleFan : null)
                          : _toggleFan,
                      style: ElevatedButton.styleFrom(
                        backgroundColor: Colors.transparent,
                        disabledBackgroundColor:
                            Colors.transparent,
                        shadowColor: Colors.transparent,
                        foregroundColor: Colors.white,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(29),
                        ),
                      ),
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          const Icon(Icons.touch_app, size: 28),
                          const SizedBox(width: 12),
                          Text(
                            fanOn ? 'TURN OFF' : 'TURN ON',
                            style: const TextStyle(
                              fontSize: 19,
                              fontWeight: FontWeight.w600,
                              letterSpacing: 0.2,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),

          const SizedBox(height: 16),

          // TEMPERATURE AND HUMIDITY
          Row(
            children: [
              Expanded(
                child: _MetricCard(
                  leading: const _ThermometerIcon(),
                  label: 'Temperature',
                  value: '${temperature.toStringAsFixed(1)} °C',
                  valueColor: navyColor,
                ),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: _MetricCard(
                  leading: const _DropletIcon(),
                  label: 'Humidity',
                  value: '${humidity.toStringAsFixed(0)}%',
                  valueColor: navyColor,
                ),
              ),
            ],
          ),

          
          const SizedBox(height: 16),

          // FAN STATUS
          Container(
            padding: const EdgeInsets.symmetric(
              horizontal: 18,
              vertical: 14,
            ),
            decoration: BoxDecoration(
              color: fanOn
                  ? const Color(0xFFE7F5E9)
                  : const Color(0xFFF1F5F9),
              borderRadius: BorderRadius.circular(22),
              border: Border.all(
                color: fanOn
                    ? const Color(0xFFD5EAD8)
                    : const Color(0xFFE2E8F0),
              ),
              boxShadow: [
                BoxShadow(
                  color: const Color(0xFF1A3B6E)
                      .withValues(alpha: 0.05),
                  blurRadius: 14,
                  offset: const Offset(0, 5),
                ),
              ],
            ),
            child: Row(
              children: [
                Container(
                  width: 60,
                  height: 60,
                  decoration: BoxDecoration(
                    color: fanOn
                        ? const Color(0xFFD8E8FA)
                        : const Color(0xFFE2E8F0),
                    shape: BoxShape.circle,
                  ),
                  child: Icon(
                    Icons.power_settings_new,
                    size: 34,
                    color: fanOn
                        ? const Color(0xFF2858B8)
                        : const Color(0xFF64748B),
                  ),
                ),
                const SizedBox(width: 16),
                Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      'Fan Status',
                      style: TextStyle(
                        fontSize: 17,
                        color: mutedText,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      fanOn ? 'ON' : 'OFF',
                      style: TextStyle(
                        fontSize: 30,
                        fontWeight: FontWeight.w700,
                        color: fanOn
                            ? const Color(0xFF1B8A3E)
                            : const Color(0xFF64748B),
                        height: 1.05,
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),

          const SizedBox(height: 18),

          // ROOM PAGE INDICATOR
          if (_roomNames.length > 1) ...[
            Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: List.generate(
                _roomNames.length,
                (i) => AnimatedContainer(
                  duration: const Duration(milliseconds: 200),
                  margin: const EdgeInsets.symmetric(horizontal: 4),
                  width: i == _currentRoomIndex ? 24 : 8,
                  height: 8,
                  decoration: BoxDecoration(
                    color: i == _currentRoomIndex
                        ? const Color(0xFF2858B8)
                        : const Color(0xFFB7C7DC),
                    borderRadius: BorderRadius.circular(10),
                  ),
                ),
              ),
            ),
            const SizedBox(height: 8),
            const Text(
              'Swipe left or right to change rooms',
              textAlign: TextAlign.center,
              style: TextStyle(
                color: mutedText,
                fontSize: 12,
              ),
            ),
          ],

          const SizedBox(height: 12),
        ],
      ),
    );
  }
}

// =====================================================
// ROOM INFORMATION ROW
// =====================================================

class _InfoRow extends StatelessWidget {
  const _InfoRow({
    required this.label,
    required this.value,
    this.valueColor,
  });

  final String label;
  final String value;
  final Color? valueColor;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 112,
            child: Text(
              label,
              style: const TextStyle(
                fontSize: 12,
                color: Color(0xFF5D6B7E),
              ),
            ),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              value,
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w600,
                color: valueColor ?? const Color(0xFF0E3460),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

// =====================================================
// METRIC CARD
// =====================================================

class _MetricCard extends StatelessWidget {
  const _MetricCard({
    required this.leading,
    required this.label,
    required this.value,
    required this.valueColor,
  });

  final Widget leading;
  final String label;
  final String value;
  final Color valueColor;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(
        horizontal: 14,
        vertical: 16,
      ),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.95),
        borderRadius: BorderRadius.circular(22),
        boxShadow: [
          BoxShadow(
            color: const Color(0xFF1A3B6E)
                .withValues(alpha: 0.06),
            blurRadius: 16,
            offset: const Offset(0, 6),
          ),
        ],
      ),
      child: Row(
        children: [
          leading,
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 15,
                    color: Color(0xFF5D6B7E),
                  ),
                ),
                const SizedBox(height: 3),
                FittedBox(
                  fit: BoxFit.scaleDown,
                  alignment: Alignment.centerLeft,
                  child: Text(
                    value,
                    style: TextStyle(
                      fontSize: 27,
                      fontWeight: FontWeight.w700,
                      color: valueColor,
                      height: 1.05,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

// =====================================================
// FAN DIAL
// =====================================================

class _FanDialWidget extends StatelessWidget {
  const _FanDialWidget({
    required this.controller,
    required this.isFanOn,
  });

  final AnimationController controller;
  final bool isFanOn;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: 204,
      height: 204,
      child: Stack(
        alignment: Alignment.center,
        children: [
          Container(
            width: 204,
            height: 204,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              border: Border.all(
                color: isFanOn
                    ? const Color(0xFF1F58B5)
                    : const Color(0xFF94A3B8),
                width: 9,
              ),
              boxShadow: [
                BoxShadow(
                  color: const Color(0xFF1A3B6E)
                      .withValues(alpha: 0.10),
                  blurRadius: 12,
                  offset: const Offset(0, 5),
                ),
              ],
            ),
          ),
          RotationTransition(
            turns: controller,
            child: CustomPaint(
              size: const Size(176, 176),
              painter: _FanBladesPainter(isFanOn: isFanOn),
            ),
          ),
        ],
      ),
    );
  }
}

class _FanBladesPainter extends CustomPainter {
  const _FanBladesPainter({required this.isFanOn});

  final bool isFanOn;

  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width / 2, size.height / 2);
    final r = size.width / 2;

    final bladePaint = Paint()
      ..color = isFanOn
          ? const Color(0xFF215AB8)
          : const Color(0xFF7C8DA6)
      ..style = PaintingStyle.fill;

    for (int i = 0; i < 4; i++) {
      canvas.save();
      canvas.translate(center.dx, center.dy);
      canvas.rotate(i * math.pi / 2 + 0.25);

      final path = Path()
        ..moveTo(0, -r * 0.06)
        ..cubicTo(
          r * 0.12, -r * 0.84,
          r * 0.78, -r * 0.78,
          r * 0.70, -r * 0.14,
        )
        ..cubicTo(
          r * 0.58, r * 0.08,
          r * 0.18, r * 0.08,
          0, 0,
        )
        ..close();

      canvas.drawPath(path, bladePaint);
      canvas.restore();
    }

    canvas.drawCircle(center, r * 0.15, bladePaint);
    canvas.drawCircle(
      center,
      r * 0.06,
      Paint()..color = const Color(0xFFE5EEFA),
    );
  }

  @override
  bool shouldRepaint(covariant _FanBladesPainter oldDelegate) =>
      oldDelegate.isFanOn != isFanOn;
}

// =====================================================
// AIRFLOW ARCS
// =====================================================

class _AirflowArcsPainter extends CustomPainter {
  const _AirflowArcsPainter({required this.active});

  final bool active;

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = active
          ? const Color(0xFF9EC2F5).withValues(alpha: 0.75)
          : const Color(0xFFCBD5E1).withValues(alpha: 0.55)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 6.5
      ..strokeCap = StrokeCap.round;

    final center = Offset(size.width / 2, size.height / 2);

    for (int i = 0; i < 2; i++) {
      final radius = 124.0 + i * 16.0;

      canvas.drawArc(
        Rect.fromCircle(center: center, radius: radius),
        math.pi * 0.82,
        math.pi * 0.36,
        false,
        paint,
      );

      canvas.drawArc(
        Rect.fromCircle(center: center, radius: radius),
        -math.pi * 0.18,
        math.pi * 0.36,
        false,
        paint,
      );
    }
  }

  @override
  bool shouldRepaint(covariant _AirflowArcsPainter oldDelegate) =>
      oldDelegate.active != active;
}

// =====================================================
// THERMOMETER ICON
// =====================================================

class _ThermometerIcon extends StatelessWidget {
  const _ThermometerIcon();

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: 34,
      height: 54,
      child: CustomPaint(
        painter: _ThermometerPainter(),
      ),
    );
  }
}

class _ThermometerPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;

    const navy = Color(0xFF0E3460);
    const red = Color(0xFFE04848);

    final outlinePaint = Paint()
      ..color = navy
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2.6;

    final stemRect = RRect.fromRectAndRadius(
      Rect.fromLTWH(
        w * 0.34,
        h * 0.08,
        w * 0.32,
        h * 0.58,
      ),
      Radius.circular(w * 0.16),
    );

    canvas.drawCircle(
      Offset(w * 0.5, h * 0.74),
      w * 0.30,
      Paint()..color = Colors.white,
    );

    canvas.drawRRect(stemRect, Paint()..color = Colors.white);
    canvas.drawRRect(stemRect, outlinePaint);

    canvas.drawCircle(
      Offset(w * 0.5, h * 0.74),
      w * 0.30,
      outlinePaint,
    );

    final redPaint = Paint()..color = red;

    canvas.drawCircle(
      Offset(w * 0.5, h * 0.74),
      w * 0.21,
      redPaint,
    );

    canvas.drawRect(
      Rect.fromLTWH(
        w * 0.42,
        h * 0.42,
        w * 0.16,
        h * 0.32,
      ),
      redPaint,
    );
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

// =====================================================
// DROPLET ICON
// =====================================================

class _DropletIcon extends StatelessWidget {
  const _DropletIcon();

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: 38,
      height: 50,
      child: CustomPaint(
        painter: _DropletPainter(),
      ),
    );
  }
}

class _DropletPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;

    final rect = Rect.fromLTWH(0, 0, w, h);

    final dropPath = Path()
      ..moveTo(w * 0.5, h * 0.06)
      ..cubicTo(
        w * 0.88, h * 0.46,
        w * 0.94, h * 0.88,
        w * 0.5, h * 0.94,
      )
      ..cubicTo(
        w * 0.06, h * 0.88,
        w * 0.12, h * 0.46,
        w * 0.5, h * 0.06,
      )
      ..close();

    canvas.drawPath(
      dropPath,
      Paint()
        ..shader = const LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [
            Color(0xFF4CA3F7),
            Color(0xFF1D6CE0),
          ],
        ).createShader(rect),
    );

    canvas.drawArc(
      Rect.fromLTWH(
        w * 0.24,
        h * 0.46,
        w * 0.28,
        h * 0.34,
      ),
      math.pi * 0.9,
      math.pi * 0.6,
      false,
      Paint()
        ..color = Colors.white.withValues(alpha: 0.55)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.5
        ..strokeCap = StrokeCap.round,
    );
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

// =====================================================
// MINI BRAND MARK
// =====================================================

class _MiniBrandMark extends StatelessWidget {
  const _MiniBrandMark({this.size = 62});

  final double size;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: size * 1.12,
      height: size,
      child: CustomPaint(
        painter: _MiniBrandPainter(),
      ),
    );
  }
}

class _MiniBrandPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    const navy = Color(0xFF0E3460);
    const blue = Color(0xFF2D6CE2);
    const green = Color(0xFF6BB13E);

    final w = size.width;
    final h = size.height;

    final wifiCenter = Offset(w * 0.72, h * 0.32);

    final wifiPaint = Paint()
      ..color = blue
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round
      ..strokeWidth = w * 0.045;

    for (int i = 1; i <= 3; i++) {
      canvas.drawArc(
        Rect.fromCircle(
          center: wifiCenter,
          radius: w * 0.065 * i,
        ),
        -math.pi * 0.42,
        math.pi * 0.48,
        false,
        wifiPaint,
      );
    }

    final housePath = Path()
      ..moveTo(w * 0.63, h * 0.23)
      ..lineTo(w * 0.46, h * 0.11)
      ..lineTo(w * 0.16, h * 0.34)
      ..lineTo(w * 0.22, h * 0.39)
      ..lineTo(w * 0.22, h * 0.76)
      ..quadraticBezierTo(
        w * 0.22,
        h * 0.84,
        w * 0.30,
        h * 0.84,
      )
      ..lineTo(w * 0.68, h * 0.84)
      ..quadraticBezierTo(
        w * 0.76,
        h * 0.84,
        w * 0.76,
        h * 0.76,
      )
      ..lineTo(w * 0.76, h * 0.45);

    canvas.drawPath(
      housePath,
      Paint()
        ..color = navy
        ..style = PaintingStyle.stroke
        ..strokeWidth = w * 0.055
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round,
    );

    final fanCenter = Offset(w * 0.48, h * 0.54);
    final fanPaint = Paint()..color = navy;

    for (int i = 0; i < 4; i++) {
      canvas.save();
      canvas.translate(fanCenter.dx, fanCenter.dy);
      canvas.rotate(i * math.pi / 2 + 0.25);

      final blade = Path()
        ..moveTo(0, -w * 0.02)
        ..cubicTo(
          w * 0.03, -w * 0.15,
          w * 0.14, -w * 0.14,
          w * 0.12, -w * 0.03,
        )
        ..cubicTo(
          w * 0.10, w * 0.02,
          w * 0.03, w * 0.02,
          0, 0,
        )
        ..close();

      canvas.drawPath(blade, fanPaint);
      canvas.restore();
    }

    canvas.drawCircle(fanCenter, w * 0.032, fanPaint);

    final leafRect = Rect.fromLTWH(
      w * 0.56,
      h * 0.62,
      w * 0.30,
      h * 0.26,
    );

    canvas.save();
    canvas.translate(leafRect.center.dx, leafRect.center.dy);
    canvas.rotate(-0.45);
    canvas.translate(-leafRect.center.dx, -leafRect.center.dy);

    final leafPath = Path()
      ..moveTo(leafRect.left, leafRect.center.dy)
      ..quadraticBezierTo(
        leafRect.center.dx,
        leafRect.top - h * 0.03,
        leafRect.right,
        leafRect.center.dy,
      )
      ..quadraticBezierTo(
        leafRect.center.dx,
        leafRect.bottom + h * 0.03,
        leafRect.left,
        leafRect.center.dy,
      )
      ..close();

    canvas.drawPath(leafPath, Paint()..color = green);

    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

// =====================================================
// DASHBOARD BACKGROUND
// =====================================================

class _DashboardBackgroundPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;

    final topArc = Path()
      ..moveTo(0, 0)
      ..lineTo(w * 0.52, 0)
      ..cubicTo(
        w * 0.42, h * 0.12,
        w * 0.16, h * 0.14,
        0, h * 0.24,
      )
      ..close();

    canvas.drawPath(
      topArc,
      Paint()..color = const Color(0xFFE7EFFC),
    );

    final wave1 = Path()
      ..moveTo(0, h * 0.78)
      ..cubicTo(
        w * 0.30, h * 0.75,
        w * 0.68, h * 0.82,
        w, h * 0.77,
      )
      ..lineTo(w, h)
      ..lineTo(0, h)
      ..close();

    canvas.drawPath(
      wave1,
      Paint()..color = const Color(0xFFD9E8FC),
    );

    final wave2 = Path()
      ..moveTo(0, h * 0.82)
      ..cubicTo(
        w * 0.38, h * 0.79,
        w * 0.72, h * 0.85,
        w, h * 0.81,
      )
      ..lineTo(w, h)
      ..lineTo(0, h)
      ..close();

    canvas.drawPath(
      wave2,
      Paint()..color = const Color(0xFFC3DCFA),
    );
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}
