
import 'dart:async';


import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:geolocator/geolocator.dart';
import 'package:geocoding/geocoding.dart' as geocoding;

import 'dashboard_shell.dart';
import 'mqtt_service.dart';

import 'package:geocoding/geocoding.dart';

final Geocoding _geocoding = Geocoding();


const Color venTwinNavy = Color(0xFF102A43);
const Color venTwinBlue = Color(0xFF247BA0);
const Color venTwinGreen = Color(0xFF2EAD78);

class SystemSetupScreen extends StatefulWidget {
  const SystemSetupScreen({
    super.key,
    required this.username,
    required this.email,
  });

  final String username;
  final String email;

  @override
  State<SystemSetupScreen> createState() =>
      _SystemSetupScreenState();
}

class _SystemSetupScreenState extends State<SystemSetupScreen> {
  final SupabaseClient supabase = Supabase.instance.client;

  final TextEditingController _roomCountController =
      TextEditingController();

  final List<TextEditingController> _roomControllers = [];

  double _temperatureSet = 30;
  int _humiditySet = 70;

  String _location = 'Getting location...';

  bool _isSaving = false;

  @override
  void initState() {
    super.initState();
    _getCurrentLocation();
  }

  @override
  void dispose() {
    _roomCountController.dispose();

    for (final controller in _roomControllers) {
      controller.dispose();
    }

    super.dispose();
  }

  // ==========================================
  // GET CURRENT LOCATION
  // ==========================================

  Future<void> _getCurrentLocation() async {
    try {
      final serviceEnabled =
          await Geolocator.isLocationServiceEnabled();

      if (!serviceEnabled) {
        if (mounted) {
          setState(() {
            _location = 'Location services disabled';
          });
        }
        return;
      }

      LocationPermission permission =
          await Geolocator.checkPermission();

      if (permission == LocationPermission.denied) {
        permission = await Geolocator.requestPermission();
      }

      if (permission == LocationPermission.denied ||
          permission == LocationPermission.deniedForever) {
        if (mounted) {
          setState(() {
            _location = 'Location permission denied';
          });
        }
        return;
      }

      final position = await Geolocator.getCurrentPosition(
        desiredAccuracy: LocationAccuracy.high,
      );

      final List<geocoding.Placemark> placemarks =
    await _geocoding.placemarkFromCoordinates(
  position.latitude,
  position.longitude,
);

      if (placemarks.isNotEmpty) {
  final geocoding.Placemark place = placemarks.first;

        final addressParts = [
          place.street ?? '',
          place.locality ?? '',
          place.administrativeArea ?? '',
          place.country ?? '',
        ];

        final address = addressParts
            .where((value) => value.isNotEmpty)
            .join(', ');

        if (mounted) {
          setState(() {
            _location = address.isEmpty
                ? 'Location unavailable'
                : address;
          });
        }
      }
    } catch (e) {
      debugPrint('Location error: $e');

      if (mounted) {
        setState(() {
          _location = 'Unable to get location';
        });
      }
    }
  }

  // ==========================================
  // GENERATE ROOM FIELDS
  // ==========================================

  void _updateRoomFields() {
    final count =
        int.tryParse(_roomCountController.text.trim()) ?? -1;

    if (count < 0 || count > 20) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Please enter between 0 and 20 rooms.'),
        ),
      );
      return;
    }

    setState(() {
      for (final controller in _roomControllers) {
        controller.dispose();
      }

      _roomControllers.clear();

      for (int i = 0; i < count; i++) {
        _roomControllers.add(TextEditingController());
      }
    });
  }

  // ==========================================
  // CONVERT MQTT FAN STATUS
  // ==========================================

  String? _normalizeFanStatus(dynamic value) {
    if (value == null) return null;

    if (value is bool) {
      return value ? 'ON' : 'OFF';
    }

    final status = value.toString().trim().toUpperCase();

    if (status == 'ON' ||
        status == 'TRUE' ||
        status == '1') {
      return 'ON';
    }

    if (status == 'OFF' ||
        status == 'FALSE' ||
        status == '0') {
      return 'OFF';
    }

    return null;
  }

  // ==========================================
  // GET ACTUAL PHYSICAL FAN STATUS FROM ESP32
  // ==========================================

  Future<String?> _getPhysicalFanStatus() async {
    final mqtt = MqttService(
      clientId:
          'ventwin-room-status-${DateTime.now().millisecondsSinceEpoch}',
    );

    try {
      debugPrint('Connecting to MQTT for physical fan status...');

      final connected = await mqtt.connect();

      if (!connected) {
        debugPrint('Could not connect to MQTT for fan status.');
        return null;
      }

      debugPrint('Waiting for ESP32 fan telemetry...');

      final telemetry = await mqtt.dataStream
          .firstWhere(
            (data) =>
                data.containsKey('fan') ||
                data.containsKey('fan_status'),
          )
          .timeout(const Duration(seconds: 8));

      final rawStatus =
          telemetry['fan'] ?? telemetry['fan_status'];

      final status = _normalizeFanStatus(rawStatus);

      debugPrint('Physical fan MQTT status: $status');

      return status;
    } on TimeoutException {
      debugPrint('No fan telemetry received within 8 seconds.');
      return null;
    } catch (e) {
      debugPrint('Physical fan status error: $e');
      return null;
    } finally {
      mqtt.dispose();
    }
  }

  // ==========================================
  // SAVE INDIVIDUAL ROOMS IN SUPABASE
  // ==========================================

  Future<void> _saveRoomsToSupabase({
    required String userId,
    required String userEmail,
    required String username,
    required List<String> roomNames,
    required String? physicalFanStatus,
  }) async {
    if (roomNames.isEmpty) {
      debugPrint('No rooms to save.');
      return;
    }

    final List<Map<String, dynamic>> roomRows = [];

    for (int i = 0; i < roomNames.length; i++) {
      final bool isPhysicalRoom = i == 0;

      roomRows.add({
        'user_id': userId,
        'user_email': userEmail,
        'username': username,
        'room_name': roomNames[i],

        // Schedule is NULL for now.
        'room_schedule_time': null,

        // Timer is zero for every room.
        'fan_timer': 0,

        // First room: actual ESP32 status.
        // Other rooms: NULL because they are virtual.
        'room_fan_status': isPhysicalRoom
            ? physicalFanStatus
            : null,
      });
    }

    await supabase
        .from('ventwin_rooms')
        .insert(roomRows);

    debugPrint('Rooms saved successfully: ${roomRows.length}');

    for (final row in roomRows) {
      debugPrint('Saved room: ${row['room_name']}');
      debugPrint('Fan status: ${row['room_fan_status']}');
    }
  }

  // ==========================================
  // SAVE COMPLETE SYSTEM SETUP
  // ==========================================

  
Future<void> _saveSetup() async {
  if (_isSaving) return;

  final user = supabase.auth.currentUser;

  if (user == null) {
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        content: Text('Please log in first.'),
      ),
    );
    return;
  }

  final roomCount =
      int.tryParse(_roomCountController.text.trim());

  if (roomCount == null || roomCount < 0 || roomCount > 20) {
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        content: Text('Please enter a valid room count (0–20).'),
      ),
    );
    return;
  }

  if (_roomControllers.length != roomCount) {
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        content: Text('Please generate your room fields first.'),
      ),
    );
    return;
  }

  final roomNames = _roomControllers
      .map((controller) => controller.text.trim())
      .toList();

  if (roomNames.any((name) => name.isEmpty)) {
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        content: Text('Please enter all room names.'),
      ),
    );
    return;
  }

  final username = widget.username.trim();

  final userEmail = widget.email.trim().isNotEmpty
      ? widget.email.trim()
      : (user.email ?? '');

  setState(() {
    _isSaving = true;
  });

  try {
    // STEP 1: Save the main system setup.
    await supabase.from('VenTwin System Data').insert({
      'user_id': user.id,
      'user_email': userEmail,
      'user_name': username,
      'set_temperature': _temperatureSet,
      'set_humidity': _humiditySet,
      'number_of_rooms': roomCount,
      'location': _location,
      'room_names': roomNames,
    });

    debugPrint('Main system setup saved successfully.');

    if (!mounted) return;

    // STEP 2: Navigate immediately after the main save succeeds.
    Navigator.of(context).pushReplacement(
      MaterialPageRoute(
        builder: (_) => DashboardShell(
          email: userEmail,
        ),
      ),
    );

    // STEP 3: Publish settings to MQTT separately.
    // MQTT failure must not stop dashboard navigation.
    try {
      final mqttSent = await MqttService.publishSettingsOnce(
        temperature: _temperatureSet,
        humidity: _humiditySet,
      );

      debugPrint('MQTT settings published: $mqttSent');
    } catch (e) {
      debugPrint('MQTT publishing error: $e');
    }

    // STEP 4: Save individual room records separately.
    try {
      String? physicalFanStatus;

      if (roomNames.isNotEmpty) {
        physicalFanStatus = await _getPhysicalFanStatus();
      }

      await _saveRoomsToSupabase(
        userId: user.id,
        userEmail: userEmail,
        username: username,
        roomNames: roomNames,
        physicalFanStatus: physicalFanStatus,
      );

      debugPrint('Room records saved successfully.');
    } catch (e) {
      debugPrint('Room saving error: $e');
    }
  } catch (e) {
    debugPrint('Main system setup saving error: $e');

    if (!mounted) return;

    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text('Could not save system setup: $e'),
        backgroundColor: Colors.red,
        duration: const Duration(seconds: 7),
      ),
    );
  } finally {
    if (mounted) {
      setState(() {
        _isSaving = false;
      });
    }
  }
}


  // ==========================================
  // UI HELPERS
  // ==========================================

  Widget _sectionTitle(String title) {
    return Text(
      title,
      style: const TextStyle(
        fontSize: 18,
        fontWeight: FontWeight.bold,
        color: venTwinNavy,
      ),
    );
  }

  Widget _textField({
    required TextEditingController controller,
    required String label,
    required IconData icon,
    TextInputType keyboardType = TextInputType.text,
  }) {
    return TextField(
      controller: controller,
      keyboardType: keyboardType,
      decoration: InputDecoration(
        labelText: label,
        prefixIcon: Icon(
          icon,
          color: venTwinBlue,
        ),
        filled: true,
        fillColor: Colors.white,
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
        ),
      ),
    );
  }

  // ==========================================
  // BUILD UI
  // ==========================================

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFFF4F7FA),

      appBar: AppBar(
        title: const Text(
          'VenTwin System Setup',
          style: TextStyle(
            color: Colors.white,
            fontWeight: FontWeight.bold,
          ),
        ),
        backgroundColor: venTwinNavy,
        iconTheme: const IconThemeData(
          color: Colors.white,
        ),
        centerTitle: true,
      ),

      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(20),

          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,

            children: [
              const Text(
                'Welcome to VenTwin',
                style: TextStyle(
                  fontSize: 24,
                  fontWeight: FontWeight.bold,
                  color: venTwinNavy,
                ),
              ),

              const SizedBox(height: 8),

              const Text(
                'Configure your smart ventilation system.',
                style: TextStyle(
                  fontSize: 15,
                  color: Colors.black54,
                ),
              ),

              const SizedBox(height: 20),

              _sectionTitle('System Location'),

              const SizedBox(height: 10),

              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(15),

                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(
                    color: Colors.grey.shade300,
                  ),
                ),

                child: Row(
                  children: [
                    const Icon(
                      Icons.location_on,
                      color: venTwinBlue,
                    ),

                    const SizedBox(width: 10),

                    Expanded(
                      child: Text(
                        _location,
                        style: const TextStyle(fontSize: 14),
                      ),
                    ),

                    IconButton(
                      onPressed: _getCurrentLocation,
                      icon: const Icon(
                        Icons.refresh,
                        color: venTwinBlue,
                      ),
                    ),
                  ],
                ),
              ),

              const SizedBox(height: 25),

              _sectionTitle('Temperature Threshold'),

              const SizedBox(height: 8),

              Text(
                '${_temperatureSet.toStringAsFixed(0)} °C',
                style: const TextStyle(
                  fontSize: 22,
                  fontWeight: FontWeight.bold,
                  color: venTwinBlue,
                ),
              ),

              Slider(
                value: _temperatureSet,
                min: 16,
                max: 40,
                divisions: 24,
                activeColor: venTwinBlue,
                label: '${_temperatureSet.toStringAsFixed(0)} °C',

                onChanged: (value) {
                  setState(() {
                    _temperatureSet = value;
                  });
                },
              ),

              const SizedBox(height: 15),

              _sectionTitle('Humidity Threshold'),

              const SizedBox(height: 10),

              DropdownButtonFormField<int>(
                value: _humiditySet,

                decoration: InputDecoration(
                  labelText: 'Select Humidity Threshold',

                  prefixIcon: const Icon(
                    Icons.water_drop,
                    color: venTwinBlue,
                  ),

                  filled: true,
                  fillColor: Colors.white,

                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                ),

                items: [40, 50, 60, 70, 80, 90]
                    .map(
                      (value) => DropdownMenuItem<int>(
                        value: value,
                        child: Text('$value %'),
                      ),
                    )
                    .toList(),

                onChanged: (value) {
                  if (value != null) {
                    setState(() {
                      _humiditySet = value;
                    });
                  }
                },
              ),

              const SizedBox(height: 25),

              _sectionTitle('Room Information'),

              const SizedBox(height: 12),

              _textField(
                controller: _roomCountController,
                label: 'Number of Rooms',
                icon: Icons.meeting_room,
                keyboardType: TextInputType.number,
              ),

              const SizedBox(height: 10),

              SizedBox(
                width: double.infinity,

                child: OutlinedButton.icon(
                  onPressed: _updateRoomFields,

                  icon: const Icon(Icons.add),

                  label: const Text('Generate Room Fields'),

                  style: OutlinedButton.styleFrom(
                    foregroundColor: venTwinBlue,

                    side: const BorderSide(
                      color: venTwinBlue,
                    ),

                    padding: const EdgeInsets.symmetric(
                      vertical: 13,
                    ),
                  ),
                ),
              ),

              const SizedBox(height: 12),

              ...List.generate(
                _roomControllers.length,

                (index) => Padding(
                  padding: const EdgeInsets.only(bottom: 12),

                  child: _textField(
                    controller: _roomControllers[index],
                    label: 'Room ${index + 1} Name',
                    icon: Icons.room,
                  ),
                ),
              ),

              const SizedBox(height: 25),

              SizedBox(
                width: double.infinity,

                child: ElevatedButton(
                  onPressed: _isSaving ? null : _saveSetup,

                  style: ElevatedButton.styleFrom(
                    backgroundColor: venTwinNavy,
                    foregroundColor: Colors.white,

                    padding: const EdgeInsets.symmetric(
                      vertical: 16,
                    ),

                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                  ),

                  child: _isSaving
                      ? const SizedBox(
                          height: 22,
                          width: 22,

                          child: CircularProgressIndicator(
                            color: Colors.white,
                            strokeWidth: 2,
                          ),
                        )
                      : const Text(
                          'Save System Setup',

                          style: TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                ),
              ),

              const SizedBox(height: 20),
            ],
          ),
        ),
      ),
    );
  }
}
