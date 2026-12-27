import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

import '../models/protocol.dart';
import 'board_transport.dart';

/// Android Bluetooth Classic (SPP) bridge talking to `MainActivity.kt`.
class AndroidBluetoothTransport implements BoardTransport {
  static const MethodChannel _method =
      MethodChannel('com.example.embedded_app/bluetooth');
  static const EventChannel _events =
      EventChannel('com.example.embedded_app/bluetooth_events');

  final StreamController<String> _incomingCtrl =
      StreamController<String>.broadcast();
  final StreamController<TransportStateEvent> _stateCtrl =
      StreamController<TransportStateEvent>.broadcast();
  final StreamController<BluetoothDeviceInfo> _discoveredCtrl =
      StreamController<BluetoothDeviceInfo>.broadcast();
  final StreamController<bool> _discoveryStateCtrl =
      StreamController<bool>.broadcast();

  StreamSubscription<dynamic>? _eventSub;

  AndroidBluetoothTransport() {
    if (_isAndroid) {
      _eventSub = _events.receiveBroadcastStream().listen(
        _handleNativeEvent,
        onError: (Object error) {
          _stateCtrl.add(
            TransportStateEvent(
              status: ConnectionStatus.disconnected,
              error: error.toString(),
            ),
          );
        },
      );
    }
  }

  bool get _isAndroid =>
      !kIsWeb && defaultTargetPlatform == TargetPlatform.android;

  void _handleNativeEvent(dynamic raw) {
    if (raw is! Map) return;
    final type = raw['type'] as String?;
    switch (type) {
      case 'data':
        final data = raw['data'] as String?;
        if (data != null && data.isNotEmpty) {
          _incomingCtrl.add(data);
        }
        break;
      case 'state':
        final stateName = raw['state'] as String?;
        final status = switch (stateName) {
          'connected' => ConnectionStatus.connected,
          'connecting' => ConnectionStatus.connecting,
          _ => ConnectionStatus.disconnected,
        };
        _stateCtrl.add(
          TransportStateEvent(
            status: status,
            deviceName: raw['deviceName'] as String?,
            deviceAddress: raw['deviceAddress'] as String?,
            error: raw['error'] as String?,
          ),
        );
        break;
      case 'discovered':
        _discoveredCtrl.add(BluetoothDeviceInfo.fromMap(raw));
        break;
      case 'discoveryFinished':
        _discoveryStateCtrl.add(false);
        break;
    }
  }

  @override
  Stream<String> get incomingChunks => _incomingCtrl.stream;

  @override
  Stream<TransportStateEvent> get connectionEvents => _stateCtrl.stream;

  @override
  Stream<BluetoothDeviceInfo> get discoveredDevices => _discoveredCtrl.stream;

  @override
  Stream<bool> get discoveryState => _discoveryStateCtrl.stream;

  @override
  Future<bool> isBluetoothAvailable() async {
    if (!_isAndroid) return false;
    try {
      return await _method.invokeMethod<bool>('isAvailable') ?? false;
    } on MissingPluginException {
      return false;
    }
  }

  @override
  Future<bool> isBluetoothEnabled() async {
    if (!_isAndroid) return false;
    return await _method.invokeMethod<bool>('isEnabled') ?? false;
  }

  @override
  Future<bool> requestPermissions({bool forScan = false}) async {
    if (!_isAndroid) return false;
    return await _method.invokeMethod<bool>(
          'requestPermissions',
          {'forScan': forScan},
        ) ??
        false;
  }

  @override
  Future<bool> requestEnableBluetooth() async {
    if (!_isAndroid) return false;
    return await _method.invokeMethod<bool>('requestEnable') ?? false;
  }

  @override
  Future<List<BluetoothDeviceInfo>> getPairedDevices() async {
    if (!_isAndroid) return const [];
    final raw = await _method.invokeMethod<List<dynamic>>('getPairedDevices');
    if (raw == null) return const [];
    return raw
        .whereType<Map<dynamic, dynamic>>()
        .map(BluetoothDeviceInfo.fromMap)
        .toList();
  }

  @override
  Future<bool> startDiscovery() async {
    if (!_isAndroid) return false;
    final started = await _method.invokeMethod<bool>('startDiscovery') ?? false;
    _discoveryStateCtrl.add(started);
    return started;
  }

  @override
  Future<void> stopDiscovery() async {
    if (!_isAndroid) return;
    await _method.invokeMethod<void>('stopDiscovery');
    _discoveryStateCtrl.add(false);
  }

  @override
  Future<void> connect(String address) async {
    if (!_isAndroid) {
      throw UnsupportedError('Bluetooth Classic is only supported on Android');
    }
    await _method.invokeMethod<void>('connect', {'address': address});
  }

  @override
  Future<void> disconnect() async {
    if (!_isAndroid) return;
    await _method.invokeMethod<void>('disconnect');
  }

  @override
  Future<void> sendRaw(String data) async {
    if (!_isAndroid) return;
    await _method.invokeMethod<void>('write', {'data': data});
  }

  @override
  void dispose() {
    _eventSub?.cancel();
    _incomingCtrl.close();
    _stateCtrl.close();
    _discoveredCtrl.close();
    _discoveryStateCtrl.close();
  }
}
