import '../models/protocol.dart';

/// Represents a Bluetooth Classic device (paired or discovered) or the built-in simulator.
class BluetoothDeviceInfo {
  const BluetoothDeviceInfo({
    required this.name,
    required this.address,
    this.bonded = false,
    this.isSimulator = false,
  });

  final String name;
  final String address;
  final bool bonded;
  final bool isSimulator;

  factory BluetoothDeviceInfo.fromMap(Map<dynamic, dynamic> map) {
    return BluetoothDeviceInfo(
      name: (map['name'] as String?) ?? 'Unknown Device',
      address: (map['address'] as String?) ?? '',
      bonded: (map['bonded'] as bool?) ?? false,
    );
  }
}

/// Connection state notification emitted by a [BoardTransport].
class TransportStateEvent {
  const TransportStateEvent({
    required this.status,
    this.deviceName,
    this.deviceAddress,
    this.error,
  });

  final ConnectionStatus status;
  final String? deviceName;
  final String? deviceAddress;
  final String? error;
}

/// Abstraction over Android Bluetooth Classic SPP and the built-in firmware simulator.
abstract class BoardTransport {
  Stream<String> get incomingChunks;
  Stream<TransportStateEvent> get connectionEvents;
  Stream<BluetoothDeviceInfo> get discoveredDevices;
  Stream<bool> get discoveryState;

  Future<bool> isBluetoothAvailable();
  Future<bool> isBluetoothEnabled();
  Future<bool> requestPermissions({bool forScan = false});
  Future<bool> requestEnableBluetooth();
  Future<List<BluetoothDeviceInfo>> getPairedDevices();
  Future<bool> startDiscovery();
  Future<void> stopDiscovery();
  Future<void> connect(String address);
  Future<void> disconnect();
  Future<void> sendRaw(String data);
  void dispose();
}
