
import 'package:flutter/material.dart';

import 'home.dart';
import 'stats.dart';
import 'rooms.dart';
import 'profile.dart';
import 'navigation.dart';
import 'mqtt_service.dart';

class DashboardShell extends StatefulWidget {
  final String email;

  const DashboardShell({
    super.key,
    required this.email,
  });

  @override
  State<DashboardShell> createState() =>
      _DashboardShellState();
}

class _DashboardShellState extends State<DashboardShell> {
  int _selectedIndex = 0;

  // One shared MQTT connection for Home and Stats.
  late final MqttService _mqtt;

  late final List<Widget> _screens;

  @override
  void initState() {
    super.initState();

    _mqtt = MqttService();

    _screens = [
      // INDEX 0: HOME
      VenTwinDashboardScreen(
        mqtt: _mqtt,
        email: widget.email,
      ),

      // INDEX 1: WEATHER ICON (EXISTING STATS SCREEN)
      StatsScreen(),

      // INDEX 2: ROOMS
      const RoomsScreen(),

      // INDEX 3: PROFILE
      const ProfileScreen(),
    ];
  }

  void _onItemSelected(int index) {
    if (index < 0 || index >= _screens.length) {
      return;
    }

    setState(() {
      _selectedIndex = index;
    });
  }

  @override
  void dispose() {
    // Close the shared MQTT connection
    // when the dashboard is removed.
    _mqtt.dispose();

    super.dispose();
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
