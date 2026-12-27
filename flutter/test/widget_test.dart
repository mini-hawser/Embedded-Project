import 'package:embedded_app/main.dart';
import 'package:embedded_app/models/protocol.dart';
import 'package:embedded_app/services/home_control_controller.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('Home Control simulator flow satisfies R1-R6', (
    WidgetTester tester,
  ) async {
    final controller = HomeControlController();
    addTearDown(controller.dispose);

    await tester.pumpWidget(HomeControlApp(controller: controller));
    expect(find.text('Home Control'), findsOneWidget);
    expect(find.text('Connect HC-05'), findsOneWidget);

    // Connect using built-in TM4C123 simulator
    await controller.connectSimulator();
    await tester.pump(const Duration(milliseconds: 300));
    await tester.pump(const Duration(milliseconds: 300));

    expect(controller.isConnected, isTrue);
    expect(controller.doorState, DoorState.closed);
    expect(controller.temperatureC, 24.5);
    expect(find.text('24.5°'), findsOneWidget);
    expect(find.text('CLOSED'), findsWidgets);

    // R1: Toggle Lamp via controller (sends LAMP:1 -> receives ACK:LAMP:1)
    await controller.toggleLamp();
    await tester.pump(const Duration(milliseconds: 50));
    expect(controller.lampOn, isTrue);

    // R2: Toggle Plug via controller (sends PLUG:1 -> receives ACK:PLUG:1)
    await controller.togglePlug();
    await tester.pump(const Duration(milliseconds: 50));
    expect(controller.plugOn, isTrue);

    // R3 & R6: Simulate door opening -> status updates & timestamped log added
    controller.simulator.setSimDoorOpen(true);
    await tester.pump(const Duration(milliseconds: 50));
    expect(controller.doorState, DoorState.open);
    expect(controller.doorLog.length, 2);
    expect(controller.doorLog.first.state, DoorState.open);

    // R5: Lower temperature limit below 24.5°C -> ALARM:1 banner appears
    controller.setDraftLimit(22);
    await controller.applyLimit();
    await tester.pump(const Duration(milliseconds: 50));
    expect(controller.limitC, 22);
    expect(controller.alarmActive, isTrue);
    expect(find.text('Temperature above limit!'), findsOneWidget);

    // Terminal tab: send unknown command -> board replies ERR:PING
    await tester.tap(find.text('Terminal'));
    await tester.pumpAndSettle();
    await controller.sendCommandLine('PING');
    await tester.pump(const Duration(milliseconds: 50));
    expect(find.textContaining('ERR:PING'), findsOneWidget);

    // Disconnect cleanly before test finishes
    await controller.disconnect();
    await tester.pump();
  });
}
