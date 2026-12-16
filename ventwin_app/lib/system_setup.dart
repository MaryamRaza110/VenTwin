
import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:geolocator/geolocator.dart';
import 'package:geocoding/geocoding.dart';

import 'dashboard_shell.dart';
import 'mqtt_service.dart';

const Color venTwinNavy = Color(0xFF0E3460);
const Color venTwinBlue = Color(0xFF3477E8);
const Color venTwinMuted = Color(0xFF64748B);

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
  final _formKey = GlobalKey<FormState>();
  final _roomsController = TextEditingController(text: '1');

  // Geocoding package version 5.x
  final Geocoding _geocoding = Geocoding();

  // One controller for each room name.
  final List<TextEditingController> _roomNameControllers = [];

  bool _isSaving = false;
  bool _isGettingLocation = true;

  double _temperatureSet = 30;
  int _humiditySet = 70;

  String? _locationText;
  String? _locationError;

  @override
  void initState() {
    super.initState();

    // Initially, one room is selected.
    _roomNameControllers.add(TextEditingController());

    _getCurrentLocation();
  }

  @override
  void dispose() {
    _roomsController.dispose();

    for (final controller in _roomNameControllers) {
      controller.dispose();
    }

    super.dispose();
  }

  // =========================================
  // DYNAMIC ROOM NAME FIELDS
  // =========================================

  void _updateRoomFields(String value) {
    final count = int.tryParse(value) ?? 0;

    // Limit the maximum number of rooms.
    if (count < 0 || count > 100) return;

    setState(() {
      while (_roomNameControllers.length < count) {
        _roomNameControllers.add(TextEditingController());
      }

      while (_roomNameControllers.length > count) {
        _roomNameControllers.removeLast().dispose();
      }
    });
  }

  // =========================================
  // GET CURRENT GPS LOCATION AS CITY NAME
  // =========================================

  Future<void> _getCurrentLocation() async {
    if (mounted) {
      setState(() {
        _isGettingLocation = true;
        _locationError = null;
      });
    }

    try {
      final serviceEnabled =
          await Geolocator.isLocationServiceEnabled();

      if (!serviceEnabled) {
        throw Exception(
          'Please enable GPS/location services on your phone.',
        );
      }

      LocationPermission permission =
          await Geolocator.checkPermission();

      if (permission == LocationPermission.denied) {
        permission = await Geolocator.requestPermission();
      }

      if (permission == LocationPermission.denied) {
        throw Exception('Location permission was denied.');
      }

      if (permission == LocationPermission.deniedForever) {
        throw Exception(
          'Location permission is permanently denied. '
          'Please enable it in your phone settings.',
        );
      }

      // Get actual phone GPS position.
      final position = await Geolocator.getCurrentPosition(
        locationSettings: const LocationSettings(
          accuracy: LocationAccuracy.high,
          timeLimit: Duration(seconds: 25),
        ),
      );

      // Convert GPS coordinates into a readable address.
      final placemarks =
          await _geocoding.placemarkFromCoordinates(
        position.latitude,
        position.longitude,
      );

      if (placemarks.isEmpty) {
        throw Exception('Could not find your city name.');
      }

      final place = placemarks.first;

      final city = place.locality?.trim().isNotEmpty == true
          ? place.locality!.trim()
          : place.subAdministrativeArea?.trim() ?? '';

      final country = place.country?.trim() ?? '';

      final readableLocation = [
        city,
        country,
      ].where((part) => part.isNotEmpty).join(', ');

      if (readableLocation.isEmpty) {
        throw Exception('Could not determine your city and country.');
      }

      if (!mounted) return;

      setState(() {
        _locationText = readableLocation;
        _isGettingLocation = false;
        _locationError = null;
      });
    } catch (e) {
      if (!mounted) return;

      setState(() {
        _locationError = e.toString().replaceFirst(
          'Exception: ',
          '',
        );
        _isGettingLocation = false;
      });
    }
  }

  // =========================================
  // SHOW MESSAGE
  // =========================================

  void _showMessage(
    String message, {
    bool isError = false,
  }) {
    if (!mounted) return;

    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(message),
        backgroundColor: isError ? Colors.red : Colors.green,
        duration: const Duration(seconds: 6),
      ),
    );
  }

  // =========================================
  // SAVE SETTINGS TO SUPABASE
  // =========================================

  
Future<void> _saveSettings() async {
  if (!(_formKey.currentState?.validate() ?? false)) {
    return;
  }

  if (_isGettingLocation) {
    _showMessage(
      'Please wait while we detect your location.',
      isError: true,
    );
    return;
  }

  if (_locationText == null) {
    _showMessage(
      'Current location is required. Please refresh your location.',
      isError: true,
    );
    return;
  }

  setState(() {
    _isSaving = true;
  });

  try {
    final supabase = Supabase.instance.client;

    // Get the authenticated user from Supabase Authentication.
    final user = supabase.auth.currentUser;

    if (user == null) {
      throw Exception(
        'You are not signed in. Please sign in again.',
      );
    }

    // Get the actual UID from Authentication > Users.
    final String userId = user.id;

    // Get the authenticated user's email.
    final String emailToSave =
        user.email?.trim().isNotEmpty == true
            ? user.email!.trim()
            : widget.email.trim();

    if (emailToSave.isEmpty) {
      throw Exception('User email is missing.');
    }

    final roomNumber = int.parse(
      _roomsController.text.trim(),
    );

    // Collect room names.
    final roomNames = _roomNameControllers
        .map((controller) => controller.text.trim())
        .toList();

    // Insert a new record into Supabase.
    await supabase.from('VenTwin System Data').insert({
      'user_id': userId,
      'user_email': emailToSave,
      'user_name': widget.username,
      'set_temperature': _temperatureSet.round(),
      'set_humidity': _humiditySet,
      'number_of_rooms': roomNumber,
      'location': _locationText,
      'room_names': roomNames,
    });

    final mqttSent = await MqttService.publishSettingsOnce(
  temperature: _temperatureSet.toDouble(),
  humidity: _humiditySet,
);

if (!mqttSent) {
  debugPrint(
    'WARNING: Settings saved in Supabase, '
    'but MQTT publishing failed.',
  );
}

    
if (!mounted) return;

// Navigate to Dashboard after successful Supabase save.
Navigator.of(context, rootNavigator: true).pushAndRemoveUntil(
  MaterialPageRoute(
    builder: (context) => DashboardShell(
      email: emailToSave,
    ),
  ),
  (route) => false,
);

  } on PostgrestException catch (e) {
    _showMessage(
      'Supabase save failed: ${e.message}',
      isError: true,
    );
  } catch (e) {
    _showMessage(
      'Setup failed: ${e.toString().replaceFirst('Exception: ', '')}',
      isError: true,
    );
  } finally {
    if (mounted) {
      setState(() {
        _isSaving = false;
      });
    }
  }
}


  // =========================================
  // BUILD SCREEN
  // =========================================

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFFF4F8FF),
      body: Stack(
        children: [
          const Positioned.fill(
            child: _SystemWaves(),
          ),

          SafeArea(
            child: Center(
              child: SingleChildScrollView(
                padding: const EdgeInsets.symmetric(
                  horizontal: 20,
                  vertical: 14,
                ),
                child: ConstrainedBox(
                  constraints: const BoxConstraints(
                    maxWidth: 480,
                  ),
                  child: Column(
                    children: [
                      const _SystemBrand(),

                      const SizedBox(height: 24),

                      Container(
                        padding: const EdgeInsets.fromLTRB(
                          20,
                          22,
                          20,
                          24,
                        ),
                        decoration: BoxDecoration(
                          color: Colors.white.withOpacity(.97),
                          borderRadius: BorderRadius.circular(28),
                          boxShadow: [
                            BoxShadow(
                              color: venTwinNavy.withOpacity(.08),
                              blurRadius: 22,
                              offset: const Offset(0, 9),
                            ),
                          ],
                        ),
                        child: Form(
                          key: _formKey,
                          child: Column(
                            crossAxisAlignment:
                                CrossAxisAlignment.start,
                            children: [
                              const Row(
                                children: [
                                  Icon(
                                    Icons.home_work_rounded,
                                    color: venTwinNavy,
                                    size: 34,
                                  ),
                                  SizedBox(width: 12),
                                  Expanded(
                                    child: Text(
                                      'System Setup',
                                      style: TextStyle(
                                        color: venTwinNavy,
                                        fontSize: 26,
                                        fontWeight: FontWeight.w700,
                                      ),
                                    ),
                                  ),
                                ],
                              ),

                              const SizedBox(height: 6),

                              const Text(
                                'Configure your ventilation system',
                                style: TextStyle(
                                  color: venTwinMuted,
                                  fontSize: 15,
                                ),
                              ),

                              const SizedBox(height: 24),

                              // TEMPERATURE SETTING

                              Row(
                                children: [
                                  const Icon(
                                    Icons.thermostat,
                                    color: venTwinNavy,
                                    size: 28,
                                  ),
                                  const SizedBox(width: 10),
                                  const Expanded(
                                    child: Text(
                                      'Temperature Set',
                                      style: TextStyle(
                                        color: venTwinNavy,
                                        fontSize: 17,
                                        fontWeight: FontWeight.w600,
                                      ),
                                    ),
                                  ),
                                  Text(
                                    '${_temperatureSet.round()}°C',
                                    style: const TextStyle(
                                      color: venTwinNavy,
                                      fontSize: 18,
                                      fontWeight: FontWeight.w700,
                                    ),
                                  ),
                                ],
                              ),

                              Slider(
                                value: _temperatureSet,
                                min: 16,
                                max: 40,
                                divisions: 24,
                                activeColor: venTwinBlue,
                                label:
                                    '${_temperatureSet.round()}°C',
                                onChanged: (value) {
                                  setState(() {
                                    _temperatureSet = value;
                                  });
                                },
                              ),

                              const Row(
                                mainAxisAlignment:
                                    MainAxisAlignment.spaceBetween,
                                children: [
                                  Text(
                                    '16°C',
                                    style: TextStyle(
                                      color: venTwinMuted,
                                    ),
                                  ),
                                  Text(
                                    '40°C',
                                    style: TextStyle(
                                      color: venTwinMuted,
                                    ),
                                  ),
                                ],
                              ),

                              const SizedBox(height: 18),

                              // HUMIDITY SETTING

                              DropdownButtonFormField<int>(
                                value: _humiditySet,
                                decoration: _decoration(
                                  'Humidity Set',
                                  Icons.water_drop,
                                ),
                                items: [40, 50, 60, 70, 80, 90]
                                    .map(
                                      (v) => DropdownMenuItem(
                                        value: v,
                                        child: Text('$v%'),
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

                              const SizedBox(height: 22),

                              // CURRENT LOCATION

                              const Text(
                                'Current Location',
                                style: TextStyle(
                                  color: venTwinNavy,
                                  fontSize: 17,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),

                              const SizedBox(height: 10),

                              Container(
                                padding: const EdgeInsets.all(14),
                                decoration: BoxDecoration(
                                  color: const Color(0xFFEAF3FF),
                                  borderRadius:
                                      BorderRadius.circular(16),
                                  border: Border.all(
                                    color: const Color(0xFFDCE8FA),
                                  ),
                                ),
                                child: Row(
                                  children: [
                                    const Icon(
                                      Icons.location_on,
                                      color: venTwinBlue,
                                      size: 26,
                                    ),
                                    const SizedBox(width: 12),
                                    Expanded(
                                      child: _isGettingLocation
                                          ? const Text(
                                              'Getting your current location...',
                                              style: TextStyle(
                                                color: venTwinMuted,
                                              ),
                                            )
                                          : _locationText != null
                                              ? Text(
                                                  _locationText!,
                                                  style: const TextStyle(
                                                    color: venTwinNavy,
                                                    fontWeight:
                                                        FontWeight.w600,
                                                  ),
                                                )
                                              : Text(
                                                  _locationError ??
                                                      'Location unavailable',
                                                  style: const TextStyle(
                                                    color: Colors.red,
                                                    fontSize: 13,
                                                  ),
                                                ),
                                    ),
                                    if (_isGettingLocation)
                                      const SizedBox(
                                        height: 20,
                                        width: 20,
                                        child:
                                            CircularProgressIndicator(
                                          strokeWidth: 2,
                                          color: venTwinBlue,
                                        ),
                                      )
                                    else
                                      IconButton(
                                        onPressed: _getCurrentLocation,
                                        icon: const Icon(
                                          Icons.refresh,
                                          color: venTwinBlue,
                                        ),
                                        tooltip: 'Refresh location',
                                      ),
                                  ],
                                ),
                              ),

                              const SizedBox(height: 22),

                              // NUMBER OF ROOMS

                              TextFormField(
                                controller: _roomsController,
                                keyboardType: TextInputType.number,
                                decoration: _decoration(
                                  'No. of Rooms',
                                  Icons.bed,
                                ),
                                onChanged: _updateRoomFields,
                                validator: (value) {
                                  final count = int.tryParse(
                                    value?.trim() ?? '',
                                  );

                                  if (count == null ||
                                      count < 1 ||
                                      count > 100) {
                                    return 'Enter a number between 1 and 100';
                                  }

                                  return null;
                                },
                              ),

                              const SizedBox(height: 18),

                              // DYNAMIC ROOM NAME FIELDS

                              if (_roomNameControllers.isNotEmpty)
                                const Text(
                                  'Room Names',
                                  style: TextStyle(
                                    color: venTwinNavy,
                                    fontSize: 17,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),

                              if (_roomNameControllers.isNotEmpty)
                                const SizedBox(height: 12),

                              ...List.generate(
                                _roomNameControllers.length,
                                (index) {
                                  return Padding(
                                    padding:
                                        const EdgeInsets.only(
                                      bottom: 14,
                                    ),
                                    child: TextFormField(
                                      controller:
                                          _roomNameControllers[index],
                                      textCapitalization:
                                          TextCapitalization.words,
                                      decoration: _decoration(
                                        'Room ${index + 1} Name',
                                        Icons.meeting_room,
                                      ),
                                      validator: (value) {
                                        if (value == null ||
                                            value.trim().isEmpty) {
                                          return 'Please enter Room ${index + 1} name';
                                        }

                                        return null;
                                      },
                                    ),
                                  );
                                },
                              ),

                              const SizedBox(height: 12),

                              // SAVE BUTTON

                              SizedBox(
                                width: double.infinity,
                                height: 58,
                                child: FilledButton(
                                  onPressed: _isSaving
                                      ? null
                                      : _saveSettings,
                                  style: FilledButton.styleFrom(
                                    backgroundColor: venTwinBlue,
                                    shape: RoundedRectangleBorder(
                                      borderRadius:
                                          BorderRadius.circular(18),
                                    ),
                                  ),
                                  child: _isSaving
                                      ? const SizedBox(
                                          height: 24,
                                          width: 24,
                                          child:
                                              CircularProgressIndicator(
                                            color: Colors.white,
                                            strokeWidth: 2,
                                          ),
                                        )
                                      : const Row(
                                          mainAxisAlignment:
                                              MainAxisAlignment.center,
                                          children: [
                                            Text(
                                              'Save Settings',
                                              style: TextStyle(
                                                fontSize: 19,
                                                fontWeight:
                                                    FontWeight.w600,
                                              ),
                                            ),
                                            SizedBox(width: 10),
                                            Icon(Icons.arrow_forward),
                                          ],
                                        ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  // =========================================
  // INPUT DECORATION
  // =========================================

  InputDecoration _decoration(
    String hint,
    IconData icon,
  ) {
    return InputDecoration(
      hintText: hint,
      prefixIcon: Icon(
        icon,
        color: venTwinNavy,
      ),
      filled: true,
      fillColor: const Color(0xFFFCFDFF),
      contentPadding: const EdgeInsets.symmetric(
        horizontal: 14,
        vertical: 17,
      ),
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(16),
        borderSide: const BorderSide(
          color: Color(0xFFDCE1EA),
        ),
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(16),
        borderSide: const BorderSide(
          color: Color(0xFFDCE1EA),
        ),
      ),
    );
  }
}

// =========================================
// BACKGROUND DESIGN
// =========================================

class _SystemWaves extends StatelessWidget {
  const _SystemWaves();

  @override
  Widget build(BuildContext context) {
    return CustomPaint(
      painter: _SystemWavesPainter(),
      child: const SizedBox.expand(),
    );
  }
}

class _SystemWavesPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;

    final top = Path()
      ..moveTo(0, 0)
      ..lineTo(w * .52, 0)
      ..cubicTo(
        w * .4,
        h * .13,
        w * .16,
        h * .16,
        0,
        h * .29,
      )
      ..close();

    canvas.drawPath(
      top,
      Paint()..color = const Color(0xFFE2EEFF),
    );

    final bottom = Path()
      ..moveTo(0, h * .92)
      ..cubicTo(
        w * .3,
        h * .86,
        w * .68,
        h * .98,
        w,
        h * .9,
      )
      ..lineTo(w, h)
      ..lineTo(0, h)
      ..close();

    canvas.drawPath(
      bottom,
      Paint()..color = const Color(0xFFB7D2FA),
    );
  }

  @override
  bool shouldRepaint(
    covariant CustomPainter oldDelegate,
  ) => false;
}

// =========================================
// BRAND
// =========================================

class _SystemBrand extends StatelessWidget {
  const _SystemBrand();

  @override
  Widget build(BuildContext context) {
    return const Column(
      children: [
        Icon(
          Icons.house_rounded,
          color: venTwinNavy,
          size: 76,
        ),
        Text(
          'VenTwin',
          style: TextStyle(
            fontSize: 43,
            fontWeight: FontWeight.w800,
            color: venTwinNavy,
            letterSpacing: -1,
          ),
        ),
        Text(
          'Smart Ventilation System',
          style: TextStyle(
            fontSize: 18,
            color: venTwinMuted,
          ),
        ),
      ],
    );
  }
}
