
import 'package:flutter/material.dart';

class VenTwinBottomNavBar extends StatelessWidget {
  const VenTwinBottomNavBar({
    super.key,
    required this.selectedIndex,
    required this.onSelect,
  });

  final int selectedIndex;
  final ValueChanged<int> onSelect;

  @override
  Widget build(BuildContext context) {
    const activeBlue = Color(0xFF2864CC);
    const inactiveSlate = Color(0xFF5D6B7E);

    return Container(
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.96),
        borderRadius: const BorderRadius.vertical(
          top: Radius.circular(20),
        ),
        boxShadow: [
          BoxShadow(
            color: const Color(0xFF1A3B6E)
                .withValues(alpha: 0.08),
            blurRadius: 14,
            offset: const Offset(0, -3),
          ),
        ],
      ),
      child: SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.only(
            top: 5,
            bottom: 4,
          ),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.spaceAround,
            children: [
              // HOME
              _VenTwinNavItem(
                icon: Icons.home,
                label: 'Home',
                isSelected: selectedIndex == 0,
                activeColor: activeBlue,
                inactiveColor: inactiveSlate,
                onTap: () => onSelect(0),
              ),

              // WEATHER ICON - OPENS EXISTING STATS SCREEN
              _VenTwinNavItem(
                icon: Icons.wb_cloudy_rounded,
                label: '',
                isSelected: selectedIndex == 1,
                activeColor: activeBlue,
                inactiveColor: inactiveSlate,
                onTap: () => onSelect(1),
                iconOnly: true,
              ),

              // ROOMS
              _VenTwinNavItem(
                icon: Icons.meeting_room_rounded,
                label: 'Rooms',
                isSelected: selectedIndex == 2,
                activeColor: activeBlue,
                inactiveColor: inactiveSlate,
                onTap: () => onSelect(2),
              ),

              // PROFILE
              _VenTwinNavItem(
                icon: Icons.person,
                label: 'Profile',
                isSelected: selectedIndex == 3,
                activeColor: activeBlue,
                inactiveColor: inactiveSlate,
                onTap: () => onSelect(3),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _VenTwinNavItem extends StatelessWidget {
  const _VenTwinNavItem({
    required this.icon,
    required this.label,
    required this.isSelected,
    required this.activeColor,
    required this.inactiveColor,
    required this.onTap,
    this.iconOnly = false,
  });

  final IconData icon;
  final String label;
  final bool isSelected;
  final Color activeColor;
  final Color inactiveColor;
  final VoidCallback onTap;
  final bool iconOnly;

  @override
  Widget build(BuildContext context) {
    final color = isSelected
        ? activeColor
        : inactiveColor;

    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(12),
      child: Padding(
        padding: const EdgeInsets.symmetric(
          horizontal: 14,
          vertical: 2,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              icon,
              size: 22,
              color: color,
            ),

            if (!iconOnly) ...[
              const SizedBox(height: 1),
              Text(
                label,
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: isSelected
                      ? FontWeight.w600
                      : FontWeight.w400,
                  color: color,
                ),
              ),
            ],

            const SizedBox(height: 3),

            AnimatedContainer(
              duration: const Duration(milliseconds: 200),
              width: isSelected ? 30 : 0,
              height: 2.5,
              decoration: BoxDecoration(
                color: activeColor,
                borderRadius: BorderRadius.circular(2),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
