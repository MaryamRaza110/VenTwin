import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'account_setup.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  await Supabase.initialize(
    url: 'https://rlpqqaknuvpwadhtjmvs.supabase.co',
    // Generate a NEW publishable key because the previous one was exposed.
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
      home: const AccountSetupScreen(),
    );
  }
}
