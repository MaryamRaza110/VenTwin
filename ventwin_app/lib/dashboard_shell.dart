
import 'package:flutter/material.dart';

import 'home.dart';
import 'stats.dart';
import 'rooms.dart' as rooms;
import 'profile.dart';
import 'navigation.dart';
import 'mqtt_service.dart' as mqtt;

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
  late final mqtt.MqttService _mqtt;
  late final List<Widget> _screens;

  @override
  void initState() {
    super.initState();

    _mqtt = mqtt.MqttService();

_screens = [
  VenTwinDashboardScreen(
    mqtt: _mqtt,
    email: widget.email,
  ),

  StatsScreen(),

  rooms.RoomsScreen(
    telemetryStream: _mqtt.dataStream,
  ),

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
