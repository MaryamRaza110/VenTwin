
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

class RoomsScreen extends StatefulWidget {
  const RoomsScreen({super.key});

  @override
  State<RoomsScreen> createState() => _RoomsScreenState();
}

class _RoomsScreenState extends State<RoomsScreen> {
  final SupabaseClient supabase = Supabase.instance.client;

  Timer? _refreshTimer;

  bool _isLoading = true;
  String? _errorMessage;

  List<Map<String, dynamic>> _rooms = [];

  static const Color navy = Color(0xFF0E3460);
  static const Color blue = Color(0xFF2858B8);
  static const Color muted = Color(0xFF5D6B7E);

  @override
  void initState() {
    super.initState();

    _loadRooms();

    _refreshTimer = Timer.periodic(
      const Duration(seconds: 3),
      (_) => _loadRooms(),
    );
  }

  Future<void> _loadRooms() async {
    try {
      final user = supabase.auth.currentUser;

      if (user == null) {
        if (mounted) {
          setState(() {
            _isLoading = false;
            _errorMessage = 'Please log in to view your rooms.';
          });
        }
        return;
      }

      final response = await supabase
          .from('ventwin_telemetry')
          .select()
          .eq('user_email', user.email ?? '')
          .order('recorded_at', ascending: false);

      final Map<String, Map<String, dynamic>> latestRooms = {};

      for (final item in response) {
        final roomName = item['room_name']?.toString() ?? '';

        if (roomName.isEmpty) continue;

        latestRooms.putIfAbsent(roomName, () => item);
      }

      if (!mounted) return;

      setState(() {
        _rooms = latestRooms.values.toList();
        _isLoading = false;
        _errorMessage = null;
      });
    } catch (e) {
      debugPrint('Rooms loading error: $e');

      if (mounted) {
        setState(() {
          _isLoading = false;
          _errorMessage = 'Unable to load room information.';
        });
      }
    }
  }

  double _toDouble(dynamic value) {
    if (value is num) return value.toDouble();
    return double.tryParse(value?.toString() ?? '') ?? 0;
  }

  bool _isFanOn(dynamic value) {
    return value?.toString().trim().toUpperCase() == 'ON';
  }

  @override
  void dispose() {
    _refreshTimer?.cancel();
    super.dispose();
  }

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
                      padding: const EdgeInsets.fromLTRB(20, 20, 20, 12),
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
                              IconButton(
                                onPressed: _loadRooms,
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
        child: Padding(
          padding: EdgeInsets.all(25),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                Icons.meeting_room_outlined,
                size: 55,
                color: Color(0xFF94A3B8),
              ),
              SizedBox(height: 12),
              Text(
                'No room data available yet.',
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.w600,
                  color: navy,
                ),
              ),
              SizedBox(height: 6),
              Text(
                'Room information will appear here after telemetry is saved.',
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: 13,
                  color: muted,
                ),
              ),
            ],
          ),
        ),
      );
    }

    return GridView.builder(
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 25),
      gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
        crossAxisCount: 2,
        crossAxisSpacing: 14,
        mainAxisSpacing: 14,
        childAspectRatio: 1,
      ),
      itemCount: _rooms.length,
      itemBuilder: (context, index) {
        return _buildRoomCard(_rooms[index]);
      },
    );
  }

  Widget _buildRoomCard(Map<String, dynamic> room) {
    final String roomName =
        room['room_name']?.toString() ?? 'Room';

    final double temperature =
        _toDouble(room['temperature']);

    final double humidity =
        _toDouble(room['humidity']);

    final bool fanOn = _isFanOn(room['fan']);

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
            color: const Color(0xFF1A3B6E).withValues(alpha: 0.07),
            blurRadius: 14,
            offset: const Offset(0, 5),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Room name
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
            ],
          ),

          const SizedBox(height: 5),

          // Virtual fan
          Expanded(
            child: Center(
              child: VirtualFan(
                isOn: fanOn,
                size: 58,
              ),
            ),
          ),

          // Fan status
          Center(
            child: Container(
              padding: const EdgeInsets.symmetric(
                horizontal: 12,
                vertical: 4,
              ),
              decoration: BoxDecoration(
                color: fanOn
                    ? const Color(0xFFDFF3E3)
                    : const Color(0xFFE2E8F0),
                borderRadius: BorderRadius.circular(20),
              ),
              child: Text(
                fanOn ? 'FAN ON' : 'FAN OFF',
                style: TextStyle(
                  color: fanOn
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
            thickness: 1,
          ),

          // Temperature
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
                  '${temperature.toStringAsFixed(1)}°C',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    color: navy,
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            ],
          ),

          const SizedBox(height: 3),

          // Humidity
          Row(
            children: [
              const Icon(
                Icons.water_drop_rounded,
                size: 17,
                color: Color(0xFF2D83D5),
              ),
              const SizedBox(width: 4),
              Expanded(
                child: Text(
                  '${humidity.toStringAsFixed(0)}%',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    color: navy,
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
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
    final center = Offset(size.width / 2, size.height / 2);
    final scale = size.width / 70;

    final bladePaint = Paint()
      ..color = color
      ..style = PaintingStyle.fill
      ..isAntiAlias = true;

    // Draw four curved fan blades.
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

    // Center hub
    canvas.drawCircle(
      center,
      7 * scale,
      Paint()
        ..color = const Color(0xFF0E3460)
        ..style = PaintingStyle.fill
        ..isAntiAlias = true,
    );

    canvas.drawCircle(
      center,
      3.5 * scale,
      Paint()
        ..color = Colors.white
        ..style = PaintingStyle.fill
        ..isAntiAlias = true,
    );
  }

  @override
  bool shouldRepaint(covariant _VirtualFanPainter oldDelegate) {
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
