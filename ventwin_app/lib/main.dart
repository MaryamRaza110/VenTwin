
import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'account_setup.dart';
import 'system_setup.dart';
import 'dashboard_shell.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  await Supabase.initialize(
    url: 'https://rlpqqaknuvpwadhtjmvs.supabase.co',
    anonKey: 'sb_publishable_2mslXS1RHJSuk0kf_TEe9A_MIMecI0C',
  );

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
      home: const AppStartScreen(),
    );
  }
}

class AppStartScreen extends StatefulWidget {
  const AppStartScreen({super.key});

  @override
  State<AppStartScreen> createState() => _AppStartScreenState();
}

class _AppStartScreenState extends State<AppStartScreen> {
  late Future<Widget> _initialScreen;

  @override
  void initState() {
    super.initState();
    _initialScreen = _checkUserSetup();
  }

  Future<Widget> _checkUserSetup() async {
    final supabase = Supabase.instance.client;

    // Check whether a user is already logged in.
    final user = supabase.auth.currentUser;

    if (user == null) {
      return const AccountSetupScreen();
    }

    final email = user.email ?? '';

    final username =
        user.userMetadata?['username']?.toString() ??
        email.split('@').first;

    // Check whether this user has completed System Setup.
    final setupData = await supabase
        .from('VenTwin System Data')
        .select('user_id')
        .eq('user_id', user.id)
        .limit(1)
        .maybeSingle();

    if (setupData != null) {
      // Setup already completed: open Dashboard.
      return DashboardShell(email: email);
    }

    // Account exists, but System Setup is not completed.
    return SystemSetupScreen(
      username: username,
      email: email,
    );
  }

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<Widget>(
      future: _initialScreen,
      builder: (context, snapshot) {
        if (snapshot.connectionState == ConnectionState.waiting) {
          return const Scaffold(
            backgroundColor: Color(0xFFF4F8FF),
            body: Center(
              child: CircularProgressIndicator(
                color: Color(0xFF3477E8),
              ),
            ),
          );
        }

        if (snapshot.hasError) {
  return Scaffold(
    backgroundColor: const Color(0xFFF4F8FF),
    body: Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(
              Icons.error_outline,
              color: Colors.red,
              size: 45,
            ),
            const SizedBox(height: 15),
            const Text(
              'Account Loading Error',
              style: TextStyle(
                fontSize: 20,
                fontWeight: FontWeight.bold,
              ),
            ),
            const SizedBox(height: 12),
            SelectableText(
              snapshot.error.toString(),
              textAlign: TextAlign.center,
              style: const TextStyle(color: Colors.red),
            ),
            const SizedBox(height: 20),
            ElevatedButton(
              onPressed: () {
                setState(() {
                  _initialScreen = _checkUserSetup();
                });
              },
              child: const Text('Try Again'),
            ),
          ],
        ),
      ),
    ),
  );
}

        return snapshot.data ?? const AccountSetupScreen();
      },
    );
  }
}
