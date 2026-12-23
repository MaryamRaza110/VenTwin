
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
  final Set<String> _deletingRooms = {};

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
      text: widget.fanTimer.toString(),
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

  // --------------------------------------------------
  // MESSAGE
  // --------------------------------------------------

  void _showMessage(String message) {
    if (!mounted) return;

    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(message),
        duration: const Duration(seconds: 4),
        behavior: SnackBarBehavior.floating,
      ),
    );
  }

  // --------------------------------------------------
  // ROOM NAME PARSER
  // --------------------------------------------------

  List<String> _parseRoomNames(dynamic value) {
    if (value == null) return [];

    if (value is List) {
      return value
          .map((item) => item.toString().trim())
          .where((item) => item.isNotEmpty)
          .toList();
    }

    return [];
  }

  // --------------------------------------------------
  // INPUT DECORATION
  // --------------------------------------------------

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
        borderSide: const BorderSide(
          color: Color(0xFFD6DCE6),
        ),
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(14),
        borderSide: const BorderSide(
          color: Color(0xFFD6DCE6),
        ),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(14),
        borderSide: const BorderSide(
          color: blue,
          width: 1.5,
        ),
      ),
    );
  }

  // --------------------------------------------------
  // ADD ROOM
  // --------------------------------------------------

  Future<void> _addRoom() async {
    final roomName = await showDialog<String>(
      context: context,
      builder: (dialogContext) => const _AddRoomDialog(),
    );

    if (!mounted || roomName == null || roomName.trim().isEmpty) {
      return;
    }

    final cleanName = roomName.trim();

    if (_roomNames.any(
      (name) => name.toLowerCase() == cleanName.toLowerCase(),
    )) {
      _showMessage('A room with this name already exists.');
      return;
    }

    setState(() {
      _roomNames.add(cleanName);
      _totalRooms = _roomNames.length;
    });
  }

  // --------------------------------------------------
  // DELETE ROOM
  // --------------------------------------------------

  Future<void> _deleteRoom(String roomName) async {
    final user = Supabase.instance.client.auth.currentUser;

    if (user == null) {
      _showMessage('Please sign in again.');
      return;
    }

    if (_deletingRooms.contains(roomName) || _isSaving) {
      return;
    }

    setState(() {
      _deletingRooms.add(roomName);
    });

    try {
      final supabase = Supabase.instance.client;

      final setupRecord = await supabase
          .from('Edit Setup')
          .select('id, room_names, number_of_rooms')
          .eq('user_id', user.id)
          .order('created_at', ascending: false)
          .limit(1)
          .maybeSingle();

      if (setupRecord == null) {
        throw Exception('No Edit Setup record was found.');
      }

      final recordId = setupRecord['id'];

      final savedNames = _parseRoomNames(
        setupRecord['room_names'],
      );

      savedNames.removeWhere(
        (name) => name.toLowerCase() == roomName.toLowerCase(),
      );

      final updatedRecord = await supabase
          .from('Edit Setup')
          .update({
            'room_names': savedNames,
            'number_of_rooms': savedNames.length,
          })
          .eq('id', recordId)
          .eq('user_id', user.id)
          .select('id')
          .maybeSingle();

      if (updatedRecord == null) {
        throw Exception(
          'Supabase did not update the room list. Check your permissions.',
        );
      }

      await supabase
          .from('ventwin_room_settings')
          .delete()
          .eq('user_id', user.id)
          .eq('original_room_name', roomName);

      await supabase
          .from('ventwin_rooms')
          .delete()
          .eq('user_id', user.id)
          .eq('room_name', roomName);

      if (!mounted) return;

      setState(() {
        _roomNames.removeWhere(
          (name) => name.toLowerCase() == roomName.toLowerCase(),
        );

        _totalRooms = _roomNames.length;
      });

      _showMessage('$roomName deleted successfully.');
    } catch (e) {
      debugPrint('DELETE ROOM ERROR: $e');

      if (mounted) {
        _showMessage('Unable to delete room: $e');
      }
    } finally {
      if (mounted) {
        setState(() {
          _deletingRooms.remove(roomName);
        });
      }
    }
  }

  // --------------------------------------------------
  // SAVE CHANGES
  // --------------------------------------------------

  Future<void> _saveChanges() async {
    if (_isSaving || _deletingRooms.isNotEmpty) return;

    if (!_formKey.currentState!.validate()) return;

    // Temperature is DOUBLE.
    final double? temperature = double.tryParse(
      _temperatureController.text.trim(),
    );

    // Humidity is INTEGER.
    final int? humidity = int.tryParse(
      _humidityController.text.trim(),
    );

    final int? timer = int.tryParse(
      _timerController.text.trim(),
    );

    if (temperature == null ||
        !temperature.isFinite ||
        humidity == null ||
        timer == null) {
      _showMessage('Please enter valid values.');
      return;
    }

    if (humidity < 0 || humidity > 100) {
      _showMessage('Humidity must be between 0 and 100.');
      return;
    }

    if (timer < 0) {
      _showMessage('Fan timer cannot be negative.');
      return;
    }

    final currentUser =
        Supabase.instance.client.auth.currentUser;

    if (currentUser == null) {
      _showMessage('Please sign in again.');
      return;
    }

    setState(() {
      _isSaving = true;
    });

    try {
      final supabase = Supabase.instance.client;

      // Find the latest Edit Setup record for this user.
      final latestRecord = await supabase
          .from('Edit Setup')
          .select('id')
          .eq('user_id', currentUser.id)
          .order('created_at', ascending: false)
          .limit(1)
          .maybeSingle();

      if (latestRecord == null) {
        throw Exception(
          'No Edit Setup record was found for your account.',
        );
      }

      final latestRecordId = latestRecord['id'];

      debugPrint('Updating record: $latestRecordId');
      debugPrint('Temperature: $temperature');
      debugPrint('Humidity: $humidity');
      debugPrint('Fan timer: $timer');

      // Save changes in Supabase.
      final updatedRecord = await supabase
          .from('Edit Setup')
          .update({
            'user_email': currentUser.email,
            'set_temperature': temperature,
            'set_humidity': humidity,
            'fan_timer': timer,
            'number_of_rooms': _roomNames.length,
            'room_names': _roomNames,
          })
          .eq('id', latestRecordId)
          .eq('user_id', currentUser.id)
          .select(
            'id, set_temperature, set_humidity, fan_timer, '
            'number_of_rooms, room_names',
          )
          .maybeSingle();

      if (updatedRecord == null) {
        throw Exception(
          'Supabase did not update your record. '
          'Check your RLS permissions.',
        );
      }

      debugPrint('SUPABASE UPDATE SUCCESS: $updatedRecord');

      // Publish the new thresholds through MQTT.
      final bool mqttSent =
          await MqttService.publishSettingsOnce(
        temperature: temperature,
        humidity: humidity,
      );

      if (!mounted) return;

      if (mqttSent) {
        _showMessage('Setup changes saved successfully.');
      } else {
        _showMessage(
          'Supabase saved successfully, but MQTT publishing failed.',
        );
      }

      Navigator.of(context).pop(true);
    } catch (e) {
      debugPrint('EDIT SETUP SAVE ERROR: $e');

      if (!mounted) return;

      setState(() {
        _isSaving = false;
      });

      _showMessage('Unable to save changes: $e');
    }
  }

  // --------------------------------------------------
  // SECTION TITLE
  // --------------------------------------------------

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

  // --------------------------------------------------
  // ROOM LIST ITEM
  // --------------------------------------------------

  Widget _buildRoomItem(String roomName) {
    final isDeleting = _deletingRooms.contains(roomName);

    return Padding(
      padding: const EdgeInsets.only(bottom: 9),
      child: Container(
        padding: const EdgeInsets.symmetric(
          horizontal: 13,
          vertical: 7,
        ),
        decoration: BoxDecoration(
          color: const Color(0xFFF0F5FD),
          borderRadius: BorderRadius.circular(12),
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
                roomName,
                style: const TextStyle(
                  color: navy,
                  fontSize: 15,
                  fontWeight: FontWeight.w500,
                ),
              ),
            ),
            IconButton(
              tooltip: 'Remove $roomName',
              visualDensity: VisualDensity.compact,
              onPressed: isDeleting || _isSaving
                  ? null
                  : () => _deleteRoom(roomName),
              icon: isDeleting
                  ? const SizedBox(
                      width: 19,
                      height: 19,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        color: Colors.red,
                      ),
                    )
                  : const Icon(
                      Icons.delete_outline_rounded,
                      color: Colors.red,
                      size: 23,
                    ),
            ),
          ],
        ),
      ),
    );
  }

  // --------------------------------------------------
  // BUILD
  // --------------------------------------------------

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
                                  final number = double.tryParse(
                                    value?.trim() ?? '',
                                  );

                                  if (number == null ||
                                      !number.isFinite) {
                                    return 'Enter a valid temperature.';
                                  }

                                  return null;
                                },
                              ),
                              const SizedBox(height: 16),

                              TextFormField(
                                controller: _humidityController,
                                keyboardType: TextInputType.number,
                                decoration: _inputDecoration(
                                  label: 'Humidity Change',
                                  suffix: '%',
                                  icon: Icons.water_drop_outlined,
                                ),
                                validator: (value) {
                                  final number = int.tryParse(
                                    value?.trim() ?? '',
                                  );

                                  if (number == null) {
                                    return 'Enter a whole humidity value.';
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
                                  final number = int.tryParse(
                                    value?.trim() ?? '',
                                  );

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
                                ..._roomNames.map(_buildRoomItem)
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
                                  onPressed: _isSaving ? null : _addRoom,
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
                              onPressed: _isSaving ||
                                      _deletingRooms.isNotEmpty
                                  ? null
                                  : _saveChanges,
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
                                        Icon(
                                          Icons.save_outlined,
                                          size: 22,
                                        ),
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

// ------------------------------------------------------
// BACKGROUND
// ------------------------------------------------------

class _EditBackgroundPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;

    final topArc = Path()
      ..moveTo(0, 0)
      ..lineTo(w * 0.52, 0)
      ..cubicTo(
        w * 0.42,
        h * 0.12,
        w * 0.16,
        h * 0.14,
        0,
        h * 0.24,
      )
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

// ------------------------------------------------------
// ADD ROOM DIALOG
// ------------------------------------------------------

class _AddRoomDialog extends StatefulWidget {
  const _AddRoomDialog({super.key});

  @override
  State<_AddRoomDialog> createState() => _AddRoomDialogState();
}

class _AddRoomDialogState extends State<_AddRoomDialog> {
  final TextEditingController _controller =
      TextEditingController();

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
