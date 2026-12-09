
import 'package:flutter/material.dart';
import 'home.dart';
import 'stats.dart';
import 'profile.dart';
import 'navigation.dart';

class DashboardShell extends StatefulWidget {
  const DashboardShell({super.key});

  @override
  State<DashboardShell> createState() => _DashboardShellState();
}

class _DashboardShellState extends State<DashboardShell> {
  int _selectedIndex = 0;

  final List<Widget> _screens = const [
    VenTwinDashboardScreen(),
    StatsScreen(),
    ProfileScreen(),
  ];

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
