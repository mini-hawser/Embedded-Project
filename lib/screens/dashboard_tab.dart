import 'package:flutter/material.dart';

import '../models/protocol.dart';
import '../services/home_control_controller.dart';

/// Main dashboard tab implementing Requirements R1–R6:
/// - R1: Lamp control (PA2)
/// - R2: Plug control (PA3)
/// - R3: Door status (PA4)
/// - R4: Room temperature every 1 s (LM35 on PE3)
/// - R5: Temperature limit + alarm alert
/// - R6: Timestamped door log using phone clock
class DashboardTab extends StatelessWidget {
  const DashboardTab({super.key, required this.controller});

  final HomeControlController controller;

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: controller,
      builder: (context, _) {
        final ctrl = controller;
        return ListView(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
          children: [
            if (ctrl.alarmActive) _AlarmBanner(ctrl: ctrl),
            _TemperatureCard(ctrl: ctrl),
            const SizedBox(height: 12),
            Row(
              children: [
                Expanded(
                  child: _ApplianceCard(
                    title: 'Lamp',
                    subtitle: 'PA2 · Relay 1',
                    icon: ctrl.lampOn
                        ? Icons.lightbulb_rounded
                        : Icons.lightbulb_outline_rounded,
                    isOn: ctrl.lampOn,
                    isPending: ctrl.lampPending,
                    enabled: ctrl.isConnected,
                    activeColor: Colors.amber.shade600,
                    onToggle: ctrl.toggleLamp,
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: _ApplianceCard(
                    title: 'Plug',
                    subtitle: 'PA3 · Relay 2',
                    icon: Icons.power_rounded,
                    isOn: ctrl.plugOn,
                    isPending: ctrl.plugPending,
                    enabled: ctrl.isConnected,
                    activeColor: Colors.teal.shade500,
                    onToggle: ctrl.togglePlug,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            _DoorStatusCard(doorState: ctrl.doorState),
            const SizedBox(height: 12),
            _TemperatureLimitCard(ctrl: ctrl),
            const SizedBox(height: 12),
            _DoorLogCard(ctrl: ctrl),
            if (ctrl.isConnected && ctrl.isSimulatorMode) ...[
              const SizedBox(height: 12),
              _SimulatorControlsCard(ctrl: ctrl),
            ],
          ],
        );
      },
    );
  }
}

class _AlarmBanner extends StatelessWidget {
  const _AlarmBanner({required this.ctrl});

  final HomeControlController ctrl;

  @override
  Widget build(BuildContext context) {
    final tempLabel = ctrl.temperatureC != null
        ? '${ctrl.temperatureC!.toStringAsFixed(1)}°C'
        : '--.-°C';
    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
      decoration: BoxDecoration(
        color: Colors.red.shade600,
        borderRadius: BorderRadius.circular(18),
        boxShadow: [
          BoxShadow(
            color: Colors.red.withValues(alpha: 0.35),
            blurRadius: 12,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Row(
        children: [
          const Icon(
            Icons.warning_amber_rounded,
            color: Colors.white,
            size: 30,
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'Temperature above limit!',
                  style: TextStyle(
                    color: Colors.white,
                    fontSize: 16,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                Text(
                  '$tempLabel exceeds limit of ${ctrl.limitC}°C',
                  style: const TextStyle(
                    color: Colors.white70,
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _TemperatureCard extends StatelessWidget {
  const _TemperatureCard({required this.ctrl});

  final HomeControlController ctrl;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final tempText = ctrl.temperatureC == null
        ? '--.-°'
        : '${ctrl.temperatureC!.toStringAsFixed(1)}°';

    return Card(
      elevation: 0,
      color: theme.colorScheme.surfaceContainerHigh,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
      child: Padding(
        padding: const EdgeInsets.all(18),
        child: Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'ROOM TEMPERATURE',
                    style: theme.textTheme.labelMedium?.copyWith(
                      fontWeight: FontWeight.w700,
                      letterSpacing: 0.8,
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                  ),
                  const SizedBox(height: 6),
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.baseline,
                    textBaseline: TextBaseline.alphabetic,
                    children: [
                      Text(
                        tempText,
                        style: theme.textTheme.displayMedium?.copyWith(
                          fontWeight: FontWeight.w800,
                          color: ctrl.alarmActive
                              ? theme.colorScheme.error
                              : theme.colorScheme.onSurface,
                        ),
                      ),
                      const SizedBox(width: 4),
                      Text(
                        'C',
                        style: theme.textTheme.titleLarge?.copyWith(
                          fontWeight: FontWeight.w700,
                          color: theme.colorScheme.onSurfaceVariant,
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
            Column(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                  decoration: BoxDecoration(
                    color: theme.colorScheme.primaryContainer,
                    borderRadius: BorderRadius.circular(20),
                  ),
                  child: Text(
                    'Limit: ${ctrl.limitC}°C',
                    style: theme.textTheme.labelMedium?.copyWith(
                      fontWeight: FontWeight.w700,
                      color: theme.colorScheme.onPrimaryContainer,
                    ),
                  ),
                ),
                const SizedBox(height: 10),
                Text(
                  'Updated',
                  style: theme.textTheme.labelSmall?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
                Text(
                  ctrl.temperatureAgeLabel,
                  style: theme.textTheme.bodyMedium?.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _ApplianceCard extends StatelessWidget {
  const _ApplianceCard({
    required this.title,
    required this.subtitle,
    required this.icon,
    required this.isOn,
    required this.isPending,
    required this.enabled,
    required this.activeColor,
    required this.onToggle,
  });

  final String title;
  final String subtitle;
  final IconData icon;
  final bool isOn;
  final bool isPending;
  final bool enabled;
  final Color activeColor;
  final VoidCallback onToggle;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final statusLabel = isPending
        ? 'Waiting ACK…'
        : isOn
            ? 'ON'
            : 'OFF';

    return Card(
      elevation: 0,
      color: isOn
          ? activeColor.withValues(alpha: 0.14)
          : theme.colorScheme.surfaceContainerHigh,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(20),
        side: isOn
            ? BorderSide(color: activeColor.withValues(alpha: 0.6), width: 1.5)
            : BorderSide.none,
      ),
      child: InkWell(
        borderRadius: BorderRadius.circular(20),
        onTap: enabled && !isPending ? onToggle : null,
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Icon(
                    icon,
                    size: 30,
                    color: isOn
                        ? activeColor
                        : theme.colorScheme.onSurfaceVariant,
                  ),
                  if (isPending)
                    const SizedBox(
                      width: 22,
                      height: 22,
                      child: CircularProgressIndicator(strokeWidth: 2.5),
                    )
                  else
                    Switch(
                      value: isOn,
                      onChanged: enabled ? (_) => onToggle() : null,
                    ),
                ],
              ),
              const SizedBox(height: 10),
              Text(
                title,
                style: theme.textTheme.titleMedium?.copyWith(
                  fontWeight: FontWeight.w700,
                ),
              ),
              Text(
                '$statusLabel · $subtitle',
                style: theme.textTheme.bodySmall?.copyWith(
                  fontWeight: FontWeight.w600,
                  color: isPending
                      ? Colors.amber.shade700
                      : isOn
                          ? activeColor
                          : theme.colorScheme.onSurfaceVariant,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _DoorStatusCard extends StatelessWidget {
  const _DoorStatusCard({required this.doorState});

  final DoorState doorState;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final (label, bg, fg, icon) = switch (doorState) {
      DoorState.open => (
          'OPEN',
          Colors.red.withValues(alpha: 0.16),
          Colors.red.shade600,
          Icons.door_front_door_outlined,
        ),
      DoorState.closed => (
          'CLOSED',
          Colors.green.withValues(alpha: 0.16),
          Colors.green.shade600,
          Icons.door_front_door_rounded,
        ),
      DoorState.unknown => (
          'UNKNOWN',
          theme.colorScheme.surfaceContainerHighest,
          theme.colorScheme.onSurfaceVariant,
          Icons.sensors_off_rounded,
        ),
    };

    return Card(
      elevation: 0,
      color: theme.colorScheme.surfaceContainerHigh,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 14),
        child: Row(
          children: [
            Icon(icon, color: fg, size: 28),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'DOOR STATUS',
                    style: theme.textTheme.labelMedium?.copyWith(
                      fontWeight: FontWeight.w700,
                      letterSpacing: 0.8,
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                  ),
                  Text(
                    'PA4 · MC-38 Reed Switch',
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                  ),
                ],
              ),
            ),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
              decoration: BoxDecoration(
                color: bg,
                borderRadius: BorderRadius.circular(20),
              ),
              child: Text(
                label,
                style: TextStyle(
                  color: fg,
                  fontWeight: FontWeight.w800,
                  letterSpacing: 0.6,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _TemperatureLimitCard extends StatelessWidget {
  const _TemperatureLimitCard({required this.ctrl});

  final HomeControlController ctrl;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDirty = ctrl.draftLimitC != ctrl.limitC;

    return Card(
      elevation: 0,
      color: theme.colorScheme.surfaceContainerHigh,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 14),
        child: Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'TEMP LIMIT',
                    style: theme.textTheme.labelMedium?.copyWith(
                      fontWeight: FontWeight.w700,
                      letterSpacing: 0.8,
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                  ),
                  Text(
                    isDirty
                        ? 'Board active: ${ctrl.limitC}°C (unsaved)'
                        : 'Active threshold: ${ctrl.limitC}°C',
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: isDirty
                          ? Colors.amber.shade700
                          : theme.colorScheme.onSurfaceVariant,
                    ),
                  ),
                ],
              ),
            ),
            IconButton.filledTonal(
              onPressed: ctrl.decrementDraftLimit,
              icon: const Icon(Icons.remove_rounded),
              tooltip: 'Decrease limit',
            ),
            SizedBox(
              width: 58,
              child: Text(
                '${ctrl.draftLimitC}°',
                textAlign: TextAlign.center,
                style: theme.textTheme.titleLarge?.copyWith(
                  fontWeight: FontWeight.w800,
                ),
              ),
            ),
            IconButton.filledTonal(
              onPressed: ctrl.incrementDraftLimit,
              icon: const Icon(Icons.add_rounded),
              tooltip: 'Increase limit',
            ),
            const SizedBox(width: 8),
            FilledButton(
              onPressed: ctrl.isConnected && !ctrl.limitPending
                  ? ctrl.applyLimit
                  : null,
              child: ctrl.limitPending
                  ? const SizedBox(
                      width: 16,
                      height: 16,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        color: Colors.white,
                      ),
                    )
                  : const Text('Set'),
            ),
          ],
        ),
      ),
    );
  }
}

class _DoorLogCard extends StatelessWidget {
  const _DoorLogCard({required this.ctrl});

  final HomeControlController ctrl;

  String _formatTime(DateTime dt) {
    String two(int v) => v.toString().padLeft(2, '0');
    return '${two(dt.hour)}:${two(dt.minute)}:${two(dt.second)}';
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Card(
      elevation: 0,
      color: theme.colorScheme.surfaceContainerHigh,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
      child: Padding(
        padding: const EdgeInsets.all(18),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Text(
                  'DOOR LOG',
                  style: theme.textTheme.labelMedium?.copyWith(
                    fontWeight: FontWeight.w700,
                    letterSpacing: 0.8,
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
                const Spacer(),
                if (ctrl.doorLog.isNotEmpty)
                  TextButton(
                    onPressed: ctrl.clearDoorLog,
                    child: const Text('Clear'),
                  ),
                const SizedBox(width: 4),
                OutlinedButton.icon(
                  onPressed: ctrl.isConnected ? ctrl.sendStatusQuery : null,
                  icon: const Icon(Icons.sync_rounded, size: 16),
                  label: const Text('STATUS?'),
                ),
              ],
            ),
            const SizedBox(height: 8),
            if (ctrl.doorLog.isEmpty)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 12),
                child: Text(
                  'No door events recorded yet',
                  style: theme.textTheme.bodyMedium?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
              )
            else
              ConstrainedBox(
                constraints: const BoxConstraints(maxHeight: 200),
                child: ListView.separated(
                  shrinkWrap: true,
                  itemCount: ctrl.doorLog.length,
                  separatorBuilder: (_, _) => const Divider(height: 1),
                  itemBuilder: (context, index) {
                    final entry = ctrl.doorLog[index];
                    final isOpen = entry.state == DoorState.open;
                    return Padding(
                      padding: const EdgeInsets.symmetric(vertical: 8),
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Text(
                            _formatTime(entry.timestamp),
                            style: const TextStyle(
                              fontFamily: 'monospace',
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                          Text(
                            isOpen ? 'OPEN' : 'CLOSED',
                            style: TextStyle(
                              fontWeight: FontWeight.w800,
                              color: isOpen
                                  ? Colors.red.shade600
                                  : Colors.green.shade600,
                            ),
                          ),
                        ],
                      ),
                    );
                  },
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class _SimulatorControlsCard extends StatelessWidget {
  const _SimulatorControlsCard({required this.ctrl});

  final HomeControlController ctrl;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final sim = ctrl.simulator;
    return Card(
      elevation: 0,
      color: theme.colorScheme.tertiaryContainer.withValues(alpha: 0.45),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(20),
        side: BorderSide(color: theme.colorScheme.tertiary.withValues(alpha: 0.4)),
      ),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(Icons.science_rounded,
                    size: 18, color: theme.colorScheme.tertiary),
                const SizedBox(width: 8),
                Text(
                  'VIRTUAL TM4C123 BENCH',
                  style: theme.textTheme.labelMedium?.copyWith(
                    fontWeight: FontWeight.w800,
                    letterSpacing: 0.8,
                    color: theme.colorScheme.tertiary,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 10),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                const Text(
                  'Simulate Door Reed Switch (PA4)',
                  style: TextStyle(fontWeight: FontWeight.w600),
                ),
                SegmentedButton<bool>(
                  segments: const [
                    ButtonSegment(value: false, label: Text('Closed')),
                    ButtonSegment(value: true, label: Text('Open')),
                  ],
                  selected: {sim.simDoorOpen},
                  onSelectionChanged: (s) => sim.setSimDoorOpen(s.first),
                ),
              ],
            ),
            const SizedBox(height: 8),
            Row(
              children: [
                const Text(
                  'LM35 Temp:',
                  style: TextStyle(fontWeight: FontWeight.w600),
                ),
                Expanded(
                  child: Slider(
                    min: 15,
                    max: 45,
                    divisions: 60,
                    value: sim.simTargetTemp.clamp(15.0, 45.0),
                    label: '${sim.simTargetTemp.toStringAsFixed(1)}°C',
                    onChanged: (v) => sim.setSimTargetTemp(v),
                  ),
                ),
                Text(
                  '${sim.simTargetTemp.toStringAsFixed(1)}°C',
                  style: const TextStyle(
                    fontFamily: 'monospace',
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
