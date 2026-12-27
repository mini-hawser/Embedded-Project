import 'package:flutter/material.dart';

import '../models/protocol.dart';
import '../services/home_control_controller.dart';

/// Serial Bluetooth terminal tab for inspecting raw ASCII messages and
/// sending protocol commands manually.
class TerminalTab extends StatefulWidget {
  const TerminalTab({super.key, required this.controller});

  final HomeControlController controller;

  @override
  State<TerminalTab> createState() => _TerminalTabState();
}

class _TerminalTabState extends State<TerminalTab> {
  final TextEditingController _inputCtrl = TextEditingController();
  final ScrollController _scrollCtrl = ScrollController();
  int _lastCount = 0;

  static const List<String> _quickCommands = [
    'LAMP:1',
    'LAMP:0',
    'PLUG:1',
    'PLUG:0',
    'LIMIT:25',
    'STATUS?',
    'PING',
  ];

  @override
  void dispose() {
    _inputCtrl.dispose();
    _scrollCtrl.dispose();
    super.dispose();
  }

  void _scrollToBottomIfNeeded(int count) {
    if (count != _lastCount) {
      _lastCount = count;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (_scrollCtrl.hasClients) {
          _scrollCtrl.jumpTo(_scrollCtrl.position.maxScrollExtent);
        }
      });
    }
  }

  Future<void> _send([String? override]) async {
    final text = (override ?? _inputCtrl.text).trim();
    if (text.isEmpty) return;
    final sent = await widget.controller.sendCommandLine(text);
    if (sent && override == null) {
      _inputCtrl.clear();
    } else if (!sent && mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Connect to HC-05 or Simulator first')),
      );
    }
  }

  String _formatTime(DateTime dt) {
    String two(int v) => v.toString().padLeft(2, '0');
    return '${two(dt.hour)}:${two(dt.minute)}:${two(dt.second)}';
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return ListenableBuilder(
      listenable: widget.controller,
      builder: (context, _) {
        final ctrl = controller;
        _scrollToBottomIfNeeded(ctrl.terminalEntries.length);

        return Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 4),
              child: Row(
                children: [
                  Text(
                    '9600 BAUD · ASCII',
                    style: theme.textTheme.labelMedium?.copyWith(
                      fontWeight: FontWeight.w700,
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                  ),
                  const Spacer(),
                  FilterChip(
                    label: Text(ctrl.useCrlf ? r'\r\n' : r'\n'),
                    selected: ctrl.useCrlf,
                    onSelected: (_) => ctrl.toggleCrlf(),
                    tooltip: 'Toggle line ending',
                  ),
                  const SizedBox(width: 8),
                  IconButton(
                    onPressed:
                        ctrl.terminalEntries.isEmpty ? null : ctrl.clearTerminal,
                    icon: const Icon(Icons.delete_outline_rounded),
                    tooltip: 'Clear terminal',
                  ),
                ],
              ),
            ),
            Expanded(
              child: Container(
                margin: const EdgeInsets.symmetric(horizontal: 16),
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: theme.brightness == Brightness.dark
                      ? const Color(0xFF070B12)
                      : const Color(0xFFF6F8FC),
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(color: theme.colorScheme.outlineVariant),
                ),
                child: ctrl.terminalEntries.isEmpty
                    ? Center(
                        child: Text(
                          'Serial output will appear here.\nConnect to HC-05 or Simulator to begin.',
                          textAlign: TextAlign.center,
                          style: theme.textTheme.bodyMedium?.copyWith(
                            color: theme.colorScheme.onSurfaceVariant,
                          ),
                        ),
                      )
                    : ListView.builder(
                        controller: _scrollCtrl,
                        itemCount: ctrl.terminalEntries.length,
                        itemBuilder: (context, index) {
                          final e = ctrl.terminalEntries[index];
                          final (prefix, color) = switch (e.direction) {
                            TerminalDirection.outgoing => (
                                '→ ',
                                theme.colorScheme.primary,
                              ),
                            TerminalDirection.incoming => (
                                '← ',
                                Colors.green.shade500,
                              ),
                            TerminalDirection.error => (
                                '⚠ ',
                                theme.colorScheme.error,
                              ),
                            TerminalDirection.system => (
                                '• ',
                                theme.colorScheme.onSurfaceVariant,
                              ),
                          };
                          return Padding(
                            padding: const EdgeInsets.symmetric(vertical: 2),
                            child: SelectableText.rich(
                              TextSpan(
                                style: const TextStyle(
                                  fontFamily: 'monospace',
                                  fontSize: 13.5,
                                  height: 1.4,
                                ),
                                children: [
                                  TextSpan(
                                    text: '${_formatTime(e.timestamp)} ',
                                    style: TextStyle(
                                      color: theme.colorScheme.onSurfaceVariant
                                          .withValues(alpha: 0.7),
                                      fontSize: 11.5,
                                    ),
                                  ),
                                  TextSpan(
                                    text: '$prefix${e.text}',
                                    style: TextStyle(
                                      color: color,
                                      fontWeight: FontWeight.w600,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          );
                        },
                      ),
              ),
            ),
            const SizedBox(height: 8),
            SizedBox(
              height: 40,
              child: ListView.separated(
                padding: const EdgeInsets.symmetric(horizontal: 16),
                scrollDirection: Axis.horizontal,
                itemCount: _quickCommands.length,
                separatorBuilder: (_, _) => const SizedBox(width: 6),
                itemBuilder: (context, index) {
                  final cmd = _quickCommands[index];
                  return ActionChip(
                    label: Text(
                      cmd,
                      style: const TextStyle(
                        fontFamily: 'monospace',
                        fontWeight: FontWeight.w700,
                        fontSize: 12.5,
                      ),
                    ),
                    onPressed: () => _send(cmd),
                  );
                },
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
              child: Row(
                children: [
                  Expanded(
                    child: TextField(
                      controller: _inputCtrl,
                      textInputAction: TextInputAction.send,
                      onSubmitted: (_) => _send(),
                      style: const TextStyle(fontFamily: 'monospace'),
                      decoration: InputDecoration(
                        hintText: 'Type a command (e.g. LAMP:1)',
                        isDense: true,
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(14),
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  FilledButton.icon(
                    onPressed: () => _send(),
                    icon: const Icon(Icons.send_rounded, size: 18),
                    label: const Text('Send'),
                  ),
                ],
              ),
            ),
          ],
        );
      },
    );
  }

  HomeControlController get controller => widget.controller;
}
