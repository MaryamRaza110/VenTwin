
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

  late final String clientId =
      'ventwin-rooms-${DateTime.now().millisecondsSinceEpoch}';

  // Supply your rotated MQTT credentials using --dart-define.
  static const String username = 'mq-jbsc2wqydw';

  static const String password = 'VenTwinRooms';

  static const String telemetryTopic =
      'venttwin/device01/telemetry';

  static const String physicalScheduleTopic =
      'venttwin/device01/physical_schedule';

  MqttServerClient? _mqttClient;

  bool _mqttConnected = false;
  bool _mqttConnecting = false;

  Map<String, dynamic>? _liveTelemetry;

  // --------------------------------------------------
  // TIMERS AND ROOM DATA
  // --------------------------------------------------

  Timer? _refreshTimer;
  Timer? _roomDataSyncTimer;

  bool _isLoading = true;
  bool _isLoadingRooms = false;
  bool _isSyncingRoomData = false;
  bool _initialRoomValuesSeeded = false;

  String? _errorMessage;

  List<Map<String, dynamic>> _rooms = [];

  Map<String, Map<String, dynamic>> _roomSettings = {};

  // Thresholds are loaded from the latest Edit Setup record.
  double? _setTemperatureThreshold;
  double? _setHumidityThreshold;

  final math.Random _random = math.Random();

  static const Color navy = Color(0xFF0E3460);
  static const Color blue = Color(0xFF2858B8);
  static const Color muted = Color(0xFF5D6B7E);

  @override
  void initState() {
    super.initState();

    WidgetsBinding.instance.addObserver(this);

    _loadRooms();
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

    // Generate virtual readings, evaluate automatic fan control, and save to Supabase every minute.
    _roomDataSyncTimer = Timer.periodic(
      const Duration(minutes: 1),
      (_) {
        _syncRoomReadingsToSupabase();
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
        debugPrint('Rooms subscribed successfully: $topic');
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

            debugPrint('Rooms MQTT data received: $payload');

            try {
              final decoded = jsonDecode(payload);

              if (decoded is Map) {
                final data = Map<String, dynamic>.from(decoded);

                if (!mounted) return;

                setState(() {
                  _liveTelemetry = data;
                });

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

      debugPrint('Rooms subscribed to $telemetryTopic');

      // Publish the latest saved Room 1 schedule.
      await _publishCurrentPhysicalSchedule();

      if (mounted) {
        setState(() {});
      }
    } catch (e) {
      _mqttConnected = false;

      debugPrint('Rooms MQTT connection error: $e');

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

    if (rawNames is! List) {
      return [];
    }

    final List<String> roomNames = [];

    for (final item in rawNames) {
      final name = item.toString().trim();

      if (name.isNotEmpty && !roomNames.contains(name)) {
        roomNames.add(name);
      }
    }

    return roomNames;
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
          _errorMessage = 'Please log in to view your rooms.';
        });

        return;
      }

      // 1. Read the same thresholds saved by System Setup.
      // These are the values also published to the physical ESP32.
      final setupResponse = await supabase
          .from('Edit Setup')
          .select('set_temperature, set_humidity')
          .eq('user_id', user.id)
          .order('created_at', ascending: false)
          .limit(1)
          .maybeSingle();

      _setTemperatureThreshold =
          _toNullableDouble(setupResponse?['set_temperature']);
      _setHumidityThreshold =
          _toNullableDouble(setupResponse?['set_humidity']);

      debugPrint(
        'Virtual room thresholds loaded: temperature=$_setTemperatureThreshold, '
        'humidity=$_setHumidityThreshold',
      );

      // 2. Load the user's rooms directly from ventwin_rooms.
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

      // 3. Load saved room names, schedules and display names.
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
        _rooms = updatedRooms;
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

      // Seed virtual room readings once when rooms first load.
      if (!_initialRoomValuesSeeded && updatedRooms.isNotEmpty) {
        _initialRoomValuesSeeded = true;

        unawaited(_syncRoomReadingsToSupabase());
      }
    } catch (e) {
      debugPrint('Rooms loading error: $e');

      if (!mounted) return;

      setState(() {
        _isLoading = false;
        _errorMessage = 'Unable to load room information.';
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
  // GENERATE VIRTUAL ROOM VALUES
  // --------------------------------------------------

  double _generateVirtualTemperature() {
    // Random temperature between 18 and 28 degrees Celsius.
    return 18 + _random.nextDouble() * 10;
  }

  double _generateVirtualHumidity() {
    // Random humidity between 35 and 75 percent.
    return 35 + _random.nextDouble() * 40;
  }

  // --------------------------------------------------
  // AUTOMATIC VIRTUAL FAN CONTROL
  // --------------------------------------------------

  String _calculateVirtualFanStatus({
    required double temperature,
    required double humidity,
    required bool previousFanOn,
  }) {
    final temperatureThreshold = _setTemperatureThreshold;
    final humidityThreshold = _setHumidityThreshold;

    // Each configured threshold works independently for turning ON.
    final temperatureExceeded = temperatureThreshold != null &&
        temperature >= temperatureThreshold;
    final humidityExceeded = humidityThreshold != null &&
        humidity >= humidityThreshold;

    if (temperatureExceeded || humidityExceeded) {
      return 'ON';
    }

    // Use hysteresis to prevent rapid ON/OFF switching. A threshold
    // that was not configured does not block the other threshold.
    final temperatureSafe = temperatureThreshold == null ||
        temperature <= temperatureThreshold - 1;
    final humiditySafe = humidityThreshold == null ||
        humidity <= humidityThreshold - 5;

    if (temperatureSafe && humiditySafe) {
      return 'OFF';
    }

    return previousFanOn ? 'ON' : 'OFF';
  }

  // --------------------------------------------------
  // SAVE ROOM READINGS TO SUPABASE
  // --------------------------------------------------

  Future<void> _syncRoomReadingsToSupabase() async {
    if (_isSyncingRoomData || _rooms.isEmpty) return;

    final user = supabase.auth.currentUser;

    if (user == null) return;

    _isSyncingRoomData = true;

    try {
      for (int index = 0; index < _rooms.length; index++) {
        if (!mounted) return;

        final room = _rooms[index];

        final roomId = room['id'];

        if (roomId == null) {
          debugPrint(
            'Room ${room['room_name']} has no database ID. '
            'Skipping update.',
          );
          continue;
        }

        double? temperature;
        double? humidity;
        String? fanStatus;

        if (index == 0) {
          // Physical Room 1 receives real ESP32 MQTT readings.
          if (_liveTelemetry == null) {
            debugPrint(
              'Physical room: Waiting for MQTT telemetry.',
            );
            continue;
          }

          temperature = _toNullableDouble(
            _liveTelemetry!['temperature'],
          );

          humidity = _toNullableDouble(
            _liveTelemetry!['humidity'],
          );

          fanStatus = _physicalFanStatus();

          // Do not save incomplete physical readings.
          if (temperature == null ||
              humidity == null ||
              fanStatus == null) {
            debugPrint(
              'Physical room: Temperature, humidity or fan '
              'telemetry is missing. Skipping update.',
            );
            continue;
          }
        } else {
          // Virtual rooms receive generated readings and use the same
          // thresholds configured in System Setup.
          temperature = _generateVirtualTemperature();
          humidity = _generateVirtualHumidity();

          final previousFanOn = _isFanOn(
            room['fan'] ?? room['room_fan_status'],
          );

          fanStatus = _calculateVirtualFanStatus(
            temperature: temperature,
            humidity: humidity,
            previousFanOn: previousFanOn,
          );
        }

        final updateData = {
          'current_temperature': temperature,
          'current_humidity': humidity,
          'room_fan_status': fanStatus,
        };

        await supabase
            .from('ventwin_rooms')
            .update(updateData)
            .eq('id', roomId)
            .eq('user_id', user.id);

        // Update local values with the exact values saved.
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
          'Room saved: ${room['room_name']} | '
          'Temperature: ${temperature.toStringAsFixed(1)} | '
          'Humidity: ${humidity.toStringAsFixed(1)} | '
          'Fan: ${fanStatus ?? 'NULL'}',
        );
      }

      if (mounted) {
        setState(() {});
      }
    } catch (e) {
      debugPrint('Room readings Supabase update error: $e');
    } finally {
      _isSyncingRoomData = false;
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

    debugPrint('Room 1 schedule published: $payload');
  }

  Future<void> _publishCurrentPhysicalSchedule() async {
    try {
      final user = supabase.auth.currentUser;

      if (user == null) return;

      final roomNames = await _loadConfiguredRoomNames(user.id);

      if (roomNames.isEmpty) {
        await _publishPhysicalSchedule(enabled: false);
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

      final date = saved?['schedule_date']?.toString();
      final start = saved?['start_time']?.toString();
      final stop = saved?['stop_time']?.toString();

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

      final hour = time.hour.toString().padLeft(2, '0');
      final minute = time.minute.toString().padLeft(2, '0');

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
      'updated_at': DateTime.now().toUtc().toIso8601String(),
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

    final existing = _roomSettings[originalRoomName] ?? {};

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

    TimeOfDay? startTime = _parseTime(existing['start_time']);
    TimeOfDay? stopTime = _parseTime(existing['stop_time']);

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
                          borderRadius: BorderRadius.circular(12),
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
                    final newName = nameController.text.trim();

                    if (newName.isEmpty) {
                      ScaffoldMessenger.of(context).showSnackBar(
                        const SnackBar(
                          content: Text(
                            'Please enter a room name.',
                          ),
                        ),
                      );
                      return;
                    }

                    if ((startTime != null || stopTime != null) &&
                        selectedDate == null) {
                      ScaffoldMessenger.of(context).showSnackBar(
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
                      ScaffoldMessenger.of(context).showSnackBar(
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

                      ScaffoldMessenger.of(context).showSnackBar(
                        const SnackBar(
                          content: Text(
                            'Room settings saved successfully.',
                          ),
                        ),
                      );
                    } catch (e) {
                      if (!mounted) return;

                      ScaffoldMessenger.of(context).showSnackBar(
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
            Icon(icon, color: blue, size: 21),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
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

    return TimeOfDay(hour: hour, minute: minute);
  }

  // --------------------------------------------------
  // ROOM DISPLAY HELPERS
  // --------------------------------------------------

  String _displayRoomName(Map<String, dynamic> room) {
    final original =
        room['room_name']?.toString() ?? 'Room';

    return _roomSettings[original]?['room_name']?.toString() ??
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
                constraints: const BoxConstraints(maxWidth: 480),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Padding(
                      padding: const EdgeInsets.fromLTRB(
                        20, 20, 20, 12,
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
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
                                color: _mqttConnected
                                    ? Colors.green
                                    : Colors.red,
                              ),
                              const SizedBox(width: 5),
                              Text(
                                _mqttConnected ? 'Live' : 'Offline',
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

  Widget _buildRoomContent() {
    if (_isLoading) {
      return const Center(
        child: CircularProgressIndicator(color: blue),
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

    return GridView.builder(
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 25),
      gridDelegate:
          const SliverGridDelegateWithFixedCrossAxisCount(
        crossAxisCount: 2,
        crossAxisSpacing: 14,
        mainAxisSpacing: 14,
        childAspectRatio: 1,
      ),
      itemCount: _rooms.length,
      itemBuilder: (context, index) {
        return _buildRoomCard(_rooms[index], index);
      },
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

    // First room uses live ESP32 readings.
    // Other rooms use the values saved in Supabase.
    final telemetry = isPhysicalRoom
        ? {
            ...room,
            if (_liveTelemetry?['temperature'] != null)
              'temperature': _liveTelemetry!['temperature'],
            if (_liveTelemetry?['humidity'] != null)
              'humidity': _liveTelemetry!['humidity'],
            if (_liveTelemetry?['fan'] != null)
              'fan': _liveTelemetry!['fan'],
            if (_liveTelemetry?['fan_status'] != null &&
                _liveTelemetry?['fan'] == null)
              'fan': _liveTelemetry!['fan_status'],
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
        _roomSettings[originalName]?['start_time'] != null &&
        _roomSettings[originalName]?['stop_time'] != null;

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
    _roomDataSyncTimer?.cancel();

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
          angle: _controller.value * 2 * 3.141592653589793,
          child: child,
        );
      },
      child: CustomPaint(
        size: Size(widget.size, widget.size),
        painter: _VirtualFanPainter(color: fanColor),
      ),
    );
  }
}

class _VirtualFanPainter extends CustomPainter {
  final Color color;

  _VirtualFanPainter({required this.color});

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
      canvas.translate(center.dx, center.dy);
      canvas.rotate(i * 3.141592653589793 / 2);

      final blade = Path()
        ..moveTo(-3 * scale, -5 * scale)
        ..cubicTo(
          -8 * scale, -14 * scale,
          -22 * scale, -13 * scale,
          -25 * scale, -26 * scale,
        )
        ..cubicTo(
          -27 * scale, -34 * scale,
          -13 * scale, -34 * scale,
          -7 * scale, -29 * scale,
        )
        ..cubicTo(
          -2 * scale, -24 * scale,
          1 * scale, -14 * scale,
          3 * scale, -5 * scale,
        )
        ..close();

      canvas.drawPath(blade, bladePaint);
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
        w * 0.42, h * 0.10,
        w * 0.15, h * 0.13,
        0, h * 0.22,
      )
      ..close();

    canvas.drawPath(
      topArc,
      Paint()..color = const Color(0xFFE7EFFC),
    );

    final wave1 = Path()
      ..moveTo(0, h * 0.80)
      ..cubicTo(
        w * 0.30, h * 0.76,
        w * 0.70, h * 0.83,
        w, h * 0.78,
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
        w * 0.35, h * 0.81,
        w * 0.72, h * 0.88,
        w, h * 0.83,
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
  ) => false;
}
