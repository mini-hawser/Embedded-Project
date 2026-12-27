package com.example.embedded_app

import android.Manifest
import android.annotation.SuppressLint
import android.app.Activity
import android.bluetooth.BluetoothAdapter
import android.bluetooth.BluetoothDevice
import android.bluetooth.BluetoothManager
import android.bluetooth.BluetoothSocket
import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.content.IntentFilter
import android.content.pm.PackageManager
import android.os.Build
import android.os.Handler
import android.os.Looper
import androidx.core.app.ActivityCompat
import androidx.core.content.ContextCompat
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.EventChannel
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import java.io.IOException
import java.io.InputStream
import java.io.OutputStream
import java.util.UUID
import java.util.concurrent.Executors

class MainActivity : FlutterActivity() {
    companion object {
        private const val METHOD_CHANNEL = "com.example.embedded_app/bluetooth"
        private const val EVENT_CHANNEL = "com.example.embedded_app/bluetooth_events"
        private val SPP_UUID: UUID = UUID.fromString("00001101-0000-1000-8000-00805F9B34FB")
        private const val REQ_PERMISSIONS = 2001
        private const val REQ_ENABLE_BT = 2002
    }

    private val mainHandler = Handler(Looper.getMainLooper())
    private val ioExecutor = Executors.newSingleThreadExecutor()
    private val writeExecutor = Executors.newSingleThreadExecutor()

    private var eventSink: EventChannel.EventSink? = null
    private var pendingPermissionResult: MethodChannel.Result? = null
    private var pendingEnableResult: MethodChannel.Result? = null

    @Volatile
    private var socket: BluetoothSocket? = null
    @Volatile
    private var inputStream: InputStream? = null
    @Volatile
    private var outputStream: OutputStream? = null
    @Volatile
    private var manualDisconnect = false

    private var discoveryRegistered = false

    private val bluetoothAdapter: BluetoothAdapter?
        get() {
            val manager = getSystemService(Context.BLUETOOTH_SERVICE) as? BluetoothManager
            return manager?.adapter
        }

    private val discoveryReceiver = object : BroadcastReceiver() {
        @SuppressLint("MissingPermission")
        override fun onReceive(context: Context?, intent: Intent?) {
            when (intent?.action) {
                BluetoothDevice.ACTION_FOUND -> {
                    val device: BluetoothDevice? =
                        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
                            intent.getParcelableExtra(BluetoothDevice.EXTRA_DEVICE, BluetoothDevice::class.java)
                        } else {
                            @Suppress("DEPRECATION")
                            intent.getParcelableExtra(BluetoothDevice.EXTRA_DEVICE)
                        }
                    if (device != null && hasConnectPermission()) {
                        val name = device.name ?: "Unknown Device"
                        val bonded = device.bondState == BluetoothDevice.BOND_BONDED
                        emitEvent(
                            mapOf(
                                "type" to "discovered",
                                "name" to name,
                                "address" to device.address,
                                "bonded" to bonded
                            )
                        )
                    }
                }
                BluetoothAdapter.ACTION_DISCOVERY_FINISHED -> {
                    emitEvent(mapOf("type" to "discoveryFinished"))
                }
            }
        }
    }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)

        EventChannel(flutterEngine.dartExecutor.binaryMessenger, EVENT_CHANNEL)
            .setStreamHandler(object : EventChannel.StreamHandler {
                override fun onListen(arguments: Any?, events: EventChannel.EventSink?) {
                    eventSink = events
                }

                override fun onCancel(arguments: Any?) {
                    eventSink = null
                }
            })

        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, METHOD_CHANNEL)
            .setMethodCallHandler { call: MethodCall, result: MethodChannel.Result ->
                when (call.method) {
                    "isAvailable" -> result.success(bluetoothAdapter != null)
                    "isEnabled" -> result.success(bluetoothAdapter?.isEnabled == true)
                    "requestPermissions" -> {
                        val forScan = call.argument<Boolean>("forScan") ?: false
                        requestBluetoothPermissions(forScan, result)
                    }
                    "requestEnable" -> requestEnableBluetooth(result)
                    "getPairedDevices" -> getPairedDevices(result)
                    "startDiscovery" -> startDiscovery(result)
                    "stopDiscovery" -> {
                        stopDiscoveryInternal()
                        result.success(true)
                    }
                    "connect" -> {
                        val address = call.argument<String>("address")
                        if (address.isNullOrBlank()) {
                            result.error("INVALID_ARGS", "Device address is required", null)
                        } else {
                            connectToDevice(address, result)
                        }
                    }
                    "disconnect" -> {
                        disconnectInternal(emit = true, reason = null)
                        result.success(true)
                    }
                    "write" -> {
                        val data = call.argument<String>("data") ?: ""
                        writeData(data, result)
                    }
                    else -> result.notImplemented()
                }
            }
    }

    private fun requiredPermissions(forScan: Boolean): Array<String> {
        return if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
            if (forScan) {
                arrayOf(Manifest.permission.BLUETOOTH_CONNECT, Manifest.permission.BLUETOOTH_SCAN)
            } else {
                arrayOf(Manifest.permission.BLUETOOTH_CONNECT)
            }
        } else {
            if (forScan) {
                arrayOf(Manifest.permission.ACCESS_FINE_LOCATION)
            } else {
                emptyArray()
            }
        }
    }

    private fun hasConnectPermission(): Boolean {
        return if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
            ContextCompat.checkSelfPermission(this, Manifest.permission.BLUETOOTH_CONNECT) ==
                PackageManager.PERMISSION_GRANTED
        } else {
            true
        }
    }

    private fun hasScanPermission(): Boolean {
        return if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
            ContextCompat.checkSelfPermission(this, Manifest.permission.BLUETOOTH_SCAN) ==
                PackageManager.PERMISSION_GRANTED
        } else {
            ContextCompat.checkSelfPermission(this, Manifest.permission.ACCESS_FINE_LOCATION) ==
                PackageManager.PERMISSION_GRANTED
        }
    }

    private fun requestBluetoothPermissions(forScan: Boolean, result: MethodChannel.Result) {
        val needed = requiredPermissions(forScan).filter {
            ContextCompat.checkSelfPermission(this, it) != PackageManager.PERMISSION_GRANTED
        }
        if (needed.isEmpty()) {
            result.success(true)
            return
        }
        pendingPermissionResult?.error("CANCELLED", "Superseded by another permission request", null)
        pendingPermissionResult = result
        ActivityCompat.requestPermissions(this, needed.toTypedArray(), REQ_PERMISSIONS)
    }

    override fun onRequestPermissionsResult(
        requestCode: Int,
        permissions: Array<out String>,
        grantResults: IntArray
    ) {
        super.onRequestPermissionsResult(requestCode, permissions, grantResults)
        if (requestCode == REQ_PERMISSIONS) {
            val granted = grantResults.isNotEmpty() &&
                grantResults.all { it == PackageManager.PERMISSION_GRANTED }
            pendingPermissionResult?.success(granted)
            pendingPermissionResult = null
        }
    }

    @SuppressLint("MissingPermission")
    private fun requestEnableBluetooth(result: MethodChannel.Result) {
        val adapter = bluetoothAdapter
        if (adapter == null) {
            result.success(false)
            return
        }
        if (adapter.isEnabled) {
            result.success(true)
            return
        }
        if (!hasConnectPermission()) {
            result.error("PERMISSION_DENIED", "BLUETOOTH_CONNECT permission is required", null)
            return
        }
        pendingEnableResult?.error("CANCELLED", "Superseded by another enable request", null)
        pendingEnableResult = result
        val enableIntent = Intent(BluetoothAdapter.ACTION_REQUEST_ENABLE)
        @Suppress("DEPRECATION")
        startActivityForResult(enableIntent, REQ_ENABLE_BT)
    }

    @Deprecated("Deprecated in Java")
    override fun onActivityResult(requestCode: Int, resultCode: Int, data: Intent?) {
        super.onActivityResult(requestCode, resultCode, data)
        if (requestCode == REQ_ENABLE_BT) {
            pendingEnableResult?.success(resultCode == Activity.RESULT_OK)
            pendingEnableResult = null
        }
    }

    @SuppressLint("MissingPermission")
    private fun getPairedDevices(result: MethodChannel.Result) {
        val adapter = bluetoothAdapter
        if (adapter == null) {
            result.error("NO_ADAPTER", "Bluetooth is not supported on this device", null)
            return
        }
        if (!hasConnectPermission()) {
            result.error("PERMISSION_DENIED", "Bluetooth connect permission not granted", null)
            return
        }
        val list = adapter.bondedDevices.map { device ->
            mapOf(
                "name" to (device.name ?: "Unnamed Device"),
                "address" to device.address,
                "bonded" to true
            )
        }.sortedBy { (it["name"] as String).lowercase() }
        result.success(list)
    }

    @SuppressLint("MissingPermission")
    private fun startDiscovery(result: MethodChannel.Result) {
        val adapter = bluetoothAdapter
        if (adapter == null) {
            result.error("NO_ADAPTER", "Bluetooth is not supported on this device", null)
            return
        }
        if (!hasScanPermission() || !hasConnectPermission()) {
            result.error("PERMISSION_DENIED", "Bluetooth scan permission not granted", null)
            return
        }
        if (!discoveryRegistered) {
            val filter = IntentFilter().apply {
                addAction(BluetoothDevice.ACTION_FOUND)
                addAction(BluetoothAdapter.ACTION_DISCOVERY_FINISHED)
            }
            registerReceiver(discoveryReceiver, filter)
            discoveryRegistered = true
        }
        if (adapter.isDiscovering) {
            adapter.cancelDiscovery()
        }
        val started = adapter.startDiscovery()
        result.success(started)
    }

    @SuppressLint("MissingPermission")
    private fun stopDiscoveryInternal() {
        val adapter = bluetoothAdapter
        if (adapter != null && hasScanPermission() && adapter.isDiscovering) {
            adapter.cancelDiscovery()
        }
        if (discoveryRegistered) {
            try {
                unregisterReceiver(discoveryReceiver)
            } catch (_: IllegalArgumentException) {
            }
            discoveryRegistered = false
        }
    }

    @SuppressLint("MissingPermission")
    private fun connectToDevice(address: String, result: MethodChannel.Result) {
        val adapter = bluetoothAdapter
        if (adapter == null) {
            result.error("NO_ADAPTER", "Bluetooth is not supported on this device", null)
            return
        }
        if (!hasConnectPermission()) {
            result.error("PERMISSION_DENIED", "Bluetooth connect permission not granted", null)
            return
        }

        disconnectInternal(emit = false, reason = null)
        manualDisconnect = false

        val device: BluetoothDevice = try {
            adapter.getRemoteDevice(address)
        } catch (e: IllegalArgumentException) {
            result.error("INVALID_ADDRESS", "Invalid Bluetooth MAC address: $address", null)
            return
        }

        val deviceName = device.name ?: address
        emitEvent(
            mapOf(
                "type" to "state",
                "state" to "connecting",
                "deviceName" to deviceName,
                "deviceAddress" to address
            )
        )

        ioExecutor.execute {
            if (hasScanPermission() && adapter.isDiscovering) {
                adapter.cancelDiscovery()
            }

            var activeSocket: BluetoothSocket? = null
            try {
                activeSocket = device.createRfcommSocketToServiceRecord(SPP_UUID)
                activeSocket.connect()
            } catch (primaryErr: IOException) {
                try {
                    activeSocket?.close()
                } catch (_: IOException) {
                }
                // Fallback for some HC-05 modules that reject standard SDP UUID lookup
                try {
                    val method = device.javaClass.getMethod("createRfcommSocket", Int::class.javaPrimitiveType)
                    activeSocket = method.invoke(device, 1) as BluetoothSocket
                    activeSocket.connect()
                } catch (fallbackErr: Exception) {
                    try {
                        activeSocket?.close()
                    } catch (_: IOException) {
                    }
                    val msg = fallbackErr.message ?: primaryErr.message ?: "Connection failed"
                    emitEvent(
                        mapOf(
                            "type" to "state",
                            "state" to "disconnected",
                            "error" to msg
                        )
                    )
                    mainHandler.post { result.error("CONNECT_FAILED", msg, null) }
                    return@execute
                }
            }

            try {
                val inStream = activeSocket!!.inputStream
                val outStream = activeSocket.outputStream
                socket = activeSocket
                inputStream = inStream
                outputStream = outStream

                emitEvent(
                    mapOf(
                        "type" to "state",
                        "state" to "connected",
                        "deviceName" to deviceName,
                        "deviceAddress" to address
                    )
                )
                mainHandler.post { result.success(true) }

                listenLoop(inStream)
            } catch (e: IOException) {
                disconnectInternal(emit = true, reason = e.message ?: "Stream error")
            }
        }
    }

    private fun listenLoop(inStream: InputStream) {
        val buffer = ByteArray(1024)
        try {
            while (true) {
                val bytesRead = inStream.read(buffer)
                if (bytesRead == -1) {
                    break
                }
                if (bytesRead > 0) {
                    val chunk = String(buffer, 0, bytesRead, Charsets.ISO_8859_1)
                    emitEvent(mapOf("type" to "data", "data" to chunk))
                }
            }
            if (!manualDisconnect) {
                disconnectInternal(emit = true, reason = "Connection closed by remote device")
            }
        } catch (e: IOException) {
            if (!manualDisconnect) {
                disconnectInternal(emit = true, reason = e.message ?: "Connection lost")
            }
        }
    }

    private fun writeData(data: String, result: MethodChannel.Result) {
        val out = outputStream
        if (out == null || socket?.isConnected != true) {
            result.error("NOT_CONNECTED", "Not connected to a Bluetooth device", null)
            return
        }
        writeExecutor.execute {
            try {
                out.write(data.toByteArray(Charsets.ISO_8859_1))
                out.flush()
                mainHandler.post { result.success(true) }
            } catch (e: IOException) {
                val msg = e.message ?: "Write failed"
                disconnectInternal(emit = true, reason = msg)
                mainHandler.post { result.error("WRITE_FAILED", msg, null) }
            }
        }
    }

    private fun disconnectInternal(emit: Boolean, reason: String?) {
        manualDisconnect = true
        try {
            inputStream?.close()
        } catch (_: IOException) {
        }
        try {
            outputStream?.close()
        } catch (_: IOException) {
        }
        try {
            socket?.close()
        } catch (_: IOException) {
        }
        inputStream = null
        outputStream = null
        socket = null

        if (emit) {
            val payload = mutableMapOf<String, Any>(
                "type" to "state",
                "state" to "disconnected"
            )
            if (!reason.isNullOrBlank()) {
                payload["error"] = reason
            }
            emitEvent(payload)
        }
    }

    private fun emitEvent(event: Map<String, Any>) {
        mainHandler.post {
            eventSink?.success(event)
        }
    }

    override fun onDestroy() {
        stopDiscoveryInternal()
        disconnectInternal(emit = false, reason = null)
        ioExecutor.shutdownNow()
        writeExecutor.shutdownNow()
        super.onDestroy()
    }
}
