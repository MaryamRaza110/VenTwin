import 'dart:math' as math;
import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'dashboard_shell.dart';
import 'package:sqflite/sqflite.dart';
import 'package:path/path.dart' as path;
import 'package:wifi_iot/wifi_iot.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  await Supabase.initialize(
  url: 'https://rlpqqaknuvpwadhtjmvs.supabase.co',
  publishableKey: 'sb_publishable_2mslXS1RHJSuk0kf_TEe9A_MIMecI0C',
);

  // await BackendService.startBackend();
  runApp(const VenTwinApp());
}

class VenTwinApp extends StatelessWidget {
  const VenTwinApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'VenTwin',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        useMaterial3: true,
        colorSchemeSeed: const Color(0xFF1A4B84),
        fontFamily: 'Roboto',
      ),
      home: const SetupAccountScreen(),
    );
  }
}

class SetupAccountScreen extends StatefulWidget {
  const SetupAccountScreen({super.key});

  @override
  State<SetupAccountScreen> createState() => _SetupAccountScreenState();
}

class _SetupAccountScreenState extends State<SetupAccountScreen> {
  final _formKey = GlobalKey<FormState>();
  final _userNameController = TextEditingController();
  final _emailController = TextEditingController();
  final _roomNoController = TextEditingController();
  final _ssidController = TextEditingController();
  final _passwordController = TextEditingController();

  bool _obscurePassword = true;
  bool _isSaving = false;

  @override
  void dispose() {
    _userNameController.dispose();
    _emailController.dispose();
    _roomNoController.dispose();
    _ssidController.dispose();
    _passwordController.dispose();
    super.dispose();
  }

  Future<void> _registerUserWithSupabase() async {
  final supabase = Supabase.instance.client;

  final username = _userNameController.text.trim();
  final email = _emailController.text.trim();

  try {
    await supabase.auth.signInWithOtp(
      email: email,
      shouldCreateUser: true,
      data: {
        'username': username,
      },
    );

    debugPrint('Supabase: OTP email sent to $email');
    debugPrint('Supabase: Username saved in user metadata.');
  } catch (e) {
    debugPrint('Supabase authentication error: $e');
    rethrow;
  }
}

  

Future<void> _onNextPressed() async {
  if (!(_formKey.currentState?.validate() ?? false)) {
    return;
  }

  setState(() {
    _isSaving = true;
  });

  try {
    // STEP 1: Register user with Supabase Authentication.
    await _registerUserWithSupabase();

    if (!mounted) return;

    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        content: Text(
          'Authentication email sent. Please check your inbox.',
        ),
        backgroundColor: Colors.green,
      ),
    );

    // STEP 2: Send Wi-Fi credentials to ESP32.
    const String esp32Url = 'http://192.168.4.1/configure';

    final response = await http
        .post(
          Uri.parse(esp32Url),
          headers: {
            'Content-Type': 'application/x-www-form-urlencoded',
          },
          body: {
            'ssid': _ssidController.text.trim(),
            'password': _passwordController.text,
          },
        )
        .timeout(const Duration(seconds: 25));

    bool esp32Connected = false;

    if (response.statusCode == 200) {
      final result = jsonDecode(response.body);

      esp32Connected =
          result is Map && result['success'] == true;
    }

    if (!esp32Connected) {
      throw Exception(
        'ESP32 could not accept the Wi-Fi credentials. '
        'Check the SSID, password, and ESP32 connection.',
      );
    }

    // STEP 3: Connect the phone to the router Wi-Fi.
    bool phoneWifiConnected = false;

    try {
      debugPrint(
        'Switching phone to: ${_ssidController.text.trim()}',
      );

      phoneWifiConnected = await WiFiForIoTPlugin.connect(
        _ssidController.text.trim(),
        password: _passwordController.text,
        security: NetworkSecurity.WPA,
        joinOnce: true,
        withInternet: true,
        timeoutInSeconds: 30,
      );

      debugPrint(
        'Phone Wi-Fi connection result: $phoneWifiConnected',
      );
    } catch (e) {
      debugPrint('Phone Wi-Fi switching error: $e');
    }

    if (!phoneWifiConnected) {
      throw Exception(
        'ESP32 was configured, but the phone could not switch '
        'to your router Wi-Fi. Connect your phone to your normal '
        'Wi-Fi and try again.',
      );
    }

    // STEP 4: Save setup details in SQLite.
    await VenTwinDatabase.instance.saveSetupDetails(
      userName: _userNameController.text.trim(),
      email: _emailController.text.trim(),
      roomNumber: _roomNoController.text.trim(),
      wifiSSID: _ssidController.text.trim(),
      wifiPassword: _passwordController.text,
    );

    if (!mounted) return;

    // STEP 5: Show success message.
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        content: Text(
          'Setup details saved successfully!',
        ),
        backgroundColor: Colors.green,
      ),
    );

    // STEP 6: Open dashboard.
    Navigator.pushReplacement(
      context,
      MaterialPageRoute(
        builder: (context) => const DashboardShell(),
      ),
    );
  } on http.ClientException catch (e) {
    if (!mounted) return;

    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text('Cannot communicate with ESP32: $e'),
        backgroundColor: Colors.red,
      ),
    );
  } catch (e) {
    if (!mounted) return;

    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text('Setup failed: $e'),
        backgroundColor: Colors.red,
        duration: const Duration(seconds: 6),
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


  @override
  Widget build(BuildContext context) {
    const navyColor = Color(0xFF0E3460);
    const mutedText = Color(0xFF64748B);
    const hintText = Color(0xFF8C96A4);
    const borderColor = Color(0xFFE6E9EF);

    return Scaffold(
      backgroundColor: const Color(0xFFF6F9FE),
      body: Stack(
        children: [
          // Soft curved background shapes
          Positioned.fill(
            child: CustomPaint(
              painter: _BackgroundWavesPainter(),
            ),
          ),

          // Main scrollable content
          SafeArea(
            child: Center(
              child: SingleChildScrollView(
                padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 16),
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 440),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const SizedBox(height: 8),
                      const VenTwinLogo(),
                      const SizedBox(height: 10),
                      const Text(
                        'VenTwin',
                        style: TextStyle(
                          fontSize: 44,
                          fontWeight: FontWeight.w700,
                          color: navyColor,
                          letterSpacing: -0.5,
                          height: 1.1,
                        ),
                      ),
                      const SizedBox(height: 6),
                      const Text(
                        'Smart Ventilation System',
                        style: TextStyle(
                          fontSize: 18,
                          fontWeight: FontWeight.w400,
                          color: mutedText,
                        ),
                      ),
                      const SizedBox(height: 26),

                      // White setup card
                      Container(
                        width: double.infinity,
                        padding: const EdgeInsets.fromLTRB(20, 24, 20, 24),
                        decoration: BoxDecoration(
                          color: Colors.white.withOpacity(0.96),
                          borderRadius: BorderRadius.circular(28),
                          boxShadow: [
                            BoxShadow(
                              color: const Color(0xFF1A3B6E).withOpacity(0.07),
                              blurRadius: 24,
                              offset: const Offset(0, 10),
                            ),
                          ],
                        ),
                        child: Form(
                          key: _formKey,
                          child: Column(
                            children: [
                              Row(
                                mainAxisAlignment: MainAxisAlignment.center,
                                children: const [
                                  Icon(
                                    Icons.settings,
                                    color: navyColor,
                                    size: 30,
                                  ),
                                  SizedBox(width: 10),
                                  Flexible(
                                    child: Text(
                                      'Setup Your Account',
                                      style: TextStyle(
                                        fontSize: 25,
                                        fontWeight: FontWeight.w700,
                                        color: navyColor,
                                        letterSpacing: -0.3,
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                              const SizedBox(height: 8),
                              const Text(
                                'Please fill in the details to continue',
                                textAlign: TextAlign.center,
                                style: TextStyle(
                                  fontSize: 15,
                                  color: mutedText,
                                ),
                              ),
                              const SizedBox(height: 22),

                              _SetupTextField(
                                controller: _userNameController,
                                hintText: 'User Name',
                                prefixIcon: Icons.person,
                                iconColor: navyColor,
                                hintColor: hintText,
                                borderColor: borderColor,
                                textInputAction: TextInputAction.next,
                                validator: (value) =>
                                    (value == null || value.trim().isEmpty)
                                        ? 'Please enter a user name'
                                        : null,
                              ),
                              const SizedBox(height: 14),

                              _SetupTextField(
                                controller: _emailController,
                                hintText: 'User Email',
                                prefixIcon: Icons.email,
                                iconColor: navyColor,
                                hintColor: hintText,
                                borderColor: borderColor,
                                keyboardType: TextInputType.emailAddress,
                                textInputAction: TextInputAction.next,
                                validator: (value) {
                                  final v = value?.trim() ?? '';
                                  if (v.isEmpty) return 'Please enter an email';
                                  if (!v.contains('@') || !v.contains('.')) {
                                    return 'Please enter a valid email';
                                  }
                                  return null;
                                },
                              ),
                              const SizedBox(height: 14),

                              _SetupTextField(
                                controller: _roomNoController,
                                hintText: 'Room No.',
                                prefixIcon: Icons.home,
                                iconColor: navyColor,
                                hintColor: hintText,
                                borderColor: borderColor,
                                textInputAction: TextInputAction.next,
                                validator: (value) =>
                                    (value == null || value.trim().isEmpty)
                                        ? 'Please enter a room number'
                                        : null,
                              ),
                              const SizedBox(height: 14),

                              _SetupTextField(
                                controller: _ssidController,
                                hintText: 'WiFi SSID',
                                prefixIcon: Icons.wifi,
                                iconColor: navyColor,
                                hintColor: hintText,
                                borderColor: borderColor,
                                textInputAction: TextInputAction.next,
                                validator: (value) =>
                                    (value == null || value.trim().isEmpty)
                                        ? 'Please enter a WiFi SSID'
                                        : null,
                              ),
                              const SizedBox(height: 14),

                              _SetupTextField(
                                controller: _passwordController,
                                hintText: 'WiFi Password',
                                prefixIcon: Icons.lock,
                                iconColor: navyColor,
                                hintColor: hintText,
                                borderColor: borderColor,
                                obscureText: _obscurePassword,
                                textInputAction: TextInputAction.done,
                                onFieldSubmitted: (_) => _onNextPressed(),
                                suffixIcon: IconButton(
                                  icon: Icon(
                                    _obscurePassword
                                        ? Icons.visibility_off_outlined
                                        : Icons.visibility_outlined,
                                    color: hintText,
                                    size: 20,
                                  ),
                                  onPressed: () {
                                    setState(() {
                                      _obscurePassword = !_obscurePassword;
                                    });
                                  },
                                ),
                                validator: (value) =>
                                    (value == null || value.isEmpty)
                                        ? 'Please enter a WiFi password'
                                        : null,
                              ),
                              const SizedBox(height: 22),

                              // Gradient "Next ->" button
                              SizedBox(
                                width: double.infinity,
                                height: 56,
                                child: DecoratedBox(
                                  decoration: BoxDecoration(
                                    borderRadius: BorderRadius.circular(18),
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
                                            .withOpacity(0.28),
                                        blurRadius: 14,
                                        offset: const Offset(0, 6),
                                      ),
                                    ],
                                  ),
                                  child: ElevatedButton(
                                    onPressed: _isSaving ? null : _onNextPressed,
                                    style: ElevatedButton.styleFrom(
                                      backgroundColor: Colors.transparent,
                                      shadowColor: Colors.transparent,
                                      foregroundColor: Colors.white,
                                      shape: RoundedRectangleBorder(
                                        borderRadius: BorderRadius.circular(18),
                                      ),
                                    ),
                                    child: _isSaving
    ? const SizedBox(
        height: 24,
        width: 24,
        child: CircularProgressIndicator(
          color: Colors.white,
          strokeWidth: 2,
        ),
      )
    : const Row(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Text(
            'Next',
            style: TextStyle(
              fontSize: 20,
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
                            ],
                          ),
                        ),
                      ),
                      const SizedBox(height: 24),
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

class _SetupTextField extends StatelessWidget {
  const _SetupTextField({
    required this.controller,
    required this.hintText,
    required this.prefixIcon,
    required this.iconColor,
    required this.hintColor,
    required this.borderColor,
    this.keyboardType,
    this.textInputAction,
    this.obscureText = false,
    this.suffixIcon,
    this.validator,
    this.onFieldSubmitted,
  });

  final TextEditingController controller;
  final String hintText;
  final IconData prefixIcon;
  final Color iconColor;
  final Color hintColor;
  final Color borderColor;
  final TextInputType? keyboardType;
  final TextInputAction? textInputAction;
  final bool obscureText;
  final Widget? suffixIcon;
  final String? Function(String?)? validator;
  final void Function(String)? onFieldSubmitted;

  @override
  Widget build(BuildContext context) {
    return TextFormField(
      controller: controller,
      keyboardType: keyboardType,
      textInputAction: textInputAction,
      obscureText: obscureText,
      validator: validator,
      onFieldSubmitted: onFieldSubmitted,
      style: const TextStyle(
        fontSize: 17,
        color: Color(0xFF0E3460),
        fontWeight: FontWeight.w500,
      ),
      decoration: InputDecoration(
        hintText: hintText,
        hintStyle: TextStyle(
          fontSize: 17,
          color: hintColor,
          fontWeight: FontWeight.w400,
        ),
        filled: true,
        fillColor: const Color(0xFFFCFDFF),
        contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 16),
        prefixIcon: Padding(
          padding: const EdgeInsets.only(left: 14, right: 12),
          child: Icon(prefixIcon, color: iconColor, size: 24),
        ),
        prefixIconConstraints: const BoxConstraints(minWidth: 0, minHeight: 0),
        suffixIcon: suffixIcon,
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(16),
          borderSide: BorderSide(color: borderColor, width: 1.3),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(16),
          borderSide: const BorderSide(color: Color(0xFF2B62C9), width: 1.6),
        ),
        errorBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(16),
          borderSide: const BorderSide(color: Colors.redAccent, width: 1.3),
        ),
        focusedErrorBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(16),
          borderSide: const BorderSide(color: Colors.redAccent, width: 1.6),
        ),
      ),
    );
  }
}

/// Custom vector brand mark: house outline, 4-blade fan, Wi-Fi arcs, and leaf.
class VenTwinLogo extends StatelessWidget {
  const VenTwinLogo({super.key, this.size = 132});

  final double size;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: size * 1.15,
      height: size,
      child: CustomPaint(
        painter: _VenTwinLogoPainter(),
      ),
    );
  }
}

class _VenTwinLogoPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    const navy = Color(0xFF0E3460);
    const blue = Color(0xFF2D6CE2);
    const greenDark = Color(0xFF5A9C38);
    const greenLight = Color(0xFF8CC63F);

    final w = size.width;
    final h = size.height;

    // 1. Wi-Fi arcs on upper-right roof
    final wifiCenter = Offset(w * 0.72, h * 0.34);
    final wifiPaint = Paint()
      ..color = blue
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round
      ..strokeWidth = w * 0.042;

    for (int i = 1; i <= 3; i++) {
      final radius = w * 0.065 * i;
      canvas.drawArc(
        Rect.fromCircle(center: wifiCenter, radius: radius),
        -math.pi * 0.42,
        math.pi * 0.48,
        false,
        wifiPaint,
      );
    }

    // 2. House outline (leaving opening on upper-right for Wi-Fi waves)
    final housePaint = Paint()
      ..color = navy
      ..style = PaintingStyle.stroke
      ..strokeWidth = w * 0.052
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;

    final housePath = Path()
      ..moveTo(w * 0.64, h * 0.24)
      ..lineTo(w * 0.47, h * 0.11)
      ..lineTo(w * 0.17, h * 0.34)
      ..lineTo(w * 0.23, h * 0.39)
      ..lineTo(w * 0.23, h * 0.76)
      ..quadraticBezierTo(w * 0.23, h * 0.84, w * 0.31, h * 0.84)
      ..lineTo(w * 0.69, h * 0.84)
      ..quadraticBezierTo(w * 0.77, h * 0.84, w * 0.77, h * 0.76)
      ..lineTo(w * 0.77, h * 0.45);

    canvas.drawPath(housePath, housePaint);

    // 3. 4-blade fan inside the house
    final fanCenter = Offset(w * 0.49, h * 0.54);
    final fanPaint = Paint()
      ..color = navy
      ..style = PaintingStyle.fill;

    for (int i = 0; i < 4; i++) {
      canvas.save();
      canvas.translate(fanCenter.dx, fanCenter.dy);
      canvas.rotate(i * math.pi / 2 + 0.25);

      final blade = Path()
        ..moveTo(0, -w * 0.02)
        ..cubicTo(
          w * 0.03,
          -w * 0.16,
          w * 0.15,
          -w * 0.15,
          w * 0.13,
          -w * 0.03,
        )
        ..cubicTo(
          w * 0.11,
          w * 0.02,
          w * 0.04,
          w * 0.02,
          0,
          0,
        )
        ..close();

      canvas.drawPath(blade, fanPaint);
      canvas.restore();
    }

    // Center hub of fan
    canvas.drawCircle(fanCenter, w * 0.035, fanPaint);
    canvas.drawCircle(
      fanCenter,
      w * 0.014,
      Paint()..color = const Color(0xFFF6F9FE),
    );

    // 4. Green leaf on bottom-right
    final leafRect = Rect.fromLTWH(w * 0.56, h * 0.62, w * 0.31, h * 0.27);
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

    canvas.drawPath(
      leafPath,
      Paint()
        ..shader = const LinearGradient(
          colors: [greenDark, greenLight],
          begin: Alignment.bottomLeft,
          end: Alignment.topRight,
        ).createShader(leafRect),
    );

    // Leaf center vein
    canvas.drawLine(
      Offset(leafRect.left + w * 0.02, leafRect.center.dy),
      Offset(leafRect.right - w * 0.03, leafRect.center.dy),
      Paint()
        ..color = Colors.white.withOpacity(0.75)
        ..strokeWidth = w * 0.014
        ..strokeCap = StrokeCap.round,
    );

    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

/// Soft decorative blue waves in the background.
class _BackgroundWavesPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;

    // Top-left soft blue wave
    final topWave = Path()
      ..moveTo(0, 0)
      ..lineTo(w * 0.48, 0)
      ..cubicTo(
        w * 0.42,
        h * 0.16,
        w * 0.16,
        h * 0.18,
        0,
        h * 0.32,
      )
      ..close();

    canvas.drawPath(
      topWave,
      Paint()..color = const Color(0xFFE5EFFC),
    );

    // Mid-right subtle curve
    final rightWave = Path()
      ..moveTo(w, h * 0.16)
      ..cubicTo(
        w * 0.80,
        h * 0.20,
        w * 0.82,
        h * 0.31,
        w,
        h * 0.34,
      )
      ..close();

    canvas.drawPath(
      rightWave,
      Paint()..color = const Color(0xFFE7F0FC),
    );

    // Bottom layered waves
    final bottomBack = Path()
      ..moveTo(0, h * 0.90)
      ..cubicTo(
        w * 0.28,
        h * 0.87,
        w * 0.65,
        h * 0.95,
        w,
        h * 0.89,
      )
      ..lineTo(w, h)
      ..lineTo(0, h)
      ..close();

    canvas.drawPath(
      bottomBack,
      Paint()..color = const Color(0xFFC7DCFA),
    );

    final bottomFront = Path()
      ..moveTo(0, h * 0.94)
      ..cubicTo(
        w * 0.35,
        h * 0.90,
        w * 0.68,
        h * 0.98,
        w,
        h * 0.93,
      )
      ..lineTo(w, h)
      ..lineTo(0, h)
      ..close();

    canvas.drawPath(
      bottomFront,
      Paint()..color = const Color(0xFF7FAEF4),
    );
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

// ============================================
// VENTWIN SQLITE DATABASE
// ============================================

class VenTwinDatabase {
  static final VenTwinDatabase instance = VenTwinDatabase._init();

  static Database? _database;

  VenTwinDatabase._init();

  Future<Database> get database async {
    if (_database != null) {
      return _database!;
    }

    _database = await _initDatabase();
    return _database!;
  }

  Future<Database> _initDatabase() async {
    final databasePath = await getDatabasesPath();

    final dbPath = path.join(
      databasePath,
      'ventwin.db',
    );

    return await openDatabase(
      dbPath,
      version: 1,
      onCreate: _createDatabase,
    );
  }

  Future<void> _createDatabase(Database db, int version) async {
    await db.execute('''
      CREATE TABLE setup_details (
        id INTEGER PRIMARY KEY,
        user_name TEXT NOT NULL,
        email TEXT NOT NULL,
        room_number TEXT NOT NULL,
        wifi_ssid TEXT NOT NULL,
        wifi_password TEXT NOT NULL,
        created_at TEXT NOT NULL
      )
    ''');
  }

  Future<void> saveSetupDetails({
    required String userName,
    required String email,
    required String roomNumber,
    required String wifiSSID,
    required String wifiPassword,
  }) async {
    final db = await database;

    await db.insert(
      'setup_details',
      {
        'id': 1,
        'user_name': userName,
        'email': email,
        'room_number': roomNumber,
        'wifi_ssid': wifiSSID,
        'wifi_password': wifiPassword,
        'created_at': DateTime.now().toIso8601String(),
      },
      conflictAlgorithm: ConflictAlgorithm.replace,
    );
  }

  Future<Map<String, dynamic>?> getSetupDetails() async {
    final db = await database;

    final result = await db.query(
      'setup_details',
      where: 'id = ?',
      whereArgs: [1],
    );

    if (result.isNotEmpty) {
      return result.first;
    }

    return null;
  }

  Future<void> closeDatabase() async {
    final db = await database;
    await db.close();
    _database = null;
  }
}
