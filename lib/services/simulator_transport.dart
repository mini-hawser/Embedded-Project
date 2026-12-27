import 'dart:async';

import '../models/protocol.dart';
import 'board_transport.dart';

/// Built-in software twin of the TM4C123 firmware (`app.c` + `protocol.c`).
/// Lets the user verify all 6 requirements (R1-R6) without physical hardware.
class SimulatorTransport implements BoardTransport {
  static const String simulatorAddress = 'SIMULATOR:TM4C123';
  static const BluetoothDeviceInfo deviceInfo = BluetoothDeviceInfo(
    name: 'TM4C123 Simulator (HC-05)',
    address: simulatorAddress,
    bonded: true,
    isSimulator: true,
  );

  final StreamController<String> _incomingCtrl =
      StreamController<String>.broadcast();
  final StreamController<TransportStateEvent> _stateCtrl =
      StreamController<TransportStateEvent>.broadcast();
  final StreamController<BluetoothDeviceInfo> _discoveredCtrl =
      StreamController<BluetoothDeviceInfo>.broadcast();
  final StreamController<bool> _discoveryStateCtrl =
      StreamController<bool>.broadcast();

  Timer? _tickTimer;
  String _rxBuffer = '';

  bool _connected = false;
  bool _lampOn = false;
  bool _plugOn = false;
  bool _doorOpen = false;
  int _limitC = 30;
  int _tempTenths = 245;
  int _targetTempTenths = 245;
  bool _alarmOn = false;

  bool get simLampOn => _lampOn;
  bool get simPlugOn => _plugOn;
  bool get simDoorOpen => _doorOpen;
  double get simTargetTemp => _targetTempTenths / 10.0;

  @override
  Stream<String> get incomingChunks => _incomingCtrl.stream;

  @override
  Stream<TransportStateEvent> get connectionEvents => _stateCtrl.stream;

  @override
  Stream<BluetoothDeviceInfo> get discoveredDevices => _discoveredCtrl.stream;

  @override
  Stream<bool> get discoveryState => _discoveryStateCtrl.stream;

  @override
  Future<bool> isBluetoothAvailable() async => true;

  @override
  Future<bool> isBluetoothEnabled() async => true;

  @override
  Future<bool> requestPermissions({bool forScan = false}) async => true;

  @override
  Future<bool> requestEnableBluetooth() async => true;

  @override
  Future<List<BluetoothDeviceInfo>> getPairedDevices() async => [deviceInfo];

  @override
  Future<bool> startDiscovery() async => false;

  @override
  Future<void> stopDiscovery() async {}

  @override
  Future<void> connect(String address) async {
    _stateCtrl.add(
      const TransportStateEvent(
        status: ConnectionStatus.connecting,
        deviceName: 'TM4C123 Simulator (HC-05)',
        deviceAddress: simulatorAddress,
      ),
    );
    await Future<void>.delayed(const Duration(milliseconds: 220));
    _connected = true;
    _rxBuffer = '';
    _stateCtrl.add(
      const TransportStateEvent(
        status: ConnectionStatus.connected,
        deviceName: 'TM4C123 Simulator (HC-05)',
        deviceAddress: simulatorAddress,
      ),
    );

    _sendLine(_doorOpen ? 'DOOR:OPEN' : 'DOOR:CLOSED');
    _tickTimer?.cancel();
    _tickTimer = Timer.periodic(const Duration(seconds: 1), (_) {
      if (!_connected) return;
      _stepTemperature();
    });
  }

  @override
  Future<void> disconnect() async {
    _tickTimer?.cancel();
    _tickTimer = null;
    if (_connected) {
      _connected = false;
      _stateCtrl.add(
        const TransportStateEvent(status: ConnectionStatus.disconnected),
      );
    }
  }

  @override
  Future<void> sendRaw(String data) async {
    if (!_connected) return;
    _rxBuffer += data;
    while (true) {
      final nl = _rxBuffer.indexOf('\n');
      if (nl < 0) break;
      final line = _rxBuffer.substring(0, nl).replaceAll('\r', '');
      _rxBuffer = _rxBuffer.substring(nl + 1);
      _handleCommand(line);
    }
  }

  /// Simulates moving the door magnet away from / near the MC-38 reed switch.
  void setSimDoorOpen(bool open) {
    if (_doorOpen == open) return;
    _doorOpen = open;
    if (_connected) {
      _sendLine(_doorOpen ? 'DOOR:OPEN' : 'DOOR:CLOSED');
    }
  }

  /// Sets the virtual room / finger temperature (in °C) for the LM35.
  void setSimTargetTemp(double celsius) {
    _targetTempTenths = (celsius * 10).round();
    _tempTenths = _targetTempTenths;
    if (_connected) {
      _sendLine('TEMP:${_formatTenths(_tempTenths)}');
      _updateAlarm();
    }
  }

  void _stepTemperature() {
    if (_tempTenths < _targetTempTenths) {
      _tempTenths += ((_targetTempTenths - _tempTenths) / 3).ceil();
    } else if (_tempTenths > _targetTempTenths) {
      _tempTenths -= ((_tempTenths - _targetTempTenths) / 3).ceil();
    }
    _sendLine('TEMP:${_formatTenths(_tempTenths)}');
    _updateAlarm();
  }

  void _updateAlarm() {
    final nextAlarm = _tempTenths > (_limitC * 10);
    if (nextAlarm != _alarmOn) {
      _alarmOn = nextAlarm;
      _sendLine(_alarmOn ? 'ALARM:1' : 'ALARM:0');
    }
  }

  void _handleCommand(String line) {
    if (line.startsWith('LAMP:')) {
      final bit = line.substring(5);
      if (bit == '0' || bit == '1') {
        _lampOn = bit == '1';
        _sendLine('ACK:$line');
        return;
      }
    } else if (line.startsWith('PLUG:')) {
      final bit = line.substring(5);
      if (bit == '0' || bit == '1') {
        _plugOn = bit == '1';
        _sendLine('ACK:$line');
        return;
      }
    } else if (line.startsWith('LIMIT:')) {
      final valStr = line.substring(6);
      if (RegExp(r'^-?\d{1,3}$').hasMatch(valStr)) {
        _limitC = int.parse(valStr);
        _sendLine('ACK:$line');
        _updateAlarm();
        return;
      }
    } else if (line == 'STATUS?') {
      _sendLine(_lampOn ? 'LAMP:1' : 'LAMP:0');
      _sendLine(_plugOn ? 'PLUG:1' : 'PLUG:0');
      _sendLine(_doorOpen ? 'DOOR:OPEN' : 'DOOR:CLOSED');
      _sendLine('TEMP:${_formatTenths(_tempTenths)}');
      _sendLine(_alarmOn ? 'ALARM:1' : 'ALARM:0');
      return;
    }
    _sendLine('ERR:$line');
  }

  String _formatTenths(int tenths) {
    final neg = tenths < 0;
    final abs = tenths.abs();
    return '${neg ? '-' : ''}${abs ~/ 10}.${abs % 10}';
  }

  void _sendLine(String line) {
    if (_connected && !_incomingCtrl.isClosed) {
      _incomingCtrl.add('$line\n');
    }
  }

  @override
  void dispose() {
    _tickTimer?.cancel();
    _incomingCtrl.close();
    _stateCtrl.close();
    _discoveredCtrl.close();
    _discoveryStateCtrl.close();
  }
}
