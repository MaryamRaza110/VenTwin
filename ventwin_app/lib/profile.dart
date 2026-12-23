
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:ventwin_app/edit_setup.dart';

import 'account_setup.dart';

class ProfileScreen extends StatefulWidget {
  const ProfileScreen({
    super.key,
    this.userName = 'Maryam Raza',
    this.userEmail = 'maryamraza900@gmail.com',
    this.roomNo = '104',
    this.wifiSsid = 'Vodafone-C04259074',
    this.wifiPassword = '••••••••••••',
    this.mqttIp = 'broker.mqtty.com',
  });

  final String userName;
  final String userEmail;
  final String roomNo;
  final String wifiSsid;
  final String wifiPassword;
  final String mqttIp;

  @override
  State<ProfileScreen> createState() => _ProfileScreenState();
}

class _ProfileScreenState extends State<ProfileScreen> {
  final supabase = Supabase.instance.client;

  bool _isConnected = true;
  bool _isLoading = true;

  String _userName = '';
  String _email = '';
  String _userId = '';
  String _location = 'Not provided';

  int _totalRooms = 0;
  int _fanTimer = 0;

  double _temperature = 0;
  double _humidity = 0;

  dynamic _recordId;
  List<String> _roomNames = [];

  @override
  void initState() {
    super.initState();
    _loadSupabaseData();
  }

  Future<void> _loadSupabaseData() async {
    if (mounted) {
      setState(() => _isLoading = true);
    }

    try {
      final currentUser = supabase.auth.currentUser;

      if (currentUser == null) {
        throw Exception('No logged-in user found. Please sign in again.');
      }

      final email = currentUser.email ?? widget.userEmail;

      final data = await supabase
          .from('VenTwin System Data')
          .select()
          .eq('user_id', currentUser.id)
          .eq('user_email', email)
          .order('id', ascending: false)
          .limit(1)
          .maybeSingle();

      if (data == null) {
        throw Exception(
          'No setup record was found for this account. '
          'Please complete System Setup first.',
        );
      }

      final latestEditSetup = await supabase
          .from('Edit Setup')
          .select()
          .eq('user_id', currentUser.id)
          .order('created_at', ascending: false)
          .order('id', ascending: false)
          .limit(1)
          .maybeSingle();

      final settings = latestEditSetup ?? data;

      final rawRoomNames = settings['room_names'];

      final roomNames = rawRoomNames is List
          ? rawRoomNames.map((e) => e.toString()).toList()
          : <String>[];

      final temperature = double.tryParse(
            (settings['set_temperature'] ?? 0).toString(),
          ) ??
          0;

      final humidity = double.tryParse(
            (settings['set_humidity'] ?? 0).toString(),
          ) ??
          0;

      final fanTimer = int.tryParse(
            (settings['fan_timer'] ?? 0).toString(),
          ) ??
          0;

      final totalRooms = int.tryParse(
            (settings['number_of_rooms'] ?? 0).toString(),
          ) ??
          0;

      if (!mounted) return;

      setState(() {
        _recordId = data['id'];
        _userId = currentUser.id;
        _email = email;
        _userName = (data['user_name'] ?? widget.userName).toString();
        _location = (data['location'] ?? 'Not provided').toString();

        _temperature = temperature;
        _humidity = humidity;
        _fanTimer = fanTimer;
        _totalRooms = totalRooms;
        _roomNames = roomNames;

        _isLoading = false;
      });
    } catch (e) {
      if (!mounted) return;

      setState(() => _isLoading = false);

      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Unable to load profile: $e'),
          duration: const Duration(seconds: 6),
        ),
      );
    }
  }

  // Opens the Account Details popup without leaving the Profile screen.
  void _showAccountDetailsDialog() {
    showGeneralDialog<void>(
      context: context,
      barrierDismissible: true,
      barrierLabel: 'Account Details',
      barrierColor: Colors.black.withValues(alpha: 0.35),
      transitionDuration: const Duration(milliseconds: 300),
      pageBuilder: (dialogContext, animation, secondaryAnimation) {
        return Center(
          child: Material(
            color: Colors.transparent,
            child: Container(
              width: MediaQuery.of(dialogContext).size.width * 0.88,
              constraints: const BoxConstraints(maxWidth: 390),
              padding: const EdgeInsets.fromLTRB(20, 20, 20, 18),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(24),
                boxShadow: [
                  BoxShadow(
                    color: const Color(0xFF0E3460).withValues(alpha: 0.18),
                    blurRadius: 30,
                    offset: const Offset(0, 12),
                  ),
                ],
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Container(
                        width: 43,
                        height: 43,
                        decoration: BoxDecoration(
                          color: const Color(0xFFE5EFFC),
                          borderRadius: BorderRadius.circular(13),
                        ),
                        child: const Icon(
                          Icons.person_outline,
                          color: Color(0xFF0E3460),
                          size: 25,
                        ),
                      ),
                      const SizedBox(width: 12),
                      const Expanded(
                        child: Text(
                          'Account Details',
                          style: TextStyle(
                            fontSize: 20,
                            fontWeight: FontWeight.w700,
                            color: Color(0xFF0E3460),
                          ),
                        ),
                      ),
                      IconButton(
                        onPressed: () => Navigator.pop(dialogContext),
                        icon: const Icon(
                          Icons.close,
                          color: Color(0xFF5D6B7E),
                        ),
                        tooltip: 'Close',
                      ),
                    ],
                  ),
                  const SizedBox(height: 18),
                  _detail(
                    Icons.badge_outlined,
                    'User ID',
                    _userId,
                  ),
                  _detail(
                    Icons.location_on_outlined,
                    'Location',
                    _location,
                  ),
                  _detail(
                    Icons.meeting_room_outlined,
                    'Total Rooms',
                    '$_totalRooms',
                  ),
                  const SizedBox(height: 12),
                  SizedBox(
                    width: double.infinity,
                    height: 45,
                    child: ElevatedButton(
                      onPressed: () => Navigator.pop(dialogContext),
                      style: ElevatedButton.styleFrom(
                        backgroundColor: const Color(0xFF2858B8),
                        foregroundColor: Colors.white,
                        elevation: 0,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(13),
                        ),
                      ),
                      child: const Text(
                        'Close',
                        style: TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        );
      },
      transitionBuilder: (context, animation, secondaryAnimation, child) {
        final curvedAnimation = CurvedAnimation(
          parent: animation,
          curve: Curves.easeOutBack,
          reverseCurve: Curves.easeIn,
        );

        return FadeTransition(
          opacity: animation,
          child: ScaleTransition(
            scale: Tween<double>(
              begin: 0.75,
              end: 1.0,
            ).animate(curvedAnimation),
            child: child,
          ),
        );
      },
    );
  }

  Future<void> _openEditSetup() async {
    if (_recordId == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Your setup record could not be found.'),
        ),
      );
      return;
    }

    final result = await Navigator.of(context).push<bool>(
      MaterialPageRoute<bool>(
        builder: (routeContext) {
          return EditSetupScreen(
            key: UniqueKey(),
            recordId: _recordId,
            temperature: _temperature,
            humidity: _humidity,
            fanTimer: _fanTimer,
            totalRooms: _totalRooms,
            roomNames: List<String>.from(_roomNames),
          );
        },
      ),
    );

    if (result == true && mounted) {
      await _loadSupabaseData();

      if (!mounted) return;

      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Your setup has been updated successfully.'),
          backgroundColor: Color(0xFF158A3E),
        ),
      );
    }
  }

  Future<void> _logout() async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Logout'),
        content: const Text('Are you sure you want to logout?'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Logout'),
          ),
        ],
      ),
    );

    if (confirmed != true) return;

    try {
      await supabase.auth.signOut();

      if (!mounted) return;

      Navigator.pushAndRemoveUntil(
        context,
        MaterialPageRoute(
          builder: (_) => const AccountSetupScreen(),
        ),
        (route) => false,
      );
    } catch (e) {
      if (!mounted) return;

      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Logout failed: $e')),
      );
    }
  }

  Widget _sectionCard({
    required String title,
    required IconData icon,
    required List<Widget> children,
  }) {
    const navyColor = Color(0xFF0E3460);

    return Container(
      padding: const EdgeInsets.fromLTRB(18, 18, 18, 10),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.96),
        borderRadius: BorderRadius.circular(24),
        boxShadow: [
          BoxShadow(
            color: const Color(0xFF1A3B6E).withValues(alpha: 0.06),
            blurRadius: 18,
            offset: const Offset(0, 6),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(icon, color: navyColor, size: 24),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  title,
                  style: const TextStyle(
                    fontSize: 20,
                    fontWeight: FontWeight.w700,
                    color: navyColor,
                    letterSpacing: -0.2,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          ...children,
        ],
      ),
    );
  }

  Widget _detail(IconData icon, String title, String value) {
  return Padding(
    padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 14),
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Icon(icon, size: 25, color: venTwinBlue),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                title,
                style: const TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w600,
                ),
              ),
              const SizedBox(height: 5),
              Text(
                value,
                style: const TextStyle(
                  fontSize: 17,
                  fontWeight: FontWeight.w500,
                ),
                softWrap: true,
              ),
            ],
          ),
        ),
      ],
    ),
  );
}

  @override
  Widget build(BuildContext context) {
    const navyColor = Color(0xFF0E3460);
    const mutedText = Color(0xFF5D6B7E);
    const greenDot = Color(0xFF158A3E);
    const greenBadgeBg = Color(0xFFDFF3E3);
    const blueAccent = Color(0xFF2864CC);

    if (_isLoading) {
      return const Scaffold(
        backgroundColor: Color(0xFFF6F9FE),
        body: Center(
          child: CircularProgressIndicator(
            color: Color(0xFF2858B8),
          ),
        ),
      );
    }

    return Scaffold(
      backgroundColor: const Color(0xFFF6F9FE),
      body: Stack(
        children: [
          Positioned.fill(
            child: CustomPaint(
              painter: _ProfileBackgroundPainter(),
            ),
          ),
          SafeArea(
            bottom: false,
            child: SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(16, 10, 16, 30),
              child: Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 440),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Row(
                        children: [
                          const _MiniBrandMark(size: 62),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: const [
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
                            onTap: () {
                              setState(() {
                                _isConnected = !_isConnected;
                              });
                            },
                            child: Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 14,
                                vertical: 9,
                              ),
                              decoration: BoxDecoration(
                                color: _isConnected
                                    ? greenBadgeBg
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
                                    _isConnected ? 'Connected' : 'Offline',
                                    style: TextStyle(
                                      fontSize: 15,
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
                      const SizedBox(height: 18),

                      // User Summary Card
                      Container(
                        padding: const EdgeInsets.fromLTRB(20, 22, 20, 22),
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
                          children: [
                            Container(
                              width: 72,
                              height: 72,
                              decoration: const BoxDecoration(
                                color: blueAccent,
                                shape: BoxShape.circle,
                              ),
                              child: const Icon(
                                Icons.person,
                                color: Colors.white,
                                size: 42,
                              ),
                            ),
                            const SizedBox(height: 12),
                            Text(
                              _userName,
                              textAlign: TextAlign.center,
                              style: const TextStyle(
                                fontSize: 27,
                                fontWeight: FontWeight.w700,
                                color: navyColor,
                                letterSpacing: -0.3,
                              ),
                            ),
                            const SizedBox(height: 4),
                            Text(
                              _email,
                              textAlign: TextAlign.center,
                              style: const TextStyle(
                                fontSize: 17,
                                color: mutedText,
                              ),
                            ),
                            const SizedBox(height: 12),
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 16,
                                vertical: 6,
                              ),
                              decoration: BoxDecoration(
                                color: const Color(0xFFE5EFFC),
                                borderRadius: BorderRadius.circular(12),
                              ),
                              child: Text(
                                'Total Rooms: $_totalRooms',
                                style: const TextStyle(
                                  fontSize: 16,
                                  fontWeight: FontWeight.w500,
                                  color: Color(0xFF2858B8),
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 16),

                      // Tappable Account Details section
                      GestureDetector(
                        onTap: _showAccountDetailsDialog,
                        child: _sectionCard(
                          title: 'Account Details',
                          icon: Icons.person_outline,
                          children: const [
                            Row(
                              children: [
                                Expanded(
                                  child: Text(
                                    'Tap to view your account information',
                                    style: TextStyle(
                                      fontSize: 14,
                                      color: Color(0xFF5D6B7E),
                                    ),
                                  ),
                                ),
                                Icon(
                                  Icons.open_in_full,
                                  size: 19,
                                  color: Color(0xFF2864CC),
                                ),
                              ],
                            ),
                            SizedBox(height: 5),
                          ],
                        ),
                      ),
                      const SizedBox(height: 16),

                      _sectionCard(
                        title: 'Ventilation Settings',
                        icon: Icons.tune,
                        children: [
                          _detail(
                            Icons.thermostat,
                            'Set Temperature',
                            '${_temperature.toStringAsFixed(1)} °C',
                          ),
                          _detail(
                            Icons.water_drop_outlined,
                            'Set Humidity',
                            '${_humidity.toStringAsFixed(1)} %',
                          ),
                          _detail(
                            Icons.timer_outlined,
                            'Fan Timer',
                            '$_fanTimer minutes',
                          ),
                        ],
                      ),
                      const SizedBox(height: 18),

                      // Edit Setup Button
                      SizedBox(
                        width: double.infinity,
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
                            onPressed: _openEditSetup,
                            style: ElevatedButton.styleFrom(
                              backgroundColor: Colors.transparent,
                              shadowColor: Colors.transparent,
                              foregroundColor: Colors.white,
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(16),
                              ),
                            ),
                            child: Row(
                              mainAxisAlignment: MainAxisAlignment.center,
                              children: const [
                                Text(
                                  'Edit Setup',
                                  style: TextStyle(
                                    fontSize: 19,
                                    fontWeight: FontWeight.w600,
                                    letterSpacing: 0.2,
                                  ),
                                ),
                                SizedBox(width: 10),
                                Icon(Icons.arrow_forward, size: 22),
                              ],
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(height: 12),

                      // Logout Button
                      SizedBox(
                        width: double.infinity,
                        height: 50,
                        child: OutlinedButton(
                          onPressed: _logout,
                          style: OutlinedButton.styleFrom(
                            backgroundColor:
                                Colors.white.withValues(alpha: 0.92),
                            foregroundColor: const Color(0xFFB42318),
                            side: const BorderSide(
                              color: Color(0xFFF2C7C4),
                              width: 1.3,
                            ),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(16),
                            ),
                          ),
                          child: const Row(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              Icon(Icons.logout, size: 21),
                              SizedBox(width: 8),
                              Text(
                                'Logout',
                                style: TextStyle(
                                  fontSize: 18,
                                  fontWeight: FontWeight.w600,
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
}

class _DetailRow extends StatelessWidget {
  const _DetailRow({
    required this.icon,
    required this.label,
    required this.trailing,
    this.onTap,
  });

  final IconData icon;
  final String label;
  final Widget trailing;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    const navyColor = Color(0xFF0E3460);
    const mutedText = Color(0xFF5D6B7E);

    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(10),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 13),
        child: Row(
          children: [
            Icon(icon, size: 22, color: navyColor),
            const SizedBox(width: 12),
            Flexible(
              child: Text(
                label,
                style: const TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.w400,
                  color: mutedText,
                ),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Align(
                alignment: Alignment.centerRight,
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  alignment: Alignment.centerRight,
                  child: trailing,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _MiniBrandMark extends StatelessWidget {
  const _MiniBrandMark({this.size = 62});

  final double size;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: size * 1.12,
      height: size,
      child: CustomPaint(painter: _MiniBrandPainter()),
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
        Rect.fromCircle(center: wifiCenter, radius: w * 0.065 * i),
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
      ..quadraticBezierTo(w * 0.22, h * 0.84, w * 0.30, h * 0.84)
      ..lineTo(w * 0.68, h * 0.84)
      ..quadraticBezierTo(w * 0.76, h * 0.84, w * 0.76, h * 0.76)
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
          w * 0.03,
          -w * 0.15,
          w * 0.14,
          -w * 0.14,
          w * 0.12,
          -w * 0.03,
        )
        ..cubicTo(
          w * 0.10,
          w * 0.02,
          w * 0.03,
          w * 0.02,
          0,
          0,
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

class _ProfileBackgroundPainter extends CustomPainter {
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
