/// Door state reported by the TM4C123 reed switch on PA4.
enum DoorState { unknown, open, closed }

/// Connection lifecycle for the HC-05 / simulator link.
enum ConnectionStatus { disconnected, connecting, connected }

/// Direction/kind of a line in the Bluetooth terminal monitor.
enum TerminalDirection { outgoing, incoming, error, system }

/// A timestamped door state event recorded by the phone clock (Requirement R6).
class DoorLogEntry {
  const DoorLogEntry({
    required this.timestamp,
    required this.state,
  });

  final DateTime timestamp;
  final DoorState state;
}

/// One line displayed in the Terminal tab.
class TerminalEntry {
  const TerminalEntry({
    required this.timestamp,
    required this.direction,
    required this.text,
  });

  final DateTime timestamp;
  final TerminalDirection direction;
  final String text;
}

/// Commands the mobile app sends to the TM4C123 over HC-05.
abstract final class ProtocolCommands {
  static String lamp(bool on) => 'LAMP:${on ? 1 : 0}';
  static String plug(bool on) => 'PLUG:${on ? 1 : 0}';
  static String limit(int celsius) => 'LIMIT:$celsius';
  static const String status = 'STATUS?';
}

/// Parsed event from one newline-terminated ASCII line sent by the TM4C123.
sealed class BoardEvent {
  const BoardEvent();
}

class TempReadingEvent extends BoardEvent {
  const TempReadingEvent(this.celsius);
  final double celsius;
}

class DoorStatusEvent extends BoardEvent {
  const DoorStatusEvent(this.state);
  final DoorState state;
}

class AlarmEvent extends BoardEvent {
  const AlarmEvent(this.active);
  final bool active;
}

class LampStateEvent extends BoardEvent {
  const LampStateEvent(this.on, {required this.isAck});
  final bool on;
  final bool isAck;
}

class PlugStateEvent extends BoardEvent {
  const PlugStateEvent(this.on, {required this.isAck});
  final bool on;
  final bool isAck;
}

class LimitAckEvent extends BoardEvent {
  const LimitAckEvent(this.limitC);
  final int limitC;
}

class BoardErrorEvent extends BoardEvent {
  const BoardErrorEvent(this.raw);
  final String raw;
}

class UnknownLineEvent extends BoardEvent {
  const UnknownLineEvent(this.raw, {this.isGarbled = false});
  final String raw;
  final bool isGarbled;
}

/// Parses ASCII protocol lines sent by `app.c` on the TM4C123.
abstract final class ProtocolParser {
  static final RegExp _tempRegex = RegExp(r'^TEMP:(-?\d+\.\d)$');
  static final RegExp _limitAckRegex = RegExp(r'^ACK:LIMIT:(-?\d+)$');
  static final RegExp _nonPrintableAscii = RegExp(r'[^\x20-\x7E]');

  static bool hasGarbledChars(String text) => _nonPrintableAscii.hasMatch(text);

  static BoardEvent parseLine(String rawLine) {
    final line = rawLine.trimRight();
    if (hasGarbledChars(line)) {
      return UnknownLineEvent(line, isGarbled: true);
    }

    final tempMatch = _tempRegex.firstMatch(line);
    if (tempMatch != null) {
      final value = double.tryParse(tempMatch.group(1)!);
      if (value != null) {
        return TempReadingEvent(value);
      }
    }

    if (line == 'DOOR:OPEN') {
      return const DoorStatusEvent(DoorState.open);
    }
    if (line == 'DOOR:CLOSED') {
      return const DoorStatusEvent(DoorState.closed);
    }

    if (line == 'ALARM:1') {
      return const AlarmEvent(true);
    }
    if (line == 'ALARM:0') {
      return const AlarmEvent(false);
    }

    if (line == 'ACK:LAMP:1') {
      return const LampStateEvent(true, isAck: true);
    }
    if (line == 'ACK:LAMP:0') {
      return const LampStateEvent(false, isAck: true);
    }
    if (line == 'LAMP:1') {
      return const LampStateEvent(true, isAck: false);
    }
    if (line == 'LAMP:0') {
      return const LampStateEvent(false, isAck: false);
    }

    if (line == 'ACK:PLUG:1') {
      return const PlugStateEvent(true, isAck: true);
    }
    if (line == 'ACK:PLUG:0') {
      return const PlugStateEvent(false, isAck: true);
    }
    if (line == 'PLUG:1') {
      return const PlugStateEvent(true, isAck: false);
    }
    if (line == 'PLUG:0') {
      return const PlugStateEvent(false, isAck: false);
    }

    final limitMatch = _limitAckRegex.firstMatch(line);
    if (limitMatch != null) {
      final value = int.tryParse(limitMatch.group(1)!);
      if (value != null) {
        return LimitAckEvent(value);
      }
    }

    if (line.startsWith('ERR:')) {
      return BoardErrorEvent(line);
    }

    return UnknownLineEvent(line);
  }
}
