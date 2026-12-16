
import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'dashboard_shell.dart';

const Color venTwinNavy = Color(0xFF0E3460);
const Color venTwinBlue = Color(0xFF3477E8);
const Color venTwinMuted = Color(0xFF64748B);

class AfterLogoutSetupScreen extends StatefulWidget {
  const AfterLogoutSetupScreen({super.key});

  @override
  State<AfterLogoutSetupScreen> createState() =>
      _AfterLogoutSetupScreenState();
}

class _AfterLogoutSetupScreenState
    extends State<AfterLogoutSetupScreen> {
  final _formKey = GlobalKey<FormState>();

  final _emailController = TextEditingController();
  final _passwordController = TextEditingController();

  bool _isBusy = false;
  bool _obscurePassword = true;

  @override
  void dispose() {
    _emailController.dispose();
    _passwordController.dispose();
    super.dispose();
  }

  // SIGN IN
  Future<void> _signIn() async {
    if (!(_formKey.currentState?.validate() ?? false)) {
      return;
    }

    FocusScope.of(context).unfocus();

    setState(() => _isBusy = true);

    final email =
        _emailController.text.trim().toLowerCase();
    final password = _passwordController.text;

    try {
      final supabase = Supabase.instance.client;

      // Authenticate the existing user.
      final response =
          await supabase.auth.signInWithPassword(
        email: email,
        password: password,
      );

      final user =
          response.user ?? supabase.auth.currentUser;

      final session =
          response.session ?? supabase.auth.currentSession;

      if (user == null || session == null) {
        throw Exception(
          'Unable to sign in. Please try again.',
        );
      }

      if (!mounted) return;

      final emailToSave = user.email ?? email;

      // Navigate directly to Dashboard.
      Navigator.of(context, rootNavigator: true)
          .pushAndRemoveUntil(
        MaterialPageRoute(
          builder: (_) => DashboardShell(
            email: emailToSave,
          ),
        ),
        (route) => false,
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
        'Login failed: ${e.toString().replaceFirst('Exception: ', '')}',
        isError: true,
      );
    } finally {
      if (mounted) {
        setState(() => _isBusy = false);
      }
    }
  }

  // SHOW MESSAGE
  void _showMessage(
    String message, {
    bool isError = false,
  }) {
    if (!mounted) return;

    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(message),
        backgroundColor:
            isError ? Colors.red : Colors.green,
      ),
    );
  }

  // BUILD SCREEN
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
                          borderRadius:
                              BorderRadius.circular(28),
                          boxShadow: [
                            BoxShadow(
                              color:
                                  venTwinNavy.withOpacity(.08),
                              blurRadius: 24,
                              offset: const Offset(0, 10),
                            ),
                          ],
                        ),
                        child: Form(
                          key: _formKey,
                          child: Column(
                            children: [
                              // HEADING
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
                                      'Welcome Back',
                                      style: TextStyle(
                                        fontSize: 24,
                                        fontWeight:
                                            FontWeight.w700,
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
                                  'Enter your email and password to sign in to VenTwin',
                                  style: TextStyle(
                                    color: venTwinMuted,
                                    fontSize: 15,
                                  ),
                                ),
                              ),
                              const SizedBox(height: 24),

                              // EMAIL FIELD
                              _AccountField(
                                controller: _emailController,
                                hint: 'Email Address',
                                icon: Icons.email,
                                keyboardType:
                                    TextInputType.emailAddress,
                                validator: (value) {
                                  final v =
                                      value?.trim() ?? '';

                                  if (v.isEmpty ||
                                      !v.contains('@') ||
                                      !v.contains('.')) {
                                    return 'Enter a valid email address';
                                  }
                                  return null;
                                },
                              ),
                              const SizedBox(height: 14),

                              // PASSWORD FIELD
                              TextFormField(
                                controller: _passwordController,
                                obscureText: _obscurePassword,
                                validator: (value) {
                                  if (value == null ||
                                      value.isEmpty) {
                                    return 'Enter your password';
                                  }

                                  if (value.length < 6) {
                                    return 'Password must be at least 6 characters';
                                  }
                                  return null;
                                },
                                decoration: InputDecoration(
                                  hintText: 'Password',
                                  prefixIcon: const Icon(
                                    Icons.lock,
                                    color: venTwinNavy,
                                  ),
                                  suffixIcon: IconButton(
                                    onPressed: () {
                                      setState(() {
                                        _obscurePassword =
                                            !_obscurePassword;
                                      });
                                    },
                                    icon: Icon(
                                      _obscurePassword
                                          ? Icons.visibility_off
                                          : Icons.visibility,
                                      color: venTwinMuted,
                                    ),
                                  ),
                                  filled: true,
                                  fillColor:
                                      const Color(0xFFFCFDFF),
                                  contentPadding:
                                      const EdgeInsets.symmetric(
                                    horizontal: 14,
                                    vertical: 18,
                                  ),
                                  border: OutlineInputBorder(
                                    borderRadius:
                                        BorderRadius.circular(16),
                                    borderSide: const BorderSide(
                                      color: Color(0xFFDCE1EA),
                                    ),
                                  ),
                                  enabledBorder:
                                      OutlineInputBorder(
                                    borderRadius:
                                        BorderRadius.circular(16),
                                    borderSide: const BorderSide(
                                      color: Color(0xFFDCE1EA),
                                    ),
                                  ),
                                ),
                              ),
                              const SizedBox(height: 22),

                              // SIGN IN BUTTON
                              SizedBox(
                                width: double.infinity,
                                height: 56,
                                child: FilledButton(
                                  onPressed:
                                      _isBusy ? null : _signIn,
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
                                              'Sign In',
                                              style: TextStyle(
                                                fontSize: 19,
                                              ),
                                            ),
                                            SizedBox(width: 10),
                                            Icon(
                                              Icons.arrow_forward,
                                            ),
                                          ],
                                        ),
                                ),
                              ),
                              const SizedBox(height: 22),

                              // OR DIVIDER
                              const Row(
                                children: [
                                  Expanded(child: Divider()),
                                  Padding(
                                    padding:
                                        EdgeInsets.symmetric(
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

// ACCOUNT INPUT FIELD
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
        prefixIcon: Icon(
          icon,
          color: venTwinNavy,
        ),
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

// VEN TWIN BRAND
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

// BLUE WAVES BACKGROUND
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
  bool shouldRepaint(
    covariant CustomPainter oldDelegate,
  ) => false;
}
