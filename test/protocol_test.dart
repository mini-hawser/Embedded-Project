import 'package:embedded_app/models/protocol.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('ProtocolCommands', () {
    test('formats commands according to CSE322 spec', () {
      expect(ProtocolCommands.lamp(true), 'LAMP:1');
      expect(ProtocolCommands.lamp(false), 'LAMP:0');
      expect(ProtocolCommands.plug(true), 'PLUG:1');
      expect(ProtocolCommands.plug(false), 'PLUG:0');
      expect(ProtocolCommands.limit(30), 'LIMIT:30');
      expect(ProtocolCommands.limit(-5), 'LIMIT:-5');
      expect(ProtocolCommands.status, 'STATUS?');
    });
  });

  group('ProtocolParser', () {
    test('parses positive and negative TEMP lines', () {
      final pos = ProtocolParser.parseLine('TEMP:27.5');
      expect(pos, isA<TempReadingEvent>());
      expect((pos as TempReadingEvent).celsius, 27.5);

      final neg = ProtocolParser.parseLine('TEMP:-1.2');
      expect(neg, isA<TempReadingEvent>());
      expect((neg as TempReadingEvent).celsius, -1.2);
    });

    test('parses DOOR lines', () {
      final open = ProtocolParser.parseLine('DOOR:OPEN');
      expect(open, isA<DoorStatusEvent>());
      expect((open as DoorStatusEvent).state, DoorState.open);

      final closed = ProtocolParser.parseLine('DOOR:CLOSED');
      expect(closed, isA<DoorStatusEvent>());
      expect((closed as DoorStatusEvent).state, DoorState.closed);
    });

    test('parses ALARM lines', () {
      final on = ProtocolParser.parseLine('ALARM:1');
      expect(on, isA<AlarmEvent>());
      expect((on as AlarmEvent).active, isTrue);

      final off = ProtocolParser.parseLine('ALARM:0');
      expect(off, isA<AlarmEvent>());
      expect((off as AlarmEvent).active, isFalse);
    });

    test('parses LAMP and PLUG ACK and STATUS replies', () {
      final lampAck = ProtocolParser.parseLine('ACK:LAMP:1') as LampStateEvent;
      expect(lampAck.on, isTrue);
      expect(lampAck.isAck, isTrue);

      final lampStatus = ProtocolParser.parseLine('LAMP:0') as LampStateEvent;
      expect(lampStatus.on, isFalse);
      expect(lampStatus.isAck, isFalse);

      final plugAck = ProtocolParser.parseLine('ACK:PLUG:1') as PlugStateEvent;
      expect(plugAck.on, isTrue);
      expect(plugAck.isAck, isTrue);

      final plugStatus = ProtocolParser.parseLine('PLUG:0') as PlugStateEvent;
      expect(plugStatus.on, isFalse);
      expect(plugStatus.isAck, isFalse);
    });

    test('parses ACK:LIMIT and ERR lines', () {
      final limit = ProtocolParser.parseLine('ACK:LIMIT:25') as LimitAckEvent;
      expect(limit.limitC, 25);

      final negLimit =
          ProtocolParser.parseLine('ACK:LIMIT:-5') as LimitAckEvent;
      expect(negLimit.limitC, -5);

      final err = ProtocolParser.parseLine('ERR:PING') as BoardErrorEvent;
      expect(err.raw, 'ERR:PING');
    });

    test('flags non-printable garbled data', () {
      final garbled = ProtocolParser.parseLine('ÿàøþ');
      expect(garbled, isA<UnknownLineEvent>());
      expect((garbled as UnknownLineEvent).isGarbled, isTrue);
    });
  });
}
