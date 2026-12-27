import 'dart:async';

import 'package:flutter/foundation.dart';

import '../models/protocol.dart';
import 'android_bluetooth_transport.dart';
import 'board_transport.dart';
import 'simulator_transport.dart';

/// Holds all Home Control state and manages Bluetooth / Simulator communication.
class HomeControlController extends ChangeNotifier {
  HomeControlController({
    BoardTransport? bluetoothTransport,
    SimulatorTransport? simulatorTransport,
  })  : _bluetooth = bluetoothTransport ?? AndroidBluetoothTransport(),
        _simulator = simulatorTransport ?? SimulatorTransport() {
    _bindTransport(_bluetooth, isSim: false);
    _bindTransport(_simulator, isSim: true);
    _freshnessTimer = Timer.periodic(
      const Duration(seconds: 1),
      (_) {
        if (_lastTempReceivedAt != null) {
          notifyListeners();
        }
      },
    );
  }

  static const int _maxTerminalEntries = 300;
  static const int _maxDoorLogEntries = 100;
  static const Duration _ackTimeout = Duration(seconds: 3);

  final BoardTransport _bluetooth;
  final SimulatorTransport _simulator;

  final List<StreamSubscription<dynamic>> _subs = [];
  Timer? _freshnessTimer;
  Timer? _partialGarbageTimer;
  Timer? _lampAckTimer;
  Timer? _plugAckTimer;

  ConnectionStatus _connectionStatus = ConnectionStatus.disconnected;
  String? _connectedDeviceName;
  String? _connectedDeviceAddress;
  String? _lastError;
  bool _isSimulatorMode = false;

  bool _lampOn = false;
  bool _lampPending = false;
  bool _plugOn = false;
  bool _plugPending = false;

  DoorState _doorState = DoorState.unknown;
  double? _temperatureC;
  DateTime? _lastTempReceivedAt;
  bool _alarmActive = false;

  int _limitC = 30;
  int _draftLimitC = 30;
  bool _limitPending = false;

  bool _useCrlf = false;
  String _rxBuffer = '';

  final List<DoorLogEntry> _doorLog = [];
  final List<TerminalEntry> _terminalEntries = [];
  final List<BluetoothDeviceInfo> _pairedDevices = [];
  final List<BluetoothDeviceInfo> _discoveredDevices = [];
  bool _isDiscovering = false;

  // Getters
  ConnectionStatus get connectionStatus => _connectionStatus;
  bool get isConnected => _connectionStatus == ConnectionStatus.connected;
  bool get isConnecting => _connectionStatus == ConnectionStatus.connecting;
  String? get connectedDeviceName => _connectedDeviceName;
  String? get connectedDeviceAddress => _connectedDeviceAddress;
  String? get lastError => _lastError;
  bool get isSimulatorMode => _isSimulatorMode;
  SimulatorTransport get simulator => _simulator;

  bool get lampOn => _lampOn;
  bool get lampPending => _lampPending;
  bool get plugOn => _plugOn;
  bool get plugPending => _plugPending;

  DoorState get doorState => _doorState;
  double? get temperatureC => _temperatureC;
  DateTime? get lastTempReceivedAt => _lastTempReceivedAt;
  bool get alarmActive => _alarmActive;

  int get limitC => _limitC;
  int get draftLimitC => _draftLimitC;
  bool get limitPending => _limitPending;

  bool get useCrlf => _useCrlf;
  List<DoorLogEntry> get doorLog => List.unmodifiable(_doorLog);
  List<TerminalEntry> get terminalEntries => List.unmodifiable(_terminalEntries);
  List<BluetoothDeviceInfo> get pairedDevices => List.unmodifiable(_pairedDevices);
  List<BluetoothDeviceInfo> get discoveredDevices =>
      List.unmodifiable(_discoveredDevices);
  bool get isDiscovering => _isDiscovering;

  BoardTransport get _activeTransport =>
      _isSimulatorMode ? _simulator : _bluetooth;

  String get temperatureAgeLabel {
    final last = _lastTempReceivedAt;
    if (last == null) return 'never';
    final seconds = DateTime.now().difference(last).inSeconds;
    if (seconds <= 1) return 'just now';
    return '$seconds s ago';
  }

  void _bindTransport(BoardTransport transport, {required bool isSim}) {
    _subs.add(
      transport.connectionEvents.listen((event) {
        if (isSim != _isSimulatorMode &&
            event.status != ConnectionStatus.disconnected) {
          return;
        }
        _handleTransportState(event, fromSimulator: isSim);
      }),
    );

    _subs.add(
      transport.incomingChunks.listen((chunk) {
        if (isSim != _isSimulatorMode) return;
        _handleIncomingChunk(chunk);
      }),
    );

    if (!isSim) {
      _subs.add(
        transport.discoveredDevices.listen((device) {
          final exists = _discoveredDevices.any(
            (d) => d.address == device.address,
          );
          if (!exists) {
            _discoveredDevices.add(device);
            notifyListeners();
          }
        }),
      );
      _subs.add(
        transport.discoveryState.listen((discovering) {
          _isDiscovering = discovering;
          notifyListeners();
        }),
      );
    }
  }

  void _handleTransportState(
    TransportStateEvent event, {
    required bool fromSimulator,
  }) {
    if (fromSimulator != _isSimulatorMode) return;

    _connectionStatus = event.status;
    _lastError = event.error;

    if (event.status == ConnectionStatus.connected) {
      _connectedDeviceName = event.deviceName ?? _connectedDeviceName;
      _connectedDeviceAddress = event.deviceAddress ?? _connectedDeviceAddress;
      _appendTerminal(
        TerminalDirection.system,
        'Connected to ${_connectedDeviceName ?? _connectedDeviceAddress ?? 'device'}',
      );
      // Sync all 5 board values immediately on connect, matching the lab deck.
      Future<void>.delayed(const Duration(milliseconds: 250), () {
        if (isConnected) {
          sendStatusQuery();
        }
      });
    } else if (event.status == ConnectionStatus.disconnected) {
      _lampPending = false;
      _plugPending = false;
      _limitPending = false;
      _lampAckTimer?.cancel();
      _plugAckTimer?.cancel();
      _partialGarbageTimer?.cancel();
      _rxBuffer = '';
      if (event.error != null && event.error!.isNotEmpty) {
        _appendTerminal(TerminalDirection.error, 'Disconnected: ${event.error}');
      } else {
        _appendTerminal(TerminalDirection.system, 'Disconnected');
      }
    }
    notifyListeners();
  }

  void _handleIncomingChunk(String chunk) {
    _partialGarbageTimer?.cancel();
    _rxBuffer += chunk;

    while (true) {
      final nl = _rxBuffer.indexOf('\n');
      if (nl < 0) break;
      final line = _rxBuffer.substring(0, nl).replaceAll('\r', '');
      _rxBuffer = _rxBuffer.substring(nl + 1);
      if (line.isNotEmpty) {
        _handleIncomingLine(line);
      }
    }

    // Flush partial non-newline data (e.g. baud-rate mismatch garbage) after 400 ms.
    if (_rxBuffer.isNotEmpty) {
      _partialGarbageTimer = Timer(const Duration(milliseconds: 400), () {
        if (_rxBuffer.isNotEmpty) {
          final leftover = _rxBuffer.replaceAll('\r', '');
          _rxBuffer = '';
          if (leftover.isNotEmpty) {
            _appendTerminal(TerminalDirection.error, leftover);
            notifyListeners();
          }
        }
      });
    }
  }

  void _handleIncomingLine(String line) {
    final event = ProtocolParser.parseLine(line);
    final dir = (event is UnknownLineEvent && event.isGarbled) ||
            event is BoardErrorEvent
        ? TerminalDirection.error
        : TerminalDirection.incoming;
    _appendTerminal(dir, line);

    switch (event) {
      case TempReadingEvent(:final celsius):
        _temperatureC = celsius;
        _lastTempReceivedAt = DateTime.now();
      case DoorStatusEvent(:final state):
        if (_doorState != state || _doorLog.isEmpty) {
          _doorLog.insert(
            0,
            DoorLogEntry(timestamp: DateTime.now(), state: state),
          );
          if (_doorLog.length > _maxDoorLogEntries) {
            _doorLog.removeLast();
          }
        }
        _doorState = state;
      case AlarmEvent(:final active):
        _alarmActive = active;
      case LampStateEvent(:final on):
        _lampOn = on;
        _lampPending = false;
        _lampAckTimer?.cancel();
      case PlugStateEvent(:final on):
        _plugOn = on;
        _plugPending = false;
        _plugAckTimer?.cancel();
      case LimitAckEvent(:final limitC):
        _limitC = limitC;
        _draftLimitC = limitC;
        _limitPending = false;
      case BoardErrorEvent(:final raw):
        _lastError = raw;
      case UnknownLineEvent():
        break;
    }
    notifyListeners();
  }

  void _appendTerminal(TerminalDirection direction, String text) {
    _terminalEntries.add(
      TerminalEntry(
        timestamp: DateTime.now(),
        direction: direction,
        text: text,
      ),
    );
    if (_terminalEntries.length > _maxTerminalEntries) {
      _terminalEntries.removeAt(0);
    }
  }

  Future<bool> isBluetoothAvailable() => _bluetooth.isBluetoothAvailable();

  Future<List<BluetoothDeviceInfo>> refreshPairedDevices() async {
    _lastError = null;
    final available = await _bluetooth.isBluetoothAvailable();
    if (!available) {
      _pairedDevices.clear();
      notifyListeners();
      return const [];
    }

    final granted = await _bluetooth.requestPermissions(forScan: false);
    if (!granted) {
      _lastError = 'Bluetooth permission is required to list paired devices.';
      notifyListeners();
      return const [];
    }

    final enabled = await _bluetooth.isBluetoothEnabled();
    if (!enabled) {
      final turnedOn = await _bluetooth.requestEnableBluetooth();
      if (!turnedOn) {
        _lastError = 'Bluetooth is turned off.';
        notifyListeners();
        return const [];
      }
    }

    final devices = await _bluetooth.getPairedDevices();
    _pairedDevices
      ..clear()
      ..addAll(devices);
    notifyListeners();
    return pairedDevices;
  }

  Future<bool> startScan() async {
    _lastError = null;
    _discoveredDevices.clear();
    notifyListeners();

    final available = await _bluetooth.isBluetoothAvailable();
    if (!available) {
      _lastError = 'Bluetooth hardware is not available on this platform.';
      notifyListeners();
      return false;
    }

    final granted = await _bluetooth.requestPermissions(forScan: true);
    if (!granted) {
      _lastError = 'Bluetooth scan permission is required.';
      notifyListeners();
      return false;
    }

    final enabled = await _bluetooth.isBluetoothEnabled();
    if (!enabled) {
      final turnedOn = await _bluetooth.requestEnableBluetooth();
      if (!turnedOn) {
        _lastError = 'Please turn on Bluetooth to scan.';
        notifyListeners();
        return false;
      }
    }

    _isDiscovering = await _bluetooth.startDiscovery();
    notifyListeners();
    return _isDiscovering;
  }

  Future<void> stopScan() async {
    await _bluetooth.stopDiscovery();
    _isDiscovering = false;
    notifyListeners();
  }

  Future<void> connectToDevice(BluetoothDeviceInfo device) async {
    await disconnect();
    _lastError = null;
    _isSimulatorMode = device.isSimulator;
    _connectedDeviceName = device.name;
    _connectedDeviceAddress = device.address;
    _connectionStatus = ConnectionStatus.connecting;
    notifyListeners();

    try {
      await _activeTransport.connect(device.address);
    } catch (e) {
      _connectionStatus = ConnectionStatus.disconnected;
      _lastError = e.toString();
      _appendTerminal(TerminalDirection.error, 'Connect failed: $e');
      notifyListeners();
    }
  }

  Future<void> connectSimulator() =>
      connectToDevice(SimulatorTransport.deviceInfo);

  Future<void> disconnect() async {
    await _bluetooth.stopDiscovery();
    if (_isSimulatorMode) {
      await _simulator.disconnect();
    } else {
      await _bluetooth.disconnect();
    }
    _connectionStatus = ConnectionStatus.disconnected;
    _lampPending = false;
    _plugPending = false;
    _limitPending = false;
    notifyListeners();
  }

  Future<bool> sendCommandLine(String command) async {
    final trimmed = command.trim();
    if (trimmed.isEmpty || !isConnected) return false;

    final ending = _useCrlf ? '\r\n' : '\n';
    _appendTerminal(TerminalDirection.outgoing, trimmed);
    notifyListeners();

    try {
      await _activeTransport.sendRaw('$trimmed$ending');
      return true;
    } catch (e) {
      _lastError = e.toString();
      _appendTerminal(TerminalDirection.error, 'Send failed: $e');
      notifyListeners();
      return false;
    }
  }

  Future<void> toggleLamp() async {
    if (!isConnected || _lampPending) return;
    final target = !_lampOn;
    _lampPending = true;
    _lampAckTimer?.cancel();
    _lampAckTimer = Timer(_ackTimeout, () {
      if (_lampPending) {
        _lampPending = false;
        _lastError = 'No ACK received for LAMP command.';
        notifyListeners();
      }
    });
    notifyListeners();
    final sent = await sendCommandLine(ProtocolCommands.lamp(target));
    if (!sent) {
      _lampPending = false;
      _lampAckTimer?.cancel();
      notifyListeners();
    }
  }

  Future<void> togglePlug() async {
    if (!isConnected || _plugPending) return;
    final target = !_plugOn;
    _plugPending = true;
    _plugAckTimer?.cancel();
    _plugAckTimer = Timer(_ackTimeout, () {
      if (_plugPending) {
        _plugPending = false;
        _lastError = 'No ACK received for PLUG command.';
        notifyListeners();
      }
    });
    notifyListeners();
    final sent = await sendCommandLine(ProtocolCommands.plug(target));
    if (!sent) {
      _plugPending = false;
      _plugAckTimer?.cancel();
      notifyListeners();
    }
  }

  void incrementDraftLimit() {
    if (_draftLimitC < 999) {
      _draftLimitC++;
      notifyListeners();
    }
  }

  void decrementDraftLimit() {
    if (_draftLimitC > -99) {
      _draftLimitC--;
      notifyListeners();
    }
  }

  void setDraftLimit(int value) {
    _draftLimitC = value.clamp(-99, 999);
    notifyListeners();
  }

  Future<void> applyLimit() async {
    if (!isConnected) return;
    _limitPending = true;
    notifyListeners();
    final sent = await sendCommandLine(ProtocolCommands.limit(_draftLimitC));
    if (!sent) {
      _limitPending = false;
      notifyListeners();
    }
  }

  Future<void> sendStatusQuery() => sendCommandLine(ProtocolCommands.status);

  void toggleCrlf() {
    _useCrlf = !_useCrlf;
    notifyListeners();
  }

  void clearDoorLog() {
    _doorLog.clear();
    notifyListeners();
  }

  void clearTerminal() {
    _terminalEntries.clear();
    notifyListeners();
  }

  void clearError() {
    _lastError = null;
    notifyListeners();
  }

  @override
  void dispose() {
    _freshnessTimer?.cancel();
    _partialGarbageTimer?.cancel();
    _lampAckTimer?.cancel();
    _plugAckTimer?.cancel();
    for (final sub in _subs) {
      sub.cancel();
    }
    _bluetooth.dispose();
    _simulator.dispose();
    super.dispose();
  }
}
