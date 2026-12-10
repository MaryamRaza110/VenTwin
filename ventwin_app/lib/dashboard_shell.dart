
import 'package:flutter/material.dart';
import 'package:wifi_iot/wifi_iot.dart';

import 'home.dart';
import 'stats.dart';
import 'profile.dart';
import 'navigation.dart';
import 'main.dart' show VenTwinDatabase;

class DashboardShell extends StatefulWidget {
  const DashboardShell({super.key});

  @override
  State<DashboardShell> createState() => _DashboardShellState();
}

class _DashboardShellState extends State<DashboardShell> {
  int _selectedIndex = 0;

  bool _wifiDialogShown = false;

  final List<Widget> _screens = const [
    VenTwinDashboardScreen(),
    StatsScreen(),
    ProfileScreen(),
  ];

  @override
  void initState() {
    super.initState();

    WidgetsBinding.instance.addPostFrameCallback((_) {
      _showWiFiConfirmation();
    });
  }

  Future<void> _showWiFiConfirmation() async {
    if (!mounted || _wifiDialogShown) return;

    _wifiDialogShown = true;

    final shouldSwitch = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (dialogContext) {
        return AlertDialog(
          title: const Text('VenTwin Wi-Fi Setup'),
          content: const Text(
            'Your ESP32 has been configured successfully!\n\n'
            'Would you like to disconnect your phone from '
            'VenTwin-Setup and connect to your normal Wi-Fi network?',
          ),
          actions: [
            TextButton(
              onPressed: () {
                Navigator.pop(dialogContext, false);
              },
              child: const Text('Cancel'),
            ),
            ElevatedButton(
              onPressed: () {
                Navigator.pop(dialogContext, true);
              },
              child: const Text('Continue'),
            ),
          ],
        );
      },
    );

    if (!mounted || shouldSwitch != true) return;

    await _switchToNormalWiFi();
  }

  Future<void> _switchToNormalWiFi() async {
    try {
      // Retrieve the saved Wi-Fi details from SQLite.
      final details =
          await VenTwinDatabase.instance.getSetupDetails();

      if (details == null) {
        throw Exception('Saved Wi-Fi details not found.');
      }

      final ssid = details['wifi_ssid'] as String;
      final password = details['wifi_password'] as String;

      if (!mounted) return;

      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Connecting to your normal Wi-Fi...'),
        ),
      );

      final connected = await WiFiForIoTPlugin.connect(
        ssid,
        password: password,
        security: NetworkSecurity.WPA,
        joinOnce: false,
        withInternet: true,
        timeoutInSeconds: 30,
      );

      if (!mounted) return;

      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            connected
                ? 'Connected to your normal Wi-Fi successfully!'
                : 'Could not switch Wi-Fi. Please connect manually.',
          ),
          backgroundColor:
              connected ? Colors.green : Colors.orange,
          duration: const Duration(seconds: 5),
        ),
      );
    } catch (e) {
      if (!mounted) return;

      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Wi-Fi switching failed: $e'),
          backgroundColor: Colors.red,
        ),
      );
    }
  }

  void _onItemSelected(int index) {
    setState(() {
      _selectedIndex = index;
    });
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: IndexedStack(
        index: _selectedIndex,
        children: _screens,
      ),
      bottomNavigationBar: VenTwinBottomNavBar(
        selectedIndex: _selectedIndex,
        onSelect: _onItemSelected,
      ),
    );
  }
}
