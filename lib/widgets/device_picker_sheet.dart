import 'package:flutter/material.dart';

import '../services/board_transport.dart';
import '../services/home_control_controller.dart';
import '../services/simulator_transport.dart';

/// Modal sheet for choosing a paired HC-05 module, scanning nearby devices,
/// or launching the built-in TM4C123 Simulator.
class DevicePickerSheet extends StatefulWidget {
  const DevicePickerSheet({super.key, required this.controller});

  final HomeControlController controller;

  @override
  State<DevicePickerSheet> createState() => _DevicePickerSheetState();
}

class _DevicePickerSheetState extends State<DevicePickerSheet> {
  bool _loadingPaired = true;
  bool _bluetoothAvailable = true;

  @override
  void initState() {
    super.initState();
    _loadDevices();
  }

  Future<void> _loadDevices() async {
    setState(() => _loadingPaired = true);
    final available = await widget.controller.isBluetoothAvailable();
    if (available) {
      await widget.controller.refreshPairedDevices();
    }
    if (mounted) {
      setState(() {
        _bluetoothAvailable = available;
        _loadingPaired = false;
      });
    }
  }

  @override
  void dispose() {
    if (widget.controller.isDiscovering) {
      widget.controller.stopScan();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return ListenableBuilder(
      listenable: widget.controller,
      builder: (context, _) {
        final ctrl = widget.controller;
        return SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 20),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Center(
                  child: Container(
                    width: 40,
                    height: 4,
                    margin: const EdgeInsets.only(bottom: 12),
                    decoration: BoxDecoration(
                      color: theme.colorScheme.outlineVariant,
                      borderRadius: BorderRadius.circular(2),
                    ),
                  ),
                ),
                Row(
                  children: [
                    Icon(
                      Icons.bluetooth_rounded,
                      color: theme.colorScheme.primary,
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        'Connect to HC-05',
                        style: theme.textTheme.titleLarge?.copyWith(
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                    if (ctrl.isConnected)
                      TextButton.icon(
                        onPressed: () async {
                          await ctrl.disconnect();
                          if (context.mounted) Navigator.pop(context);
                        },
                        icon: const Icon(Icons.link_off_rounded, size: 18),
                        label: const Text('Disconnect'),
                        style: TextButton.styleFrom(
                          foregroundColor: theme.colorScheme.error,
                        ),
                      ),
                  ],
                ),
                const SizedBox(height: 4),
                Text(
                  'Pair HC-05 in Android Bluetooth Settings first (PIN: 1234 or 0000), then select it below.',
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
                if (ctrl.lastError != null) ...[
                  const SizedBox(height: 10),
                  Container(
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(
                      color: theme.colorScheme.errorContainer,
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: Text(
                      ctrl.lastError!,
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: theme.colorScheme.onErrorContainer,
                      ),
                    ),
                  ),
                ],
                const SizedBox(height: 12),
                Flexible(
                  child: SingleChildScrollView(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        _SectionHeader(
                          title: 'Paired Devices',
                          trailing: IconButton(
                            onPressed: _loadingPaired ? null : _loadDevices,
                            icon: const Icon(Icons.refresh_rounded, size: 20),
                            tooltip: 'Refresh paired devices',
                          ),
                        ),
                        if (!_bluetoothAvailable)
                          const _InfoBox(
                            text:
                                'Bluetooth Classic is unavailable on this platform. Use the TM4C123 Simulator below to test the app.',
                          )
                        else if (_loadingPaired)
                          const Padding(
                            padding: EdgeInsets.all(16),
                            child: Center(child: CircularProgressIndicator()),
                          )
                        else if (ctrl.pairedDevices.isEmpty)
                          const _InfoBox(
                            text:
                                'No paired devices found. Pair HC-05 in system Bluetooth settings or scan below.',
                          )
                        else
                          ...ctrl.pairedDevices.map(
                            (d) => _DeviceTile(
                              device: d,
                              isActive: ctrl.isConnected &&
                                  ctrl.connectedDeviceAddress == d.address,
                              onTap: () async {
                                Navigator.pop(context);
                                await ctrl.connectToDevice(d);
                              },
                            ),
                          ),
                        if (_bluetoothAvailable) ...[
                          const SizedBox(height: 10),
                          _SectionHeader(
                            title: 'Nearby Devices',
                            trailing: ctrl.isDiscovering
                                ? TextButton(
                                    onPressed: ctrl.stopScan,
                                    child: const Text('Stop'),
                                  )
                                : TextButton.icon(
                                    onPressed: ctrl.startScan,
                                    icon: const Icon(Icons.search, size: 18),
                                    label: const Text('Scan'),
                                  ),
                          ),
                          if (ctrl.isDiscovering)
                            const Padding(
                              padding: EdgeInsets.only(bottom: 8),
                              child: LinearProgressIndicator(),
                            ),
                          ...ctrl.discoveredDevices
                              .where(
                                (d) => !ctrl.pairedDevices
                                    .any((p) => p.address == d.address),
                              )
                              .map(
                                (d) => _DeviceTile(
                                  device: d,
                                  isActive: false,
                                  onTap: () async {
                                    await ctrl.stopScan();
                                    if (context.mounted) Navigator.pop(context);
                                    await ctrl.connectToDevice(d);
                                  },
                                ),
                              ),
                        ],
                        const SizedBox(height: 12),
                        const _SectionHeader(title: 'Testing Without Hardware'),
                        _DeviceTile(
                          device: SimulatorTransport.deviceInfo,
                          isActive: ctrl.isConnected && ctrl.isSimulatorMode,
                          subtitleOverride:
                              'Simulates TM4C123 firmware (R1–R6, TEMP every 1s)',
                          onTap: () async {
                            Navigator.pop(context);
                            await ctrl.connectSimulator();
                          },
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}

class _SectionHeader extends StatelessWidget {
  const _SectionHeader({required this.title, this.trailing});

  final String title;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Text(
          title.toUpperCase(),
          style: Theme.of(context).textTheme.labelMedium?.copyWith(
                fontWeight: FontWeight.w700,
                letterSpacing: 0.8,
                color: Theme.of(context).colorScheme.onSurfaceVariant,
              ),
        ),
        const Spacer(),
        ?trailing,
      ],
    );
  }
}

class _InfoBox extends StatelessWidget {
  const _InfoBox({required this.text});

  final String text;

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.symmetric(vertical: 6),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: Theme.of(context).colorScheme.surfaceContainerHighest,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Text(text, style: Theme.of(context).textTheme.bodySmall),
    );
  }
}

class _DeviceTile extends StatelessWidget {
  const _DeviceTile({
    required this.device,
    required this.isActive,
    required this.onTap,
    this.subtitleOverride,
  });

  final BluetoothDeviceInfo device;
  final bool isActive;
  final VoidCallback onTap;
  final String? subtitleOverride;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isHc05 = device.name.toUpperCase().contains('HC-05') ||
        device.name.toUpperCase().contains('HC-06');

    return Card(
      elevation: 0,
      color: isActive
          ? theme.colorScheme.primaryContainer
          : theme.colorScheme.surfaceContainerHigh,
      margin: const EdgeInsets.symmetric(vertical: 4),
      child: ListTile(
        leading: CircleAvatar(
          backgroundColor: device.isSimulator
              ? theme.colorScheme.tertiaryContainer
              : isHc05
                  ? theme.colorScheme.primaryContainer
                  : theme.colorScheme.surfaceContainerHighest,
          child: Icon(
            device.isSimulator
                ? Icons.memory_rounded
                : Icons.bluetooth_connected_rounded,
            color: device.isSimulator
                ? theme.colorScheme.onTertiaryContainer
                : theme.colorScheme.primary,
          ),
        ),
        title: Text(
          device.name,
          style: const TextStyle(fontWeight: FontWeight.w600),
        ),
        subtitle: Text(subtitleOverride ?? device.address),
        trailing: isActive
            ? Chip(
                label: const Text('Connected'),
                backgroundColor: theme.colorScheme.primary,
                labelStyle: TextStyle(
                  color: theme.colorScheme.onPrimary,
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                ),
              )
            : const Icon(Icons.chevron_right_rounded),
        onTap: onTap,
      ),
    );
  }
}
