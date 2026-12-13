import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'system_setup.dart';
import 'wifi_credentials.dart';

const Color venTwinNavy = Color(0xFF0E3460);
const Color venTwinBlue = Color(0xFF3477E8);
const Color venTwinMuted = Color(0xFF64748B);

class AccountSetupScreen extends StatefulWidget {
  const AccountSetupScreen({super.key});

  @override
  State<AccountSetupScreen> createState() => _AccountSetupScreenState();
}

class _AccountSetupScreenState extends State<AccountSetupScreen> {
  final _formKey = GlobalKey<FormState>();
  final _usernameController = TextEditingController();
  final _emailController = TextEditingController();

  bool _isBusy = false;

  @override
  void dispose() {
    _usernameController.dispose();
    _emailController.dispose();
    super.dispose();
  }

  // SEND OTP FOR SIGN UP OR SIGN IN
  Future<void> _sendOtp({required bool signUp}) async {
    if (!(_formKey.currentState?.validate() ?? false)) {
      return;
    }

    setState(() => _isBusy = true);

    try {
      final email = _emailController.text.trim();
      final username = _usernameController.text.trim();

     

      if (!mounted) return;

      // SAVE USERNAME IN SUPABASE
      await Supabase.instance.client.auth.updateUser(
        UserAttributes(
          data: {
            'username': username,
          },
        ),
      );

      if (!mounted) return;

      _showMessage(
        signUp
            ? 'Account created successfully!'
            : 'Login successful!',
      );

      // OPEN SYSTEM SETUP SCREEN
      Navigator.pushReplacement(
        context,
        MaterialPageRoute(
          builder: (_) => SystemSetupScreen(
            username: username,
            email: email,
          ),
        ),
      );
    } on AuthException catch (e) {
      if (!mounted) return;

      _showMessage(
        e.message,
        isError: true,
      );
    } catch (e) {
      if (!mounted) return;

      _showMessage(
        'Authentication failed: $e',
        isError: true,
      );
    } finally {
      if (mounted) {
        setState(() => _isBusy = false);
      }
    }
  }

  // FORGOT PASSWORD
  Future<void> _forgotPassword() async {
    final email = _emailController.text.trim();

    if (email.isEmpty || !email.contains('@')) {
      _showMessage(
        'Enter your email address first.',
        isError: true,
      );
      return;
    }

    setState(() => _isBusy = true);

    try {
      await Supabase.instance.client.auth.resetPasswordForEmail(
        email,
      );

      if (!mounted) return;

      _showMessage('Password reset email sent.');
    } on AuthException catch (e) {
      if (!mounted) return;

      _showMessage(e.message, isError: true);
    } catch (e) {
      if (!mounted) return;

      _showMessage(
        'Could not send reset email: $e',
        isError: true,
      );
    } finally {
      if (mounted) {
        setState(() => _isBusy = false);
      }
    }
  }

  void _showMessage(
    String message, {
    bool isError = false,
  }) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(message),
        backgroundColor: isError ? Colors.red : Colors.green,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFFF4F8FF),
      body: Stack(
        children: [
          const Positioned.fill(
            child: _BlueWaves(),
          ),
          SafeArea(
            child: Center(
              child: SingleChildScrollView(
                padding: const EdgeInsets.symmetric(
                  horizontal: 22,
                  vertical: 18,
                ),
                child: ConstrainedBox(
                  constraints: const BoxConstraints(
                    maxWidth: 460,
                  ),
                  child: Column(
                    children: [
                      const VenTwinBrand(),
                      const SizedBox(height: 30),
                      Container(
                        padding: const EdgeInsets.all(24),
                        decoration: BoxDecoration(
                          color: Colors.white.withOpacity(.97),
                          borderRadius: BorderRadius.circular(28),
                          boxShadow: [
                            BoxShadow(
                              color: venTwinNavy.withOpacity(.08),
                              blurRadius: 24,
                              offset: const Offset(0, 10),
                            ),
                          ],
                        ),
                        child: Form(
                          key: _formKey,
                          child: Column(
                            children: [
                              const Row(
                                children: [
                                  Icon(
                                    Icons.person_pin,
                                    color: venTwinNavy,
                                    size: 34,
                                  ),
                                  SizedBox(width: 12),
                                  Expanded(
                                    child: Text(
                                      'Login to Your Account',
                                      style: TextStyle(
                                        fontSize: 24,
                                        fontWeight: FontWeight.w700,
                                        color: venTwinNavy,
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                              const SizedBox(height: 10),
                              const Align(
                                alignment: Alignment.centerLeft,
                                child: Text(
                                  'Please enter your credentials to continue',
                                  style: TextStyle(
                                    color: venTwinMuted,
                                    fontSize: 15,
                                  ),
                                ),
                              ),
                              const SizedBox(height: 24),

                              // USERNAME
                              _AccountField(
                                controller: _usernameController,
                                hint: 'User ID or Username',
                                icon: Icons.person,
                                validator: (value) {
                                  if (value == null ||
                                      value.trim().isEmpty) {
                                    return 'Enter your username';
                                  }
                                  return null;
                                },
                              ),
                              const SizedBox(height: 14),

                              // EMAIL
                              _AccountField(
                                controller: _emailController,
                                hint: 'Email Address',
                                icon: Icons.email,
                                keyboardType:
                                    TextInputType.emailAddress,
                                validator: (value) {
                                  final v = value?.trim() ?? '';

                                  if (v.isEmpty ||
                                      !v.contains('@') ||
                                      !v.contains('.')) {
                                    return 'Enter a valid email address';
                                  }

                                  return null;
                                },
                              ),
                              const SizedBox(height: 22),

                              // SIGN IN
                              SizedBox(
                                width: double.infinity,
                                height: 56,
                                child: FilledButton(
                                  onPressed: _isBusy
                                      ? null
                                      : () => _sendOtp(signUp: false),
                                  style: FilledButton.styleFrom(
                                    backgroundColor: venTwinBlue,
                                    shape: RoundedRectangleBorder(
                                      borderRadius:
                                          BorderRadius.circular(18),
                                    ),
                                  ),
                                  child: _isBusy
                                      ? const SizedBox(
                                          height: 22,
                                          width: 22,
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
                                              'Sign in',
                                              style: TextStyle(
                                                fontSize: 19,
                                              ),
                                            ),
                                            SizedBox(width: 10),
                                            Icon(Icons.arrow_forward),
                                          ],
                                        ),
                                ),
                              ),
                              const SizedBox(height: 22),

                              const Row(
                                children: [
                                  Expanded(child: Divider()),
                                  Padding(
                                    padding: EdgeInsets.symmetric(
                                      horizontal: 14,
                                    ),
                                    child: Text(
                                      'OR',
                                      style: TextStyle(
                                        color: venTwinMuted,
                                      ),
                                    ),
                                  ),
                                  Expanded(child: Divider()),
                                ],
                              ),
                              const SizedBox(height: 18),

                              // GOOGLE SIGN IN
                              OutlinedButton.icon(
                                onPressed: _isBusy
                                    ? null
                                    : () => _showMessage(
                                          'Google sign-in requires Google '
                                          'provider and Android redirect '
                                          'configuration in Supabase.',
                                          isError: true,
                                        ),
                                icon: const Icon(
                                  Icons.g_mobiledata,
                                  size: 30,
                                  color: Colors.red,
                                ),
                                label: const Text(
                                  'Sign in with Google',
                                  style: TextStyle(fontSize: 17),
                                ),
                                style: OutlinedButton.styleFrom(
                                  minimumSize:
                                      const Size.fromHeight(54),
                                  foregroundColor: Colors.black87,
                                  side: const BorderSide(
                                    color: Color(0xFFD6D9E1),
                                  ),
                                  shape: RoundedRectangleBorder(
                                    borderRadius:
                                        BorderRadius.circular(30),
                                  ),
                                ),
                              ),
                              const SizedBox(height: 24),

                              // SIGN UP
                              Wrap(
                                alignment: WrapAlignment.center,
                                crossAxisAlignment:
                                    WrapCrossAlignment.center,
                                children: [
                                  const Text(
                                    "Don't have an account? ",
                                  ),
                                  TextButton(
                                    onPressed: _isBusy
                                        ? null
                                        : () => _sendOtp(signUp: true),
                                    child: const Text('Sign Up'),
                                  ),
                                ],
                              ),

                              // FORGOT PASSWORD
                              TextButton(
                                onPressed:
                                    _isBusy ? null : _forgotPassword,
                                child: const Text('Forgot Password?'),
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

class _AccountField extends StatelessWidget {
  const _AccountField({
    required this.controller,
    required this.hint,
    required this.icon,
    this.keyboardType,
    this.validator,
  });

  final TextEditingController controller;
  final String hint;
  final IconData icon;
  final TextInputType? keyboardType;
  final String? Function(String?)? validator;

  @override
  Widget build(BuildContext context) {
    return TextFormField(
      controller: controller,
      keyboardType: keyboardType,
      validator: validator,
      decoration: InputDecoration(
        hintText: hint,
        prefixIcon: Icon(icon, color: venTwinNavy),
        filled: true,
        fillColor: const Color(0xFFFCFDFF),
        contentPadding: const EdgeInsets.symmetric(
          horizontal: 14,
          vertical: 18,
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
      ),
    );
  }
}

class VenTwinBrand extends StatelessWidget {
  const VenTwinBrand({super.key});

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        const Icon(
          Icons.house_rounded,
          color: venTwinNavy,
          size: 76,
        ),
        const Text(
          'VenTwin',
          style: TextStyle(
            fontSize: 43,
            fontWeight: FontWeight.w800,
            color: venTwinNavy,
            letterSpacing: -1,
          ),
        ),
        const Text(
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

class _BlueWaves extends StatelessWidget {
  const _BlueWaves();

  @override
  Widget build(BuildContext context) {
    return CustomPaint(
      painter: _BlueWavesPainter(),
      child: const SizedBox.expand(),
    );
  }
}

class _BlueWavesPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;

    final top = Path()
      ..moveTo(0, 0)
      ..lineTo(w * .55, 0)
      ..cubicTo(
        w * .42,
        h * .12,
        w * .15,
        h * .14,
        0,
        h * .28,
      )
      ..close();

    canvas.drawPath(
      top,
      Paint()..color = const Color(0xFFE2EEFF),
    );

    final bottom = Path()
      ..moveTo(0, h * .91)
      ..cubicTo(
        w * .3,
        h * .86,
        w * .7,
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
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}