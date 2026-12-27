import 'package:flutter/material.dart';

import '../models/protocol.dart';
import '../services/home_control_controller.dart';
import '../widgets/device_picker_sheet.dart';
import 'dashboard_tab.dart';
import 'terminal_tab.dart';

/// Top-level scaffold hosting the App dashboard and Bluetooth Terminal tabs.
class HomeScreen extends StatefulWidget {
  const HomeScreen({
    super.key,
    required this.controller,
    required this.isDarkMode,
    required this.onToggleTheme,
  });

  final HomeControlController controller;
  final bool isDarkMode;
  final VoidCallback onToggleTheme;

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  int _selectedIndex = 0;

  void _openDevicePicker() {
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (_) => DevicePickerSheet(controller: widget.controller),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return ListenableBuilder(
      listenable: widget.controller,
      builder: (context, _) {
        final ctrl = widget.controller;
        final (chipLabel, chipBg, chipFg) = switch (ctrl.connectionStatus) {
          ConnectionStatus.connected => (
              ctrl.isSimulatorMode ? '● Simulator' : '● Connected',
              Colors.green.withValues(alpha: 0.18),
              Colors.green.shade700,
            ),
          ConnectionStatus.connecting => (
              'Connecting…',
              Colors.amber.withValues(alpha: 0.2),
              Colors.amber.shade800,
            ),
          ConnectionStatus.disconnected => (
              'Connect HC-05',
              theme.colorScheme.surfaceContainerHighest,
              theme.colorScheme.onSurfaceVariant,
            ),
        };

        return Scaffold(
          appBar: AppBar(
            title: const Text(
              'Home Control',
              style: TextStyle(fontWeight: FontWeight.w800),
            ),
            actions: [
              IconButton(
                onPressed: widget.onToggleTheme,
                icon: Icon(
                  widget.isDarkMode
                      ? Icons.light_mode_rounded
                      : Icons.dark_mode_rounded,
                ),
                tooltip: 'Toggle theme',
              ),
              Padding(
                padding: const EdgeInsets.only(right: 12),
                child: ActionChip(
                  onPressed: _openDevicePicker,
                  backgroundColor: chipBg,
                  side: BorderSide.none,
                  label: Text(
                    chipLabel,
                    style: TextStyle(
                      color: chipFg,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
              ),
            ],
          ),
          body: Column(
            children: [
              if (ctrl.lastError != null)
                MaterialBanner(
                  content: Text(ctrl.lastError!),
                  backgroundColor: theme.colorScheme.errorContainer,
                  actions: [
                    TextButton(
                      onPressed: ctrl.clearError,
                      child: const Text('Dismiss'),
                    ),
                  ],
                ),
              Expanded(
                child: IndexedStack(
                  index: _selectedIndex,
                  children: [
                    DashboardTab(controller: ctrl),
                    TerminalTab(controller: ctrl),
                  ],
                ),
              ),
            ],
          ),
          bottomNavigationBar: NavigationBar(
            selectedIndex: _selectedIndex,
            onDestinationSelected: (i) => setState(() => _selectedIndex = i),
            destinations: const [
              NavigationDestination(
                icon: Icon(Icons.dashboard_outlined),
                selectedIcon: Icon(Icons.dashboard_rounded),
                label: 'App',
              ),
              NavigationDestination(
                icon: Icon(Icons.terminal_outlined),
                selectedIcon: Icon(Icons.terminal_rounded),
                label: 'Terminal',
              ),
            ],
          ),
        );
      },
    );
  }
}
