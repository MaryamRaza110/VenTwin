
import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'mqtt_service.dart';

class EditSetupScreen extends StatefulWidget {
  const EditSetupScreen({
    super.key,
    required this.recordId,
    required this.temperature,
    required this.humidity,
    required this.fanTimer,
    required this.totalRooms,
    required this.roomNames,
  });

  final dynamic recordId;
  final double temperature;
  final double humidity;
  final int fanTimer;
  final int totalRooms;
  final List<String> roomNames;

  @override
  State<EditSetupScreen> createState() => _EditSetupScreenState();
}

class _EditSetupScreenState extends State<EditSetupScreen> {
  final _formKey = GlobalKey<FormState>();

  late final TextEditingController _temperatureController;
  late final TextEditingController _humidityController;
  late final TextEditingController _timerController;

  late List<String> _roomNames;
  late int _totalRooms;

  bool _isSaving = false;

  static const Color navy = Color(0xFF0E3460);
  static const Color blue = Color(0xFF2858B8);
  static const Color muted = Color(0xFF5D6B7E);

  @override
  void initState() {
    super.initState();

    _temperatureController = TextEditingController(
      text: widget.temperature.toString(),
    );

    _humidityController = TextEditingController(
      text: widget.humidity.toInt().toString(),
    );

    _timerController = TextEditingController(
      text: widget.fanTimer.toInt().toString(),
    );

    _roomNames = List<String>.from(widget.roomNames);
    _totalRooms = widget.totalRooms;
  }

  @override
  void dispose() {
    _temperatureController.dispose();
    _humidityController.dispose();
    _timerController.dispose();
    super.dispose();
  }

  InputDecoration _inputDecoration({
    required String label,
    required String suffix,
    required IconData icon,
  }) {
    return InputDecoration(
      labelText: label,
      suffixText: suffix,
      prefixIcon: Icon(icon, color: blue),
      filled: true,
      fillColor: const Color(0xFFF7F9FD),
      labelStyle: const TextStyle(color: muted),
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(14),
        borderSide: const BorderSide(color: Color(0xFFD6DCE6)),
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(14),
        borderSide: const BorderSide(color: Color(0xFFD6DCE6)),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(14),
        borderSide: const BorderSide(color: blue, width: 1.5),
      ),
    );
  }

  
Future<void> _addRoom() async {
  final roomName = await showDialog<String>(
    context: context,
    builder: (dialogContext) => const _AddRoomDialog(),
  );

  if (!mounted || roomName == null || roomName.trim().isEmpty) {
    return;
  }

  setState(() {
    _roomNames.add(roomName.trim());
    _totalRooms = _roomNames.length;
  });
}


  

Future<void> _saveChanges() async {
  if (_isSaving) return;

  final form = _formKey.currentState;
  if (form == null || !form.validate()) return;

  final temperature =
      double.tryParse(_temperatureController.text.trim());

  final humidity =
      int.tryParse(_humidityController.text.trim());

  final timer =
      int.tryParse(_timerController.text.trim());

  if (temperature == null ||
      humidity == null ||
      timer == null) {
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        content: Text('Please enter valid values.'),
      ),
    );
    return;
  }

  final currentUser =
      Supabase.instance.client.auth.currentUser;

  if (currentUser == null) {
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        content: Text('Please sign in again.'),
      ),
    );
    return;
  }

  setState(() {
    _isSaving = true;
  });

  try {
    final supabase = Supabase.instance.client;

    await supabase.from('Edit Setup').insert({
      'user_id': currentUser.id,
      'user_email': currentUser.email,
      'set_temperature': temperature,
      'set_humidity': humidity,
      'fan_timer': timer,
      'number_of_rooms': _totalRooms,
      'room_names': _roomNames,
    });

    final mqttSent = await MqttService.publishSettingsOnce(
  temperature: temperature,
  humidity: humidity,
);

if (!mqttSent) {
  debugPrint(
    'WARNING: Edit Setup saved in Supabase, '
    'but MQTT publishing failed.',
  );
}

    if (!mounted) return;

    Navigator.of(context).pop(true);
  } catch (e) {
    debugPrint('EDIT SETUP INSERT ERROR: $e');

    if (!mounted) return;

    setState(() {
      _isSaving = false;
    });

    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text('Unable to save changes: $e'),
        duration: const Duration(seconds: 8),
      ),
    );
  }
}


  Widget _sectionTitle(String title, IconData icon) {
    return Row(
      children: [
        Icon(icon, color: navy, size: 23),
        const SizedBox(width: 9),
        Text(
          title,
          style: const TextStyle(
            fontSize: 19,
            fontWeight: FontWeight.w700,
            color: navy,
          ),
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFFF6F9FE),
      appBar: AppBar(
        backgroundColor: const Color(0xFFF6F9FE),
        foregroundColor: navy,
        elevation: 0,
        title: const Text(
          'Edit Setup',
          style: TextStyle(
            color: navy,
            fontWeight: FontWeight.w700,
          ),
        ),
      ),
      body: Stack(
        children: [
          Positioned.fill(
            child: CustomPaint(
              painter: _EditBackgroundPainter(),
            ),
          ),
          SafeArea(
            top: false,
            child: SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 30),
              child: Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 440),
                  child: Form(
                    key: _formKey,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Container(
                          padding: const EdgeInsets.all(20),
                          decoration: BoxDecoration(
                            color: Colors.white.withValues(alpha: 0.96),
                            borderRadius: BorderRadius.circular(24),
                            boxShadow: [
                              BoxShadow(
                                color: const Color(0xFF1A3B6E)
                                    .withValues(alpha: 0.06),
                                blurRadius: 18,
                                offset: const Offset(0, 6),
                              ),
                            ],
                          ),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              _sectionTitle(
                                'Ventilation Settings',
                                Icons.tune,
                              ),
                              const SizedBox(height: 20),

                              TextFormField(
                                controller: _temperatureController,
                                keyboardType:
                                    const TextInputType.numberWithOptions(
                                  decimal: true,
                                ),
                                decoration: _inputDecoration(
                                  label: 'Temperature Change',
                                  suffix: '°C',
                                  icon: Icons.thermostat,
                                ),
                                validator: (value) {
                                  final number =
                                      double.tryParse(value?.trim() ?? '');

                                  if (number == null) {
                                    return 'Enter a valid temperature.';
                                  }

                                  return null;
                                },
                              ),
                              const SizedBox(height: 16),

                              TextFormField(
                                controller: _humidityController,
                                keyboardType:
                                    const TextInputType.numberWithOptions(
                                  decimal: true,
                                ),
                                decoration: _inputDecoration(
                                  label: 'Humidity Change',
                                  suffix: '%',
                                  icon: Icons.water_drop_outlined,
                                ),
                                validator: (value) {
                                  final number =
                                      double.tryParse(value?.trim() ?? '');

                                  if (number == null) {
                                    return 'Enter a valid humidity value.';
                                  }

                                  if (number < 0 || number > 100) {
                                    return 'Humidity must be between 0 and 100.';
                                  }

                                  return null;
                                },
                              ),
                              const SizedBox(height: 16),

                              TextFormField(
                                controller: _timerController,
                                keyboardType: TextInputType.number,
                                decoration: _inputDecoration(
                                  label: 'Fan Timer Set',
                                  suffix: 'minutes',
                                  icon: Icons.timer_outlined,
                                ),
                                validator: (value) {
                                  final number =
                                      int.tryParse(value?.trim() ?? '');

                                  if (number == null || number < 0) {
                                    return 'Enter a valid timer in minutes.';
                                  }

                                  return null;
                                },
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(height: 16),

                        Container(
                          padding: const EdgeInsets.all(20),
                          decoration: BoxDecoration(
                            color: Colors.white.withValues(alpha: 0.96),
                            borderRadius: BorderRadius.circular(24),
                            boxShadow: [
                              BoxShadow(
                                color: const Color(0xFF1A3B6E)
                                    .withValues(alpha: 0.06),
                                blurRadius: 18,
                                offset: const Offset(0, 6),
                              ),
                            ],
                          ),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              _sectionTitle(
                                'Room Management',
                                Icons.meeting_room_outlined,
                              ),
                              const SizedBox(height: 16),

                              Text(
                                'Total Rooms: $_totalRooms',
                                style: const TextStyle(
                                  color: navy,
                                  fontSize: 17,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                              const SizedBox(height: 12),

                              if (_roomNames.isNotEmpty)
                                ..._roomNames.asMap().entries.map(
                                  (entry) => Padding(
                                    padding: const EdgeInsets.only(bottom: 9),
                                    child: Container(
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 13,
                                        vertical: 12,
                                      ),
                                      decoration: BoxDecoration(
                                        color: const Color(0xFFF0F5FD),
                                        borderRadius:
                                            BorderRadius.circular(12),
                                      ),
                                      child: Row(
                                        children: [
                                          const Icon(
                                            Icons.meeting_room,
                                            color: blue,
                                          ),
                                          const SizedBox(width: 10),
                                          Expanded(
                                            child: Text(
                                              entry.value,
                                              style: const TextStyle(
                                                color: navy,
                                                fontSize: 15,
                                                fontWeight: FontWeight.w500,
                                              ),
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                  ),
                                )
                              else
                                const Text(
                                  'No room names have been added yet.',
                                  style: TextStyle(
                                    color: muted,
                                    fontSize: 14,
                                  ),
                                ),

                              const SizedBox(height: 12),

                              SizedBox(
                                width: double.infinity,
                                height: 48,
                                child: OutlinedButton.icon(
                                  onPressed: _addRoom,
                                  icon: const Icon(Icons.add),
                                  label: const Text(
                                    'Add a Room',
                                    style: TextStyle(
                                      fontSize: 16,
                                      fontWeight: FontWeight.w600,
                                    ),
                                  ),
                                  style: OutlinedButton.styleFrom(
                                    foregroundColor: blue,
                                    side: const BorderSide(
                                      color: Color(0xFFB9CBEA),
                                    ),
                                    shape: RoundedRectangleBorder(
                                      borderRadius: BorderRadius.circular(14),
                                    ),
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(height: 22),

                        SizedBox(
                          height: 54,
                          child: DecoratedBox(
                            decoration: BoxDecoration(
                              borderRadius: BorderRadius.circular(16),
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
                                      .withValues(alpha: 0.25),
                                  blurRadius: 12,
                                  offset: const Offset(0, 5),
                                ),
                              ],
                            ),
                            child: ElevatedButton(
                              onPressed: _isSaving ? null : _saveChanges,
                              style: ElevatedButton.styleFrom(
                                backgroundColor: Colors.transparent,
                                shadowColor: Colors.transparent,
                                foregroundColor: Colors.white,
                                disabledBackgroundColor: Colors.transparent,
                                shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(16),
                                ),
                              ),
                              child: _isSaving
                                  ? const SizedBox(
                                      width: 23,
                                      height: 23,
                                      child: CircularProgressIndicator(
                                        color: Colors.white,
                                        strokeWidth: 2,
                                      ),
                                    )
                                  : const Row(
                                      mainAxisAlignment:
                                          MainAxisAlignment.center,
                                      children: [
                                        Icon(Icons.save_outlined, size: 22),
                                        SizedBox(width: 9),
                                        Text(
                                          'Save Changes',
                                          style: TextStyle(
                                            fontSize: 18,
                                            fontWeight: FontWeight.w600,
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
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _EditBackgroundPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;

    final topArc = Path()
      ..moveTo(0, 0)
      ..lineTo(w * 0.52, 0)
      ..cubicTo(w * 0.42, h * 0.12, w * 0.16, h * 0.14, 0, h * 0.24)
      ..close();

    canvas.drawPath(
      topArc,
      Paint()..color = const Color(0xFFE7EFFC),
    );

    final bottomWave = Path()
      ..moveTo(0, h * 0.86)
      ..cubicTo(
        w * 0.34,
        h * 0.83,
        w * 0.68,
        h * 0.89,
        w,
        h * 0.85,
      )
      ..lineTo(w, h)
      ..lineTo(0, h)
      ..close();

    canvas.drawPath(
      bottomWave,
      Paint()..color = const Color(0xFFDCEAFB),
    );
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}



class _AddRoomDialog extends StatefulWidget {
  const _AddRoomDialog({super.key});

  @override
  State<_AddRoomDialog> createState() => _AddRoomDialogState();
}

class _AddRoomDialogState extends State<_AddRoomDialog> {
  final TextEditingController _controller = TextEditingController();

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text(
        'Add a Room',
        style: TextStyle(
          color: Color(0xFF0E3460),
          fontWeight: FontWeight.w700,
        ),
      ),
      content: TextField(
        controller: _controller,
        autofocus: true,
        textCapitalization: TextCapitalization.words,
        decoration: InputDecoration(
          labelText: 'Room Name',
          hintText: 'e.g. Bedroom',
          border: OutlineInputBorder(
            borderRadius: BorderRadius.circular(12),
          ),
        ),
        onSubmitted: (value) {
          final name = value.trim();
          if (name.isNotEmpty) {
            Navigator.pop(context, name);
          }
        },
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Cancel'),
        ),
        FilledButton(
          onPressed: () {
            final name = _controller.text.trim();

            if (name.isNotEmpty) {
              Navigator.pop(context, name);
            }
          },
          child: const Text('Add'),
        ),
      ],
    );
  }
}
