
import 'dart:async';
import 'dart:convert';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:mqtt_client/mqtt_client.dart';
import 'package:mqtt_client/mqtt_server_client.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

class RoomsScreen extends StatefulWidget {
  final Stream<Map<String, dynamic>> telemetryStream;

  const RoomsScreen({
    super.key,
    required this.telemetryStream,
  });

  @override
  State<RoomsScreen> createState() => _RoomsScreenState();
}

class _RoomsScreenState extends State<RoomsScreen>
    with WidgetsBindingObserver {
  final SupabaseClient supabase = Supabase.instance.client;

  // --------------------------------------------------
  // MQTT CONFIGURATION
  // --------------------------------------------------

  static const String broker = 'broker.mqtty.com';
  static const int port = 8883;

  // Supply your rotated MQTT credentials using --dart-define.
  static const String username = 'mq-jbsc2wqydw';

  static const String password = 'VenTwinRooms';

  late final String clientId =
      'ventwin-rooms-${DateTime.now().millisecondsSinceEpoch}';

  static const String telemetryTopic =
      'venttwin/device01/telemetry';

  static const String physicalScheduleTopic =
      'venttwin/device01/physical_schedule';

  MqttServerClient? _mqttClient;

  bool _mqttConnected = false;
  bool _mqttConnecting = false;
  bool _hasReceivedSharedTelemetry = false;

  StreamSubscription<Map<String, dynamic>>?
      _telemetrySubscription;

  Map<String, dynamic>? _liveTelemetry;

  // --------------------------------------------------
  // TIMERS AND ROOM DATA
  // --------------------------------------------------

  Timer? _refreshTimer;
  Timer? _virtualDriftTimer;

  bool _isLoading = true;
  bool _isLoadingRooms = false;
  bool _isSavingAverageData = false;

  bool _virtualRoomsInitialized = false;
  bool _isInitializingVirtualRooms = false;
  bool _isDriftingVirtualRooms = false;
  bool _isRecalculatingVirtualFans = false;

  String? _lastRoomIdsSignature;

  double? _lastSavedAverageTemperature;
  double? _lastSavedAverageHumidity;

  int? _lastSavedTemperatureCount;
  int? _lastSavedHumidityCount;
  int? _lastSavedCompleteRoomCount;

  String? _errorMessage;

  List<Map<String, dynamic>> _rooms = [];

  Map<String, Map<String, dynamic>> _roomSettings = {};

  // Thresholds loaded from the latest Edit Setup record.
  double? _setTemperatureThreshold;
  double? _setHumidityThreshold;

  final math.Random _random = math.Random();

  static const Color navy = Color(0xFF0E3460);
  static const Color blue = Color(0xFF2858B8);
  static const Color muted = Color(0xFF5D6B7E);

  // --------------------------------------------------
  // INITIALIZE
  // --------------------------------------------------

  @override
  void initState() {
    super.initState();

    WidgetsBinding.instance.addObserver(this);

    _loadRooms();

    // Listen to the main MQTT connection provided by DashboardShell.
    _telemetrySubscription = widget.telemetryStream.listen(
      (data) {
        if (!mounted) return;

        setState(() {
          _liveTelemetry = Map<String, dynamic>.from(data);
          _hasReceivedSharedTelemetry = true;
        });

        unawaited(_initializeVirtualRoomsFromMqtt());
        unawaited(_saveRoomAveragesToSupabase());
      },
      onError: (error) {
        debugPrint(
          'Rooms shared telemetry stream error: $error',
        );
      },
    );

    // Secondary MQTT client for physical schedule publishing.
    _connectMqtt();

    // Refresh room information every 5 seconds.
    _refreshTimer = Timer.periodic(
      const Duration(seconds: 5),
      (_) {
        _loadRooms();

        if (!_mqttConnected && !_mqttConnecting) {
          _connectMqtt();
        }
      },
    );
  }

  // --------------------------------------------------
  // MQTT CONNECTION
  // --------------------------------------------------

  Future<void> _connectMqtt() async {
    if (_mqttConnecting || _mqttConnected) return;

    if (username.isEmpty || password.isEmpty) {
      debugPrint(
        'MQTT credentials are missing. '
        'Provide MQTT_USERNAME and MQTT_PASSWORD.',
      );
      return;
    }

    _mqttConnecting = true;

    MqttServerClient? client;

    try {
      client = MqttServerClient.withPort(
        broker,
        clientId,
        port,
      );

      _mqttClient = client;

      client.logging(on: true);
      client.secure = true;
      client.keepAlivePeriod = 30;
      client.autoReconnect = false;
      client.connectTimeoutPeriod = 10000;

      client.connectionMessage = MqttConnectMessage()
          .withClientIdentifier(clientId)
          .authenticateAs(username, password)
          .startClean();

      client.onDisconnected = () {
        _mqttConnected = false;

        debugPrint('Rooms MQTT disconnected.');

        if (mounted) {
          setState(() {});
        }
      };

      client.onSubscribed = (topic) {
        debugPrint(
          'Rooms subscribed successfully: $topic',
        );
      };

      debugPrint('Rooms: Connecting to MQTTY...');
      debugPrint('Rooms MQTT topic: $telemetryTopic');
      debugPrint('Rooms MQTT client ID: $clientId');

      await client.connect();

      if (client.connectionStatus?.state !=
          MqttConnectionState.connected) {
        debugPrint(
          'Rooms MQTT connection failed: '
          '${client.connectionStatus}',
        );

        client.disconnect();
        return;
      }

      _mqttConnected = true;

      debugPrint('Rooms MQTT connected successfully!');

      client.updates?.listen(
        (messages) {
          for (final received in messages) {
            if (received.topic != telemetryTopic) {
              continue;
            }

            final publishMessage =
                received.payload as MqttPublishMessage;

            final payload =
                MqttPublishPayload.bytesToStringAsString(
              publishMessage.payload.message,
            );

            debugPrint(
              'Rooms MQTT data received: $payload',
            );

            try {
              final decoded = jsonDecode(payload);

              if (decoded is Map) {
                final data =
                    Map<String, dynamic>.from(decoded);

                if (!mounted) return;

                setState(() {
                  _liveTelemetry = data;
                });

                unawaited(
                  _initializeVirtualRoomsFromMqtt(),
                );

                unawaited(
                  _saveRoomAveragesToSupabase(),
                );

                debugPrint(
                  'Rooms fan state updated: ${data['fan']}',
                );
              } else {
                debugPrint(
                  'Rooms: Telemetry is not a JSON object.',
                );
              }
            } catch (e) {
              debugPrint('Rooms MQTT JSON error: $e');
            }
          }
        },
        onError: (error) {
          debugPrint('Rooms MQTT stream error: $error');
        },
      );

      client.subscribe(
        telemetryTopic,
        MqttQos.atMostOnce,
      );

      debugPrint(
        'Rooms subscribed to $telemetryTopic',
      );

      await _publishCurrentPhysicalSchedule();

      if (mounted) {
        setState(() {});
      }
    } catch (e) {
      _mqttConnected = false;

      debugPrint(
        'Rooms MQTT connection error: $e',
      );

      client?.disconnect();
    } finally {
      _mqttConnecting = false;

      if (mounted) {
        setState(() {});
      }
    }
  }

  // --------------------------------------------------
  // GET CONFIGURED ROOM NAMES FROM EDIT SETUP
  // --------------------------------------------------

  Future<List<String>> _loadConfiguredRoomNames(
    String userId,
  ) async {
    final response = await supabase
        .from('Edit Setup')
        .select('room_names, number_of_rooms')
        .eq('user_id', userId)
        .order('created_at', ascending: false)
        .limit(1)
        .maybeSingle();

    if (response == null) {
      return [];
    }

    final rawNames = response['room_names'];

    dynamic decodedNames = rawNames;

    // Support both a Supabase array and a JSON string.
    if (rawNames is String) {
      try {
        decodedNames = jsonDecode(rawNames);
      } catch (_) {
        decodedNames = null;
      }
    }

    if (decodedNames is! List) {
      return [];
    }

    final List<String> roomNames = [];

    for (final item in decodedNames) {
      final name = item.toString().trim();

      if (name.isNotEmpty &&
          !roomNames.contains(name)) {
        roomNames.add(name);
      }
    }

    return roomNames;
  }

  // --------------------------------------------------
  // ORDER ROOMS USING EDIT SETUP ROOM NAMES
  // --------------------------------------------------

  List<Map<String, dynamic>> _orderRooms(
    List<Map<String, dynamic>> rooms,
    List<String> configuredNames,
  ) {
    if (configuredNames.isEmpty) {
      return rooms;
    }

    final remaining = List<Map<String, dynamic>>.from(rooms);
    final ordered = <Map<String, dynamic>>[];

    for (final configuredName in configuredNames) {
      final index = remaining.indexWhere(
        (room) =>
            (room['room_name']?.toString().trim() ?? '')
                .toLowerCase() ==
            configuredName.trim().toLowerCase(),
      );

      if (index != -1) {
        ordered.add(remaining.removeAt(index));
      }
    }

    // Keep any unmatched database rooms after configured rooms.
    ordered.addAll(remaining);

    return ordered;
  }

  // --------------------------------------------------
  // LOAD ROOMS FROM VENTWIN_ROOMS
  // --------------------------------------------------

  Future<void> _loadRooms() async {
    if (_isLoadingRooms) return;

    _isLoadingRooms = true;

    try {
      final user = supabase.auth.currentUser;

      if (user == null) {
        if (!mounted) return;

        setState(() {
          _isLoading = false;
          _errorMessage =
              'Please log in to view your rooms.';
        });

        return;
      }

      // Load thresholds from the latest Edit Setup record.
      final setupResponse = await supabase
          .from('Edit Setup')
          .select('set_temperature, set_humidity')
          .eq('user_id', user.id)
          .order('created_at', ascending: false)
          .limit(1)
          .maybeSingle();

      final oldTemperatureThreshold =
          _setTemperatureThreshold;

      final oldHumidityThreshold =
          _setHumidityThreshold;

      _setTemperatureThreshold =
          _toNullableDouble(
        setupResponse?['set_temperature'],
      );

      _setHumidityThreshold =
          _toNullableDouble(
        setupResponse?['set_humidity'],
      );

      debugPrint(
        'Virtual room thresholds loaded: '
        'temperature=$_setTemperatureThreshold, '
        'humidity=$_setHumidityThreshold',
      );

      // Get configured room names.
      final configuredNames =
          await _loadConfiguredRoomNames(user.id);

      // Load all configured rooms.
      final roomsResponse = await supabase
          .from('ventwin_rooms')
          .select()
          .eq('user_id', user.id)
          .order('id', ascending: true);

      final List<Map<String, dynamic>> updatedRooms = [];

      for (final item in roomsResponse) {
        final room = Map<String, dynamic>.from(item);

        updatedRooms.add({
          ...room,
          'room_name': room['room_name'] ?? 'Room',
          'temperature': room['current_temperature'],
          'humidity': room['current_humidity'],
          'fan': room['room_fan_status'],
          'button': 'RELEASED',
          'mode': 'AUTO',
        });
      }

      // Make sure Room 1 is the first configured room.
      final orderedRooms = _orderRooms(
        updatedRooms,
        configuredNames,
      );

      // Detect changes to the room list.
      final newSignature = orderedRooms
          .map((room) => room['id'].toString())
          .join('|');

      if (_lastRoomIdsSignature != newSignature) {
        _virtualRoomsInitialized = false;
        _lastRoomIdsSignature = newSignature;
      }

      // Load room names and schedules.
      final settingsResponse = await supabase
          .from('ventwin_room_settings')
          .select()
          .eq('user_id', user.id);

      final Map<String, Map<String, dynamic>> settings = {};

      for (final item in settingsResponse) {
        final originalName =
            item['original_room_name']?.toString() ?? '';

        if (originalName.isNotEmpty) {
          settings[originalName] =
              Map<String, dynamic>.from(item);
        }
      }

      if (!mounted) return;

      setState(() {
        _rooms = orderedRooms;
        _roomSettings = settings;
        _isLoading = false;
        _errorMessage = null;
      });

      debugPrint(
        'Rooms loaded from ventwin_rooms: ${_rooms.length}',
      );

      for (final room in _rooms) {
        debugPrint(
          'Room: ${room['room_name']} | '
          'Temperature: ${room['temperature']} | '
          'Humidity: ${room['humidity']} | '
          'Fan: ${room['fan']}',
        );
      }

      // If the thresholds changed, update virtual fan states.
      final thresholdsChanged =
          oldTemperatureThreshold !=
                  _setTemperatureThreshold ||
              oldHumidityThreshold !=
                  _setHumidityThreshold;

      if (thresholdsChanged) {
        await _recalculateVirtualFanStatuses();
      } else {
        // Also correct any virtual fan state that does not
        // match its current readings and configured thresholds.
        await _recalculateVirtualFanStatuses();
      }

      unawaited(_saveRoomAveragesToSupabase());

      // Initialize virtual rooms if MQTT data is available.
      unawaited(_initializeVirtualRoomsFromMqtt());
    } catch (e) {
      debugPrint('Rooms loading error: $e');

      if (!mounted) return;

      setState(() {
        _isLoading = false;
        _errorMessage =
            'Unable to load room information.';
      });
    } finally {
      _isLoadingRooms = false;
    }
  }

  // --------------------------------------------------
  // TELEMETRY CONVERSION HELPERS
  // --------------------------------------------------

  double? _toNullableDouble(dynamic value) {
    if (value == null) return null;

    if (value is num) {
      return value.toDouble();
    }

    return double.tryParse(value.toString());
  }

  double _toDouble(dynamic value) {
    return _toNullableDouble(value) ?? 0;
  }

  // --------------------------------------------------
  // CALCULATE ROOM AVERAGES
  // --------------------------------------------------

  Map<String, dynamic> _calculateRoomAverages() {
    double temperatureTotal = 0;
    double humidityTotal = 0;

    int temperatureCount = 0;
    int humidityCount = 0;
    int completeRoomCount = 0;

    for (int index = 0;
        index < _rooms.length;
        index++) {
      final room = _rooms[index];

      double? temperature = _toNullableDouble(
        room['current_temperature'] ??
            room['temperature'],
      );

      double? humidity = _toNullableDouble(
        room['current_humidity'] ??
            room['humidity'],
      );

      // Room 1 uses the latest physical MQTT readings.
      if (index == 0 && _liveTelemetry != null) {
        temperature = _toNullableDouble(
              _liveTelemetry!['temperature'],
            ) ??
            temperature;

        humidity = _toNullableDouble(
              _liveTelemetry!['humidity'],
            ) ??
            humidity;
      }

      if (temperature != null) {
        temperatureTotal += temperature;
        temperatureCount++;
      }

      if (humidity != null) {
        humidityTotal += humidity;
        humidityCount++;
      }

      if (temperature != null && humidity != null) {
        completeRoomCount++;
      }
    }

    return {
      'average_temperature': temperatureCount == 0
          ? null
          : temperatureTotal / temperatureCount,
      'average_humidity': humidityCount == 0
          ? null
          : humidityTotal / humidityCount,
      'total_rooms': completeRoomCount,
      'temperature_room_count': temperatureCount,
      'humidity_room_count': humidityCount,
    };
  }

  // --------------------------------------------------
  // SAVE AVERAGE ROOM DATA TO SUPABASE
  // --------------------------------------------------

  Future<void> _saveRoomAveragesToSupabase() async {
    if (_isSavingAverageData || _rooms.isEmpty) {
      return;
    }

    final user = supabase.auth.currentUser;

    if (user == null) return;

    final averages = _calculateRoomAverages();

    final averageTemperature =
        averages['average_temperature'] as double?;

    final averageHumidity =
        averages['average_humidity'] as double?;

    if (averageTemperature == null &&
        averageHumidity == null) {
      debugPrint(
        'Average data not saved: no room sensor readings yet.',
      );
      return;
    }

    final temperatureCount =
        averages['temperature_room_count'] as int;

    final humidityCount =
        averages['humidity_room_count'] as int;

    final completeRoomCount =
        averages['total_rooms'] as int;

    bool sameValue(double? a, double? b) {
      if (a == null || b == null) return a == b;

      return a.toStringAsFixed(2) ==
          b.toStringAsFixed(2);
    }

    if (sameValue(
          averageTemperature,
          _lastSavedAverageTemperature,
        ) &&
        sameValue(
          averageHumidity,
          _lastSavedAverageHumidity,
        ) &&
        temperatureCount == _lastSavedTemperatureCount &&
        humidityCount == _lastSavedHumidityCount &&
        completeRoomCount == _lastSavedCompleteRoomCount) {
      return;
    }

    _isSavingAverageData = true;

    try {
      final payload = {
        'user_id': user.id,
        'user_email': user.email ?? '',
        'average_temperature': averageTemperature,
        'average_humidity': averageHumidity,
        'total_rooms': completeRoomCount,
        'temperature_room_count': temperatureCount,
        'humidity_room_count': humidityCount,
        'updated_at':
            DateTime.now().toUtc().toIso8601String(),
      };

      await supabase
          .from('average data')
          .upsert(
            payload,
            onConflict: 'user_id',
          );

      _lastSavedAverageTemperature =
          averageTemperature;

      _lastSavedAverageHumidity =
          averageHumidity;

      _lastSavedTemperatureCount = temperatureCount;
      _lastSavedHumidityCount = humidityCount;
      _lastSavedCompleteRoomCount = completeRoomCount;

      debugPrint(
        'Average room data saved: $payload',
      );
    } catch (e) {
      debugPrint(
        'Could not save average room data: $e',
      );
    } finally {
      _isSavingAverageData = false;
    }
  }

  // --------------------------------------------------
  // SHORT AVERAGE SUMMARY CARD
  // --------------------------------------------------

  Widget _buildAverageSummaryCard() {
    final averages = _calculateRoomAverages();

    final double? averageTemperature =
        averages['average_temperature'] as double?;

    final double? averageHumidity =
        averages['average_humidity'] as double?;

    return Container(
      margin: const EdgeInsets.fromLTRB(16, 0, 16, 10),
      padding: const EdgeInsets.symmetric(
        horizontal: 10,
        vertical: 5,
      ),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(18),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withOpacity(0.04),
            blurRadius: 10,
            offset: const Offset(0, 3),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            children: [
              const Expanded(
                child: Text(
                  'Average Room Environment',
                  style: TextStyle(
                    color: navy,
                    fontSize: 14,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ),
              IconButton(
                constraints: const BoxConstraints.tightFor(
                  width: 32,
                  height: 32,
                ),
                padding: EdgeInsets.zero,
                visualDensity: VisualDensity.compact,
                tooltip: 'Save averages to Supabase',
                onPressed: _saveRoomAveragesToSupabase,
                icon: const Icon(
                  Icons.cloud_upload_outlined,
                  color: blue,
                ),
              ),
            ],
          ),
          const SizedBox(height: 1),
          Row(
            children: [
              Expanded(
                child: _averageValueTile(
                  icon: Icons.thermostat_rounded,
                  label: 'Average Temperature',
                  value: averageTemperature == null
                      ? '-- °C'
                      : '${averageTemperature.toStringAsFixed(1)} °C',
                  iconColor: const Color(0xFFE05A5A),
                ),
              ),
              const SizedBox(width: 7),
              Expanded(
                child: _averageValueTile(
                  icon: Icons.water_drop_rounded,
                  label: 'Average Humidity',
                  value: averageHumidity == null
                      ? '-- %'
                      : '${averageHumidity.toStringAsFixed(1)} %',
                  iconColor: const Color(0xFF2D83D5),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _averageValueTile({
    required IconData icon,
    required String label,
    required String value,
    required Color iconColor,
  }) {
    return Container(
      padding: const EdgeInsets.symmetric(
        horizontal: 7,
        vertical: 4,
      ),
      decoration: BoxDecoration(
        color: const Color(0xFFF5F8FC),
        borderRadius: BorderRadius.circular(10),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(
            icon,
            color: iconColor,
            size: 17,
          ),
          const SizedBox(height: 2),
          Text(
            label,
            style: const TextStyle(
              color: muted,
              fontSize: 9,
            ),
          ),
          const SizedBox(height: 1),
          Text(
            value,
            style: const TextStyle(
              color: navy,
              fontWeight: FontWeight.bold,
              fontSize: 15,
            ),
          ),
        ],
      ),
    );
  }

  // --------------------------------------------------
  // FAN STATUS HELPERS
  // --------------------------------------------------

  bool _isFanOn(dynamic value) {
    if (value is bool) return value;

    if (value is num) return value != 0;

    final text = value?.toString().trim().toUpperCase();

    return text == 'ON' ||
        text == 'TRUE' ||
        text == '1';
  }

  String? _physicalFanStatus() {
    if (_liveTelemetry == null) return null;

    final value = _liveTelemetry!['fan'] ??
        _liveTelemetry!['fan_status'];

    if (value == null) return null;

    return _isFanOn(value) ? 'ON' : 'OFF';
  }

  // --------------------------------------------------
  // AUTOMATIC VIRTUAL FAN CONTROL
  // --------------------------------------------------

  String _calculateVirtualFanStatus({
    required double temperature,
    required double humidity,
    required bool previousFanOn,
  }) {
    final temperatureThreshold =
        _setTemperatureThreshold;

    final humidityThreshold =
        _setHumidityThreshold;

    // Do not guess a fan state until BOTH thresholds exist.
    if (temperatureThreshold == null ||
        humidityThreshold == null) {
      return previousFanOn ? 'ON' : 'OFF';
    }

    // FAN ON:
    // Either temperature OR humidity reaches its threshold.
    final temperatureExceeded =
        temperature >= temperatureThreshold;

    final humidityExceeded =
        humidity >= humidityThreshold;

    if (temperatureExceeded || humidityExceeded) {
      return 'ON';
    }

    // FAN OFF:
    // BOTH temperature AND humidity must be safely below
    // their respective thresholds.
    final temperatureSafe =
        temperature <= temperatureThreshold - 1;

    final humiditySafe =
        humidity <= humidityThreshold - 5;

    if (temperatureSafe && humiditySafe) {
      return 'OFF';
    }

    // Hysteresis:
    // Keep the previous state between ON and OFF thresholds.
    return previousFanOn ? 'ON' : 'OFF';
  }

  // --------------------------------------------------
  // RECALCULATE ALL VIRTUAL FAN STATUSES
  // --------------------------------------------------

  Future<void> _recalculateVirtualFanStatuses() async {
    if (_isRecalculatingVirtualFans ||
        !mounted ||
        _rooms.length <= 1) {
      return;
    }

    // Both configured thresholds are required.
    if (_setTemperatureThreshold == null ||
        _setHumidityThreshold == null) {
      debugPrint(
        'Virtual fan recalculation skipped: '
        'temperature or humidity threshold is missing.',
      );
      return;
    }

    final user = supabase.auth.currentUser;

    if (user == null) return;

    _isRecalculatingVirtualFans = true;

    bool changed = false;

    try {
      // Index 0 is physical Room 1. Never change its fan.
      for (int index = 1;
          index < _rooms.length;
          index++) {
        if (!mounted) return;

        final room = _rooms[index];
        final roomId = room['id'];

        if (roomId == null) continue;

        final temperature = _toNullableDouble(
          room['current_temperature'] ??
              room['temperature'],
        );

        final humidity = _toNullableDouble(
          room['current_humidity'] ??
              room['humidity'],
        );

        if (temperature == null || humidity == null) {
          continue;
        }

        final previousFanOn = _isFanOn(
          room['room_fan_status'] ?? room['fan'],
        );

        final newFanStatus = _calculateVirtualFanStatus(
          temperature: temperature,
          humidity: humidity,
          previousFanOn: previousFanOn,
        );

        final oldFanStatus =
            previousFanOn ? 'ON' : 'OFF';

        if (newFanStatus == oldFanStatus) {
          continue;
        }

        await supabase
            .from('ventwin_rooms')
            .update({
              'room_fan_status': newFanStatus,
            })
            .eq('id', roomId)
            .eq('user_id', user.id);

        _rooms[index] = {
          ..._rooms[index],
          'fan': newFanStatus,
          'room_fan_status': newFanStatus,
        };

        changed = true;

        debugPrint(
          'Virtual fan recalculated: '
          '${room['room_name']} | '
          '$oldFanStatus -> $newFanStatus | '
          'Temperature: $temperature | '
          'Humidity: $humidity',
        );
      }

      if (changed && mounted) {
        setState(() {});
      }
    } catch (e) {
      debugPrint(
        'Virtual fan recalculation error: $e',
      );
    } finally {
      _isRecalculatingVirtualFans = false;
    }
  }

  // --------------------------------------------------
  // RANDOM VIRTUAL ROOM OFFSETS
  // --------------------------------------------------

  double _randomOffset(
    double minimum,
    double maximum,
  ) {
    final magnitude = minimum +
        _random.nextDouble() * (maximum - minimum);

    return _random.nextBool() ? magnitude : -magnitude;
  }

  // --------------------------------------------------
  // INITIALIZE VIRTUAL ROOMS USING MQTT VALUES
  // --------------------------------------------------

  Future<void> _initializeVirtualRoomsFromMqtt() async {
    if (_virtualRoomsInitialized ||
        _isInitializingVirtualRooms ||
        _isLoadingRooms ||
        _rooms.length <= 1 ||
        _liveTelemetry == null) {
      return;
    }

    // Do not initialize virtual fans without configured thresholds.
    if (_setTemperatureThreshold == null ||
        _setHumidityThreshold == null) {
      debugPrint(
        'Virtual room initialization waiting for '
        'Edit Setup thresholds.',
      );
      return;
    }

    final physicalTemperature =
        _toNullableDouble(
      _liveTelemetry!['temperature'],
    );

    final physicalHumidity =
        _toNullableDouble(
      _liveTelemetry!['humidity'],
    );

    if (physicalTemperature == null ||
        physicalHumidity == null) {
      return;
    }

    final user = supabase.auth.currentUser;

    if (user == null) return;

    _isInitializingVirtualRooms = true;

    try {
      // Start at index 1. Never modify physical Room 1.
      for (int index = 1;
          index < _rooms.length;
          index++) {
        if (!mounted) return;

        final room = _rooms[index];
        final roomId = room['id'];

        if (roomId == null) continue;

        // Start virtual rooms approximately 2–3 units
        // above or below Room 1's current MQTT readings.
        final temperature =
            (physicalTemperature +
                    _randomOffset(2.0, 3.0))
                .clamp(0.0, 50.0)
                .toDouble();

        final humidity =
            (physicalHumidity +
                    _randomOffset(2.0, 3.0))
                .clamp(0.0, 100.0)
                .toDouble();

        final previousFanOn = _isFanOn(
          room['room_fan_status'] ?? room['fan'],
        );

        final fanStatus = _calculateVirtualFanStatus(
          temperature: temperature,
          humidity: humidity,
          previousFanOn: previousFanOn,
        );

        await supabase
            .from('ventwin_rooms')
            .update({
              'current_temperature': temperature,
              'current_humidity': humidity,
              'room_fan_status': fanStatus,
            })
            .eq('id', roomId)
            .eq('user_id', user.id);

        _rooms[index] = {
          ..._rooms[index],
          'temperature': temperature,
          'humidity': humidity,
          'fan': fanStatus,
          'current_temperature': temperature,
          'current_humidity': humidity,
          'room_fan_status': fanStatus,
        };

        debugPrint(
          'Virtual room initialized: ${room['room_name']} | '
          'Temperature: ${temperature.toStringAsFixed(1)}°C | '
          'Humidity: ${humidity.toStringAsFixed(1)}% | '
          'Fan: $fanStatus',
        );
      }

      _virtualRoomsInitialized = true;

      if (mounted) {
        setState(() {});
      }

      await _saveRoomAveragesToSupabase();

      // Start gradual virtual sensor changes.
      _scheduleNextVirtualDrift();
    } catch (e) {
      _virtualRoomsInitialized = false;

      debugPrint(
        'Virtual room initialization error: $e',
      );
    } finally {
      _isInitializingVirtualRooms = false;
    }
  }

  // --------------------------------------------------
  // SCHEDULE NEXT VIRTUAL ROOM UPDATE
  // --------------------------------------------------

  void _scheduleNextVirtualDrift() {
    _virtualDriftTimer?.cancel();

    if (!mounted ||
        !_virtualRoomsInitialized ||
        _rooms.length <= 1) {
      return;
    }

    // Random interval between 10 and 15 seconds.
    final seconds = 10 + _random.nextInt(6);

    _virtualDriftTimer = Timer(
      Duration(seconds: seconds),
      () {
        unawaited(_driftVirtualRooms());
      },
    );
  }

  // --------------------------------------------------
  // GRADUAL VIRTUAL TEMPERATURE AND HUMIDITY CHANGES
  // --------------------------------------------------

  Future<void> _driftVirtualRooms() async {
    if (_isDriftingVirtualRooms ||
        !mounted ||
        !_virtualRoomsInitialized) {
      return;
    }

    final user = supabase.auth.currentUser;

    if (user == null) return;

    _isDriftingVirtualRooms = true;

    try {
      // IMPORTANT:
      // Index 0 is physical Room 1.
      // Only index 1 and onwards are updated here.
      for (int index = 1;
          index < _rooms.length;
          index++) {
        if (!mounted) return;

        final room = _rooms[index];
        final roomId = room['id'];

        if (roomId == null) continue;

        final oldTemperature = _toNullableDouble(
              room['current_temperature'] ??
                  room['temperature'],
            ) ??
            0;

        final oldHumidity = _toNullableDouble(
              room['current_humidity'] ??
                  room['humidity'],
            ) ??
            0;

        // Small temperature changes:
        // +0.2 to +0.5°C OR -0.2 to -0.5°C.
        final temperatureChange =
            _randomOffset(0.2, 0.5);

        // Small humidity changes:
        // +0.5 to +1.5% OR -0.5 to -1.5%.
        final humidityChange =
            _randomOffset(0.5, 1.5);

        final newTemperature =
            (oldTemperature + temperatureChange)
                .clamp(0.0, 50.0)
                .toDouble();

        final newHumidity =
            (oldHumidity + humidityChange)
                .clamp(0.0, 100.0)
                .toDouble();

        final previousFanOn = _isFanOn(
          room['room_fan_status'] ?? room['fan'],
        );

        // Fan state is calculated from thresholds.
        // It is never randomly changed.
        final fanStatus = _calculateVirtualFanStatus(
          temperature: newTemperature,
          humidity: newHumidity,
          previousFanOn: previousFanOn,
        );

        // Save the new virtual values to Supabase.
        await supabase
            .from('ventwin_rooms')
            .update({
              'current_temperature': newTemperature,
              'current_humidity': newHumidity,
              'room_fan_status': fanStatus,
            })
            .eq('id', roomId)
            .eq('user_id', user.id);

        // Update the local room card.
        _rooms[index] = {
          ..._rooms[index],
          'temperature': newTemperature,
          'humidity': newHumidity,
          'fan': fanStatus,
          'current_temperature': newTemperature,
          'current_humidity': newHumidity,
          'room_fan_status': fanStatus,
        };

        debugPrint(
          'Virtual room changed: ${room['room_name']} | '
          'Temperature: '
          '${oldTemperature.toStringAsFixed(1)} -> '
          '${newTemperature.toStringAsFixed(1)}°C | '
          'Humidity: '
          '${oldHumidity.toStringAsFixed(1)} -> '
          '${newHumidity.toStringAsFixed(1)}% | '
          'Fan: $fanStatus',
        );
      }

      if (mounted) {
        setState(() {});
      }

      await _saveRoomAveragesToSupabase();
    } catch (e) {
      debugPrint(
        'Virtual room drift error: $e',
      );
    } finally {
      _isDriftingVirtualRooms = false;

      // Schedule the next change after the current update.
      _scheduleNextVirtualDrift();
    }
  }

  // --------------------------------------------------
  // PUBLISH ROOM 1 SCHEDULE TO ESP32
  // --------------------------------------------------

  Future<void> _publishPhysicalSchedule({
    required bool enabled,
    String? scheduleDate,
    String? startTime,
    String? stopTime,
    String? roomName,
  }) async {
    final client = _mqttClient;

    if (!_mqttConnected ||
        client == null ||
        client.connectionStatus?.state !=
            MqttConnectionState.connected) {
      debugPrint(
        'Room 1 schedule is saved in Supabase. '
        'MQTT is offline; it will be published after reconnection.',
      );
      return;
    }

    final payload = jsonEncode({
      'enabled': enabled,
      'room_name': roomName ?? '',
      'schedule_date': scheduleDate,
      'start_time': startTime,
      'stop_time': stopTime,
    });

    final builder = MqttClientPayloadBuilder()
      ..addString(payload);

    client.publishMessage(
      physicalScheduleTopic,
      MqttQos.atLeastOnce,
      builder.payload!,
      retain: true,
    );

    debugPrint(
      'Room 1 schedule published: $payload',
    );
  }

  Future<void> _publishCurrentPhysicalSchedule() async {
    try {
      final user = supabase.auth.currentUser;

      if (user == null) return;

      final roomNames =
          await _loadConfiguredRoomNames(user.id);

      if (roomNames.isEmpty) {
        await _publishPhysicalSchedule(
          enabled: false,
        );
        return;
      }

      final roomOneName = roomNames.first;

      final saved = await supabase
          .from('ventwin_room_settings')
          .select(
            'room_name, schedule_date, start_time, stop_time',
          )
          .eq('user_id', user.id)
          .eq('original_room_name', roomOneName)
          .maybeSingle();

      final date =
          saved?['schedule_date']?.toString();

      final start =
          saved?['start_time']?.toString();

      final stop =
          saved?['stop_time']?.toString();

      final enabled = date != null &&
          date.isNotEmpty &&
          start != null &&
          start.isNotEmpty &&
          stop != null &&
          stop.isNotEmpty;

      await _publishPhysicalSchedule(
        enabled: enabled,
        scheduleDate: enabled ? date : null,
        startTime: enabled ? start : null,
        stopTime: enabled ? stop : null,
        roomName: saved?['room_name']?.toString() ??
            roomOneName,
      );
    } catch (e) {
      debugPrint(
        'Could not publish saved Room 1 schedule: $e',
      );
    }
  }

  // --------------------------------------------------
  // SAVE ROOM SETTINGS
  // --------------------------------------------------

  Future<void> _saveRoomSettings({
    required String originalRoomName,
    required String newRoomName,
    required DateTime? scheduleDate,
    required TimeOfDay? startTime,
    required TimeOfDay? stopTime,
  }) async {
    final user = supabase.auth.currentUser;

    if (user == null) {
      throw Exception('Please log in first.');
    }

    String? formatTime(TimeOfDay? time) {
      if (time == null) return null;

      final hour =
          time.hour.toString().padLeft(2, '0');

      final minute =
          time.minute.toString().padLeft(2, '0');

      return '$hour:$minute:00';
    }

    final data = {
      'user_id': user.id,
      'user_email': user.email ?? '',
      'original_room_name': originalRoomName,
      'room_name': newRoomName.trim(),
      'schedule_date': scheduleDate == null
          ? null
          : '${scheduleDate.year}-'
              '${scheduleDate.month.toString().padLeft(2, '0')}-'
              '${scheduleDate.day.toString().padLeft(2, '0')}',
      'start_time': formatTime(startTime),
      'stop_time': formatTime(stopTime),
      'updated_at':
          DateTime.now().toUtc().toIso8601String(),
    };

    await supabase
        .from('ventwin_room_settings')
        .upsert(
          data,
          onConflict: 'user_id,original_room_name',
        );

    await _loadRooms();

    // Only the first configured room uses the physical ESP32 fan.
    final configuredRoomNames =
        await _loadConfiguredRoomNames(user.id);

    if (configuredRoomNames.isNotEmpty &&
        configuredRoomNames.first == originalRoomName) {
      await _publishCurrentPhysicalSchedule();
    }
  }

  // --------------------------------------------------
  // ROOM EDIT DIALOG
  // --------------------------------------------------

  Future<void> _editRoom(
    Map<String, dynamic> room,
  ) async {
    final originalRoomName =
        room['room_name']?.toString() ?? 'Room';

    final existing =
        _roomSettings[originalRoomName] ?? {};

    final nameController = TextEditingController(
      text: existing['room_name']?.toString() ??
          originalRoomName,
    );

    DateTime? selectedDate;

    final savedDate =
        existing['schedule_date']?.toString();

    if (savedDate != null && savedDate.isNotEmpty) {
      selectedDate = DateTime.tryParse(savedDate);
    }

    TimeOfDay? startTime =
        _parseTime(existing['start_time']);

    TimeOfDay? stopTime =
        _parseTime(existing['stop_time']);

    await showDialog(
      context: context,
      builder: (dialogContext) {
        return StatefulBuilder(
          builder: (context, dialogSetState) {
            return AlertDialog(
              backgroundColor: Colors.white,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(22),
              ),
              title: const Text(
                'Edit Room',
                style: TextStyle(
                  color: navy,
                  fontWeight: FontWeight.w700,
                ),
              ),
              content: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      'Room Name',
                      style: TextStyle(
                        color: navy,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    const SizedBox(height: 7),
                    TextField(
                      controller: nameController,
                      decoration: InputDecoration(
                        hintText: 'Enter room name',
                        prefixIcon: const Icon(
                          Icons.meeting_room_outlined,
                          color: blue,
                        ),
                        border: OutlineInputBorder(
                          borderRadius:
                              BorderRadius.circular(12),
                        ),
                      ),
                    ),
                    const SizedBox(height: 20),
                    const Text(
                      'Fan Timer Schedule',
                      style: TextStyle(
                        color: navy,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 12),
                    _dialogOption(
                      icon: Icons.calendar_month_rounded,
                      title: 'Schedule Date',
                      value: selectedDate == null
                          ? 'Select date'
                          : '${selectedDate!.day}/'
                              '${selectedDate!.month}/'
                              '${selectedDate!.year}',
                      onTap: () async {
                        final picked = await showDatePicker(
                          context: dialogContext,
                          initialDate:
                              selectedDate ?? DateTime.now(),
                          firstDate: DateTime(2020),
                          lastDate: DateTime(2100),
                        );

                        if (picked != null) {
                          dialogSetState(() {
                            selectedDate = picked;
                          });
                        }
                      },
                    ),
                    const SizedBox(height: 10),
                    _dialogOption(
                      icon: Icons.access_time_rounded,
                      title: 'Start Time',
                      value: startTime == null
                          ? 'Select start time'
                          : startTime!.format(context),
                      onTap: () async {
                        final picked = await showTimePicker(
                          context: dialogContext,
                          initialTime:
                              startTime ?? TimeOfDay.now(),
                        );

                        if (picked != null) {
                          dialogSetState(() {
                            startTime = picked;
                          });
                        }
                      },
                    ),
                    const SizedBox(height: 10),
                    _dialogOption(
                      icon: Icons.timer_off_outlined,
                      title: 'Stop Time',
                      value: stopTime == null
                          ? 'Select stop time'
                          : stopTime!.format(context),
                      onTap: () async {
                        final picked = await showTimePicker(
                          context: dialogContext,
                          initialTime:
                              stopTime ?? TimeOfDay.now(),
                        );

                        if (picked != null) {
                          dialogSetState(() {
                            stopTime = picked;
                          });
                        }
                      },
                    ),
                    const SizedBox(height: 10),
                    const Text(
                      'Room 1 schedule is saved in Supabase and sent '
                      'to the ESP32 through MQTT.',
                      style: TextStyle(
                        fontSize: 12,
                        color: muted,
                      ),
                    ),
                  ],
                ),
              ),
              actions: [
                TextButton(
                  onPressed: () {
                    Navigator.pop(dialogContext);
                  },
                  child: const Text('Cancel'),
                ),
                ElevatedButton(
                  style: ElevatedButton.styleFrom(
                    backgroundColor: blue,
                    foregroundColor: Colors.white,
                  ),
                  onPressed: () async {
                    final newName =
                        nameController.text.trim();

                    if (newName.isEmpty) {
                      ScaffoldMessenger.of(context)
                          .showSnackBar(
                        const SnackBar(
                          content: Text(
                            'Please enter a room name.',
                          ),
                        ),
                      );
                      return;
                    }

                    if ((startTime != null ||
                            stopTime != null) &&
                        selectedDate == null) {
                      ScaffoldMessenger.of(context)
                          .showSnackBar(
                        const SnackBar(
                          content: Text(
                            'Please select a schedule date.',
                          ),
                        ),
                      );
                      return;
                    }

                    if ((startTime == null) !=
                        (stopTime == null)) {
                      ScaffoldMessenger.of(context)
                          .showSnackBar(
                        const SnackBar(
                          content: Text(
                            'Please select both start and stop times.',
                          ),
                        ),
                      );
                      return;
                    }

                    try {
                      await _saveRoomSettings(
                        originalRoomName: originalRoomName,
                        newRoomName: newName,
                        scheduleDate: selectedDate,
                        startTime: startTime,
                        stopTime: stopTime,
                      );

                      if (!dialogContext.mounted) return;

                      Navigator.pop(dialogContext);

                      if (!mounted) return;

                      ScaffoldMessenger.of(context)
                          .showSnackBar(
                        const SnackBar(
                          content: Text(
                            'Room settings saved successfully.',
                          ),
                        ),
                      );
                    } catch (e) {
                      if (!mounted) return;

                      ScaffoldMessenger.of(context)
                          .showSnackBar(
                        SnackBar(
                          content: Text(
                            'Could not save settings: $e',
                          ),
                        ),
                      );
                    }
                  },
                  child: const Text('Save Changes'),
                ),
              ],
            );
          },
        );
      },
    );

    nameController.dispose();
  }

  Widget _dialogOption({
    required IconData icon,
    required String title,
    required String value,
    required VoidCallback onTap,
  }) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(12),
      child: Container(
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: const Color(0xFFF3F7FD),
          borderRadius: BorderRadius.circular(12),
          border: Border.all(
            color: const Color(0xFFDCE7F5),
          ),
        ),
        child: Row(
          children: [
            Icon(
              icon,
              color: blue,
              size: 21,
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment:
                    CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    style: const TextStyle(
                      fontSize: 12,
                      color: muted,
                    ),
                  ),
                  const SizedBox(height: 3),
                  Text(
                    value,
                    style: const TextStyle(
                      fontSize: 14,
                      color: navy,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ],
              ),
            ),
            const Icon(
              Icons.edit_rounded,
              color: blue,
              size: 17,
            ),
          ],
        ),
      ),
    );
  }

  TimeOfDay? _parseTime(dynamic value) {
    if (value == null) return null;

    final parts = value.toString().split(':');

    if (parts.length < 2) return null;

    final hour = int.tryParse(parts[0]);
    final minute = int.tryParse(parts[1]);

    if (hour == null || minute == null) return null;

    return TimeOfDay(
      hour: hour,
      minute: minute,
    );
  }

  // --------------------------------------------------
  // ROOM DISPLAY HELPERS
  // --------------------------------------------------

  String _displayRoomName(
    Map<String, dynamic> room,
  ) {
    final original =
        room['room_name']?.toString() ?? 'Room';

    return _roomSettings[original]?['room_name']
            ?.toString() ??
        original;
  }

  // --------------------------------------------------
  // BUILD SCREEN
  // --------------------------------------------------

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFFF6F9FE),
      body: Stack(
        children: [
          Positioned.fill(
            child: CustomPaint(
              painter: _RoomsBackgroundPainter(),
            ),
          ),
          SafeArea(
            child: Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(
                  maxWidth: 480,
                ),
                child: Column(
                  crossAxisAlignment:
                      CrossAxisAlignment.start,
                  children: [
                    Padding(
                      padding: const EdgeInsets.fromLTRB(
                        20,
                        20,
                        20,
                        12,
                      ),
                      child: Column(
                        crossAxisAlignment:
                            CrossAxisAlignment.start,
                        children: [
                          const Text(
                            'Rooms',
                            style: TextStyle(
                              fontSize: 30,
                              fontWeight: FontWeight.w700,
                              color: navy,
                            ),
                          ),
                          const SizedBox(height: 5),
                          const Text(
                            'Monitor your room environments',
                            style: TextStyle(
                              fontSize: 14,
                              color: muted,
                            ),
                          ),
                          const SizedBox(height: 10),
                          Row(
                            children: [
                              const Icon(
                                Icons.meeting_room_outlined,
                                color: blue,
                                size: 20,
                              ),
                              const SizedBox(width: 7),
                              Text(
                                '${_rooms.length} Rooms',
                                style: const TextStyle(
                                  color: navy,
                                  fontSize: 15,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                              const Spacer(),
                              Icon(
                                Icons.circle,
                                size: 9,
                                color:
                                    _hasReceivedSharedTelemetry
                                        ? Colors.green
                                        : _mqttConnected
                                            ? Colors.orange
                                            : Colors.grey,
                              ),
                              const SizedBox(width: 5),
                              Text(
                                _hasReceivedSharedTelemetry
                                    ? 'Live'
                                    : _mqttConnected
                                        ? 'Connected'
                                        : 'Waiting for data',
                                style: const TextStyle(
                                  color: muted,
                                  fontSize: 11,
                                ),
                              ),
                              IconButton(
                                onPressed: () {
                                  _loadRooms();

                                  if (!_mqttConnected &&
                                      !_mqttConnecting) {
                                    _connectMqtt();
                                  }
                                },
                                icon: const Icon(
                                  Icons.refresh_rounded,
                                  color: blue,
                                ),
                                tooltip: 'Refresh rooms',
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                    Expanded(
                      child: _buildRoomContent(),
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

  // --------------------------------------------------
  // ROOM CONTENT
  // --------------------------------------------------

  Widget _buildRoomContent() {
    if (_isLoading) {
      return const Center(
        child: CircularProgressIndicator(
          color: blue,
        ),
      );
    }

    if (_errorMessage != null) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(
                Icons.error_outline,
                size: 45,
                color: muted,
              ),
              const SizedBox(height: 12),
              Text(
                _errorMessage!,
                textAlign: TextAlign.center,
                style: const TextStyle(
                  color: muted,
                  fontSize: 15,
                ),
              ),
              const SizedBox(height: 12),
              ElevatedButton(
                onPressed: _loadRooms,
                child: const Text('Try Again'),
              ),
            ],
          ),
        ),
      );
    }

    if (_rooms.isEmpty) {
      return const Center(
        child: Text(
          'No rooms have been configured yet.',
          style: TextStyle(
            color: navy,
            fontWeight: FontWeight.w600,
          ),
        ),
      );
    }

    return Column(
      children: [
        _buildAverageSummaryCard(),
        Expanded(
          child: GridView.builder(
            padding: const EdgeInsets.fromLTRB(
              16,
              0,
              16,
              25,
            ),
            gridDelegate:
                const SliverGridDelegateWithFixedCrossAxisCount(
              crossAxisCount: 2,
              crossAxisSpacing: 14,
              mainAxisSpacing: 14,
              childAspectRatio: 1,
            ),
            itemCount: _rooms.length,
            itemBuilder: (context, index) {
              return _buildRoomCard(
                _rooms[index],
                index,
              );
            },
          ),
        ),
      ],
    );
  }

  // --------------------------------------------------
  // ROOM CARD
  // --------------------------------------------------

  Widget _buildRoomCard(
    Map<String, dynamic> room,
    int index,
  ) {
    final originalName =
        room['room_name']?.toString() ?? 'Room';

    final isPhysicalRoom = index == 0;

    // Room 1 uses live MQTT readings.
    // Other rooms use their own saved virtual readings.
    final telemetry = isPhysicalRoom
        ? {
            ...room,
            if (_liveTelemetry?['temperature'] != null)
              'temperature':
                  _liveTelemetry!['temperature'],
            if (_liveTelemetry?['humidity'] != null)
              'humidity':
                  _liveTelemetry!['humidity'],

            // Do not use a stale Supabase fan status for
            // the physical room when live MQTT fan data
            // has not arrived yet.
            'fan': _liveTelemetry == null
                ? null
                : (_liveTelemetry!['fan'] ??
                    _liveTelemetry!['fan_status']),
          }
        : room;

    final temperatureValue = telemetry['temperature'];
    final humidityValue = telemetry['humidity'];
    final fanValue = telemetry['fan'];

    final hasTemperature = temperatureValue != null;
    final hasHumidity = humidityValue != null;
    final hasFanStatus = fanValue != null;

    final temperature = _toDouble(temperatureValue);
    final humidity = _toDouble(humidityValue);
    final fanOn = _isFanOn(fanValue);

    final roomName = _displayRoomName(room);

    final hasSchedule =
        _roomSettings[originalName]?['start_time'] !=
                null &&
            _roomSettings[originalName]?['stop_time'] !=
                null;

    return Container(
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.96),
        borderRadius: BorderRadius.circular(22),
        border: Border.all(
          color: const Color(0xFFDCE7F5),
        ),
        boxShadow: [
          BoxShadow(
            color: const Color(0xFF1A3B6E)
                .withValues(alpha: 0.07),
            blurRadius: 14,
            offset: const Offset(0, 5),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(
                Icons.meeting_room_rounded,
                color: blue,
                size: 18,
              ),
              const SizedBox(width: 5),
              Expanded(
                child: Text(
                  roomName,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    color: navy,
                    fontSize: 13,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
              InkWell(
                onTap: () => _editRoom(room),
                borderRadius: BorderRadius.circular(20),
                child: const Padding(
                  padding: EdgeInsets.all(5),
                  child: Icon(
                    Icons.edit_rounded,
                    color: blue,
                    size: 17,
                  ),
                ),
              ),
            ],
          ),
          Expanded(
            child: Center(
              child: VirtualFan(
                isOn: fanOn,
                size: 58,
              ),
            ),
          ),
          Center(
            child: Container(
              padding: const EdgeInsets.symmetric(
                horizontal: 12,
                vertical: 4,
              ),
              decoration: BoxDecoration(
                color: !hasFanStatus
                    ? const Color(0xFFE2E8F0)
                    : fanOn
                        ? const Color(0xFFDFF3E3)
                        : const Color(0xFFE2E8F0),
                borderRadius: BorderRadius.circular(20),
              ),
              child: Text(
                !hasFanStatus
                    ? 'FAN --'
                    : fanOn
                        ? 'FAN ON'
                        : 'FAN OFF',
                style: TextStyle(
                  color: fanOn && hasFanStatus
                      ? const Color(0xFF158A3E)
                      : const Color(0xFF64748B),
                  fontSize: 10,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
          ),
          const Divider(
            color: Color(0xFFE8EEF6),
            height: 12,
          ),
          Row(
            children: [
              const Icon(
                Icons.thermostat_rounded,
                size: 18,
                color: Color(0xFFE05A5A),
              ),
              const SizedBox(width: 4),
              Expanded(
                child: Text(
                  hasTemperature
                      ? '${temperature.toStringAsFixed(1)}°C'
                      : '--°C',
                  style: const TextStyle(
                    color: navy,
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
              const Icon(
                Icons.water_drop_rounded,
                size: 16,
                color: Color(0xFF2D83D5),
              ),
              const SizedBox(width: 3),
              Text(
                hasHumidity
                    ? '${humidity.toStringAsFixed(0)}%'
                    : '--%',
                style: const TextStyle(
                  color: navy,
                  fontSize: 12,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ],
          ),
          if (hasSchedule) ...[
            const SizedBox(height: 4),
            const Row(
              children: [
                Icon(
                  Icons.schedule_rounded,
                  color: blue,
                  size: 13,
                ),
                SizedBox(width: 4),
                Text(
                  'Schedule saved',
                  style: TextStyle(
                    color: blue,
                    fontSize: 10,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ],
            ),
          ],
        ],
      ),
    );
  }

  // --------------------------------------------------
  // DISPOSE
  // --------------------------------------------------

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);

    _refreshTimer?.cancel();
    _virtualDriftTimer?.cancel();

    _telemetrySubscription?.cancel();

    _mqttClient?.disconnect();

    super.dispose();
  }
}

// ------------------------------------------------------
// ANIMATED VIRTUAL FAN
// ------------------------------------------------------

class VirtualFan extends StatefulWidget {
  final bool isOn;
  final double size;

  const VirtualFan({
    super.key,
    required this.isOn,
    this.size = 65,
  });

  @override
  State<VirtualFan> createState() => _VirtualFanState();
}

class _VirtualFanState extends State<VirtualFan>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;

  @override
  void initState() {
    super.initState();

    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1400),
    );

    if (widget.isOn) {
      _controller.repeat();
    }
  }

  @override
  void didUpdateWidget(covariant VirtualFan oldWidget) {
    super.didUpdateWidget(oldWidget);

    if (widget.isOn && !oldWidget.isOn) {
      _controller.repeat();
    } else if (!widget.isOn && oldWidget.isOn) {
      _controller.stop();
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final fanColor = widget.isOn
        ? const Color(0xFF2858B8)
        : const Color(0xFF94A3B8);

    return AnimatedBuilder(
      animation: _controller,
      builder: (context, child) {
        return Transform.rotate(
          angle: _controller.value *
              2 *
              3.141592653589793,
          child: child,
        );
      },
      child: CustomPaint(
        size: Size(widget.size, widget.size),
        painter: _VirtualFanPainter(
          color: fanColor,
        ),
      ),
    );
  }
}

class _VirtualFanPainter extends CustomPainter {
  final Color color;

  _VirtualFanPainter({
    required this.color,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(
      size.width / 2,
      size.height / 2,
    );

    final scale = size.width / 70;

    final bladePaint = Paint()
      ..color = color
      ..style = PaintingStyle.fill
      ..isAntiAlias = true;

    for (int i = 0; i < 4; i++) {
      canvas.save();

      canvas.translate(
        center.dx,
        center.dy,
      );

      canvas.rotate(
        i * 3.141592653589793 / 2,
      );

      final blade = Path()
        ..moveTo(-3 * scale, -5 * scale)
        ..cubicTo(
          -8 * scale,
          -14 * scale,
          -22 * scale,
          -13 * scale,
          -25 * scale,
          -26 * scale,
        )
        ..cubicTo(
          -27 * scale,
          -34 * scale,
          -13 * scale,
          -34 * scale,
          -7 * scale,
          -29 * scale,
        )
        ..cubicTo(
          -2 * scale,
          -24 * scale,
          1 * scale,
          -14 * scale,
          3 * scale,
          -5 * scale,
        )
        ..close();

      canvas.drawPath(
        blade,
        bladePaint,
      );

      canvas.restore();
    }

    canvas.drawCircle(
      center,
      7 * scale,
      Paint()..color = const Color(0xFF0E3460),
    );

    canvas.drawCircle(
      center,
      3.5 * scale,
      Paint()..color = Colors.white,
    );
  }

  @override
  bool shouldRepaint(
    covariant _VirtualFanPainter oldDelegate,
  ) {
    return oldDelegate.color != color;
  }
}

// ------------------------------------------------------
// BACKGROUND
// ------------------------------------------------------

class _RoomsBackgroundPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;

    final topArc = Path()
      ..moveTo(0, 0)
      ..lineTo(w * 0.55, 0)
      ..cubicTo(
        w * 0.42,
        h * 0.10,
        w * 0.15,
        h * 0.13,
        0,
        h * 0.22,
      )
      ..close();

    canvas.drawPath(
      topArc,
      Paint()..color = const Color(0xFFE7EFFC),
    );

    final wave1 = Path()
      ..moveTo(0, h * 0.80)
      ..cubicTo(
        w * 0.30,
        h * 0.76,
        w * 0.70,
        h * 0.83,
        w,
        h * 0.78,
      )
      ..lineTo(w, h)
      ..lineTo(0, h)
      ..close();

    canvas.drawPath(
      wave1,
      Paint()..color = const Color(0xFFD9E8FC),
    );

    final wave2 = Path()
      ..moveTo(0, h * 0.85)
      ..cubicTo(
        w * 0.35,
        h * 0.81,
        w * 0.72,
        h * 0.88,
        w,
        h * 0.83,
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
  bool shouldRepaint(
    covariant _RoomsBackgroundPainter oldDelegate,
  ) {
    return false;
  }
}
