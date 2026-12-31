package com.kietphan.aiomniscanner.ai_omni_scanner

import android.Manifest
import android.annotation.SuppressLint
import android.bluetooth.BluetoothAdapter
import android.bluetooth.BluetoothDevice
import android.bluetooth.BluetoothManager
import android.bluetooth.BluetoothServerSocket
import android.bluetooth.BluetoothSocket
import android.bluetooth.le.AdvertiseCallback
import android.bluetooth.le.AdvertiseData
import android.bluetooth.le.AdvertiseSettings
import android.bluetooth.le.AdvertisingSet
import android.bluetooth.le.AdvertisingSetCallback
import android.bluetooth.le.AdvertisingSetParameters
import android.bluetooth.le.BluetoothLeAdvertiser
import android.bluetooth.le.BluetoothLeScanner
import android.bluetooth.le.ScanCallback
import android.bluetooth.le.ScanFilter
import android.bluetooth.le.ScanResult
import android.bluetooth.le.ScanSettings
import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.content.IntentFilter
import android.content.pm.PackageManager
import android.hardware.camera2.CameraCharacteristics
import android.hardware.camera2.CameraManager
import android.location.Location
import android.location.LocationListener
import android.location.LocationManager
import android.media.AudioAttributes
import android.media.AudioFormat
import android.media.AudioManager
import android.media.AudioRecord
import android.media.AudioTrack
import android.media.MediaRecorder
import android.net.ConnectivityManager
import android.net.NetworkCapabilities
import android.net.Uri
import android.os.Build
import android.os.Bundle
import android.os.Handler
import android.os.Looper
import android.telephony.SmsManager
import android.util.Base64
import androidx.core.app.ActivityCompat
import androidx.core.content.ContextCompat
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.EventChannel
import io.flutter.plugin.common.MethodChannel
import org.json.JSONObject
import java.io.BufferedReader
import java.io.InputStreamReader
import java.io.OutputStreamWriter
import java.util.UUID
import kotlin.concurrent.thread
import kotlin.math.PI
import kotlin.math.sin

class MainActivity : FlutterActivity() {
  companion object {
    private const val SOS_PERM_REQ = 4201
    private const val BT_ENABLE_REQ = 4202
    private const val BLE_MFG_ID = 0x534F // "SO"
    private val RFCOMM_UUID: UUID = UUID.fromString("8f4f2a10-6b9e-4c45-9c12-7a8b9c0d1e2f")
    private const val RFCOMM_SERVICE_NAME = "AIOmniSOS"
  }

  private val mainHandler = Handler(Looper.getMainLooper())
  private var sosEventSink: EventChannel.EventSink? = null
  private var pendingPermResult: MethodChannel.Result? = null
  private var pendingBtEnableResult: MethodChannel.Result? = null

  @Volatile private var sirenRunning = false
  private var sirenThread: Thread? = null

  @Volatile private var morseRunning = false
  private var morseThread: Thread? = null

  private var bleAdvertiser: BluetoothLeAdvertiser? = null
  private var bleScanner: BluetoothLeScanner? = null
  private var advertiseCallback: AdvertiseCallback? = null
  private var codedAdvCallback: Any? = null
  private var scanCallback: ScanCallback? = null
  private var meshActive = false
  private var codedPhySupported = false
  private var extendedAdvSupported = false
  private val bleAdvLock = Any()
  @Volatile private var bleBroadcastSeq = 0
  @Volatile private var bleSendingNonPing = false
  @Volatile private var lastBleRssiEmitMs = 0L
  @Volatile private var lastBlePacketAtMs = 0L
  private val bleSeenDevicesMs = java.util.concurrent.ConcurrentHashMap<String, Long>()
  private val seenPackets = LinkedHashMap<String, Long>()
  private val chunkBuffers = HashMap<Int, Array<String?>>()

  private data class RfcommPeer(
    val address: String,
    val name: String,
    val socket: BluetoothSocket,
    val writer: OutputStreamWriter,
  )

  @Volatile private var rfcommServerRunning = false
  private var rfcommServerSocket: BluetoothServerSocket? = null
  private val rfcommPeers = java.util.concurrent.ConcurrentHashMap<String, RfcommPeer>()
  private val nearbyAutoCandidates = java.util.concurrent.ConcurrentHashMap<String, Long>()
  private val autoConnectCooldownMs = java.util.concurrent.ConcurrentHashMap<String, Long>()
  @Volatile private var autoGroupRunning = false
  private var autoGroupThread: Thread? = null
  private var autoGroupReceiver: BroadcastReceiver? = null
  private var discoveryReceiver: BroadcastReceiver? = null
  private var liveMonitorRunning = false
  private var liveMonitorAddress: String = ""
  private var liveMonitorReceiver: BroadcastReceiver? = null
  private var liveMonitorPending: Runnable? = null
  private var lastRfcommWriteAtMs = 0L

  @Volatile private var btVoiceCaptureRunning = false
  private var btVoiceCaptureThread: Thread? = null
  private var btVoicePlayer: AudioTrack? = null
  private val btVoicePlayerLock = Any()

  override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
    super.configureFlutterEngine(flutterEngine)

    MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "ai_omni_scanner/system")
      .setMethodCallHandler { call, result ->
        if (call.method == "openUrl") {
          val url = call.argument<String>("url")?.trim()
          if (url.isNullOrEmpty()) {
            result.error("INVALID_URL", "Empty URL", null)
            return@setMethodCallHandler
          }
          try {
            val intent = Intent(Intent.ACTION_VIEW, Uri.parse(url)).apply {
              addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
            }
            startActivity(intent)
            result.success(true)
          } catch (e: Exception) {
            result.error("OPEN_FAILED", e.message, null)
          }
        } else {
          result.notImplemented()
        }
      }

    EventChannel(flutterEngine.dartExecutor.binaryMessenger, "com.kietphan.aiomniscanner/sos_events")
      .setStreamHandler(object : EventChannel.StreamHandler {
        override fun onListen(arguments: Any?, events: EventChannel.EventSink?) {
          sosEventSink = events
        }
        override fun onCancel(arguments: Any?) {
          sosEventSink = null
        }
      })

    MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "com.kietphan.aiomniscanner/sos")
      .setMethodCallHandler { call, result ->
        when (call.method) {
          "requestSosPermissions" -> requestSosPermissions(result)
          "getLocalDeviceName" -> result.success(getLocalBluetoothName())
          "isBluetoothEnabled" -> {
            val bm = getSystemService(Context.BLUETOOTH_SERVICE) as? BluetoothManager
            result.success(bm?.adapter?.isEnabled == true)
          }
          "requestEnableBluetooth" -> requestEnableBluetooth(result)
          "getCurrentLocation" -> getCurrentLocation(result)
          "hasNetwork" -> result.success(hasNetworkConnection())
          "sendDirectSms" -> {
            val phone = call.argument<String>("phone")?.trim() ?: ""
            val message = call.argument<String>("message")?.trim() ?: ""
            sendDirectSms(phone, message, result)
          }
          "makeDirectCall" -> {
            val phone = call.argument<String>("phone")?.trim() ?: ""
            makeDirectCall(phone, result)
          }
          "startSiren" -> {
            startSiren()
            result.success(true)
          }
          "stopSiren" -> {
            stopSiren()
            result.success(true)
          }
          "startMorseFlash" -> {
            startMorseFlash()
            result.success(true)
          }
          "stopMorseFlash" -> {
            stopMorseFlash()
            result.success(true)
          }
          "startBluetoothMesh" -> {
            val payload = call.argument<String>("payload") ?: ""
            startBluetoothMesh(payload, result)
          }
          "sendBluetoothMessage" -> {
            val payload = call.argument<String>("payload") ?: ""
            val bleOnly = call.argument<Boolean>("bleOnly") == true
            broadcastBluetoothPayload(payload, bleOnly, result)
          }
          "stopBluetoothMesh" -> {
            stopBluetoothMesh()
            result.success(true)
          }
          "startSosAutoGroup" -> {
            startAutoGroupJoin()
            result.success(true)
          }
          "stopSosAutoGroup" -> {
            stopAutoGroupJoin()
            result.success(true)
          }
          "scanBluetoothDevices" -> scanBluetoothDevices(result)
          "stopBluetoothScan" -> {
            stopBluetoothDiscovery()
            result.success(true)
          }
          "connectBluetoothDevice" -> {
            val address = call.argument<String>("address")?.trim() ?: ""
            connectBluetoothDevice(address, result)
          }
          "disconnectBluetoothDevice" -> {
            disconnectRfcommPeer()
            result.success(true)
          }
          "startLiveSignalMonitor" -> {
            val address = call.argument<String>("address")?.trim() ?: ""
            startLiveSignalMonitor(address)
            result.success(true)
          }
          "stopLiveSignalMonitor" -> {
            stopLiveSignalMonitor()
            result.success(true)
          }
          "startBtVoiceCapture" -> {
            val sender = call.argument<String>("sender")?.trim() ?: "Điện thoại"
            result.success(startBtVoiceCapture(sender))
          }
          "stopBtVoiceCapture" -> {
            stopBtVoiceCapture()
            result.success(true)
          }
          "stopBtAudioPlayer" -> {
            stopBtAudioPlayer()
            result.success(true)
          }
          "sendBluetoothRaw" -> {
            val payload = call.argument<String>("payload") ?: ""
            result.success(sendRfcommLine(payload))
          }
          else -> result.notImplemented()
        }
      }
  }

  private fun requiredSosPermissions(): List<String> {
    val perms = mutableListOf(
      Manifest.permission.ACCESS_FINE_LOCATION,
      Manifest.permission.ACCESS_COARSE_LOCATION,
      Manifest.permission.SEND_SMS,
      Manifest.permission.CALL_PHONE,
      Manifest.permission.RECORD_AUDIO,
    )
    if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
      perms.add(Manifest.permission.BLUETOOTH_SCAN)
      perms.add(Manifest.permission.BLUETOOTH_ADVERTISE)
      perms.add(Manifest.permission.BLUETOOTH_CONNECT)
    }
    return perms
  }

  private fun hasPermission(perm: String): Boolean =
    ContextCompat.checkSelfPermission(this, perm) == PackageManager.PERMISSION_GRANTED

  private fun requestSosPermissions(result: MethodChannel.Result) {
    val missing = requiredSosPermissions().filter { !hasPermission(it) }
    if (missing.isEmpty()) {
      result.success(true)
      return
    }
    pendingPermResult = result
    ActivityCompat.requestPermissions(this, missing.toTypedArray(), SOS_PERM_REQ)
  }

  override fun onRequestPermissionsResult(
    requestCode: Int,
    permissions: Array<out String>,
    grantResults: IntArray,
  ) {
    super.onRequestPermissionsResult(requestCode, permissions, grantResults)
    if (requestCode == SOS_PERM_REQ) {
      val res = pendingPermResult
      pendingPermResult = null
      res?.success(hasPermission(Manifest.permission.ACCESS_FINE_LOCATION))
    }
  }

  @SuppressLint("MissingPermission")
  private fun getLocalBluetoothName(): String {
    val bm = getSystemService(Context.BLUETOOTH_SERVICE) as? BluetoothManager
    val adapter = bm?.adapter
    val btName = try {
      if (Build.VERSION.SDK_INT < Build.VERSION_CODES.S ||
        hasPermission(Manifest.permission.BLUETOOTH_CONNECT)
      ) {
        adapter?.name?.trim()
      } else {
        null
      }
    } catch (_: Exception) {
      null
    }
    if (!btName.isNullOrEmpty() && !btName.equals("Android", ignoreCase = true)) {
      return btName
    }
    val model = (Build.MODEL ?: "").trim()
    if (model.isNotEmpty()) return model
    return "SOS-${(Build.FINGERPRINT.hashCode() and 0xFF).toString(16).uppercase()}"
  }

  @SuppressLint("MissingPermission")
  private fun requestEnableBluetooth(result: MethodChannel.Result) {
    val bm = getSystemService(Context.BLUETOOTH_SERVICE) as? BluetoothManager
    val adapter = bm?.adapter
    if (adapter == null) {
      result.success(false)
      return
    }
    if (adapter.isEnabled) {
      result.success(true)
      return
    }
    pendingBtEnableResult = result
    try {
      val intent = Intent(BluetoothAdapter.ACTION_REQUEST_ENABLE)
      startActivityForResult(intent, BT_ENABLE_REQ)
    } catch (_: Exception) {
      pendingBtEnableResult = null
      result.success(false)
    }
  }

  override fun onActivityResult(requestCode: Int, resultCode: Int, data: Intent?) {
    super.onActivityResult(requestCode, resultCode, data)
    if (requestCode == BT_ENABLE_REQ) {
      val res = pendingBtEnableResult
      pendingBtEnableResult = null
      val bm = getSystemService(Context.BLUETOOTH_SERVICE) as? BluetoothManager
      res?.success(resultCode == RESULT_OK || bm?.adapter?.isEnabled == true)
    }
  }

  private fun hasNetworkConnection(): Boolean {
    val cm = getSystemService(Context.CONNECTIVITY_SERVICE) as? ConnectivityManager ?: return false
    val net = cm.activeNetwork ?: return false
    val caps = cm.getNetworkCapabilities(net) ?: return false
    return caps.hasCapability(NetworkCapabilities.NET_CAPABILITY_INTERNET)
  }

  @SuppressLint("MissingPermission")
  private fun getCurrentLocation(result: MethodChannel.Result) {
    if (!hasPermission(Manifest.permission.ACCESS_FINE_LOCATION) &&
      !hasPermission(Manifest.permission.ACCESS_COARSE_LOCATION)
    ) {
      result.success(null)
      return
    }
    val lm = getSystemService(Context.LOCATION_SERVICE) as? LocationManager
    if (lm == null) {
      result.success(null)
      return
    }

    var best: Location? = null
    for (provider in listOf(
      LocationManager.GPS_PROVIDER,
      LocationManager.NETWORK_PROVIDER,
      LocationManager.PASSIVE_PROVIDER,
    )) {
      try {
        val loc = lm.getLastKnownLocation(provider)
        if (loc != null && (best == null || loc.time > best.time)) {
          best = loc
        }
      } catch (_: Exception) {}
    }

    // If last known location is fresh (< 45s), return immediately
    if (best != null && System.currentTimeMillis() - best.time < 45_000L) {
      result.success(
        hashMapOf(
          "lat" to best.latitude,
          "lng" to best.longitude,
          "accuracy" to best.accuracy.toDouble(),
          "timestamp" to best.time,
        )
      )
      return
    }

    var finished = false
    val finishOnce = { loc: Location? ->
      if (!finished) {
        finished = true
        val chosen = loc ?: best
        if (chosen != null) {
          result.success(
            hashMapOf(
              "lat" to chosen.latitude,
              "lng" to chosen.longitude,
              "accuracy" to chosen.accuracy.toDouble(),
              "timestamp" to chosen.time,
            )
          )
        } else {
          result.success(null)
        }
      }
    }

    val listener = object : LocationListener {
      override fun onLocationChanged(location: Location) {
        try { lm.removeUpdates(this) } catch (_: Exception) {}
        finishOnce(location)
      }
      @Deprecated("Deprecated in API 29")
      override fun onStatusChanged(provider: String?, status: Int, extras: Bundle?) {}
      override fun onProviderEnabled(provider: String) {}
      override fun onProviderDisabled(provider: String) {}
    }

    try {
      val provider = if (lm.isProviderEnabled(LocationManager.GPS_PROVIDER)) {
        LocationManager.GPS_PROVIDER
      } else {
        LocationManager.NETWORK_PROVIDER
      }
      lm.requestLocationUpdates(provider, 0L, 0f, listener, Looper.getMainLooper())
      mainHandler.postDelayed({
        try { lm.removeUpdates(listener) } catch (_: Exception) {}
        finishOnce(null)
      }, 3200L)
    } catch (_: Exception) {
      finishOnce(null)
    }
  }

  private fun sendDirectSms(phone: String, message: String, result: MethodChannel.Result) {
    if (phone.isEmpty() || message.isEmpty()) {
      result.success(false)
      return
    }
    if (hasPermission(Manifest.permission.SEND_SMS)) {
      try {
        val smsManager = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
          getSystemService(SmsManager::class.java)
        } else {
          @Suppress("DEPRECATION")
          SmsManager.getDefault()
        }
        if (smsManager != null) {
          val parts = smsManager.divideMessage(message)
          smsManager.sendMultipartTextMessage(phone, null, parts, null, null)
          result.success(true)
          return
        }
      } catch (_: Exception) {}
    }
    try {
      val intent = Intent(Intent.ACTION_SENDTO, Uri.parse("smsto:$phone")).apply {
        putExtra("sms_body", message)
        addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
      }
      startActivity(intent)
      result.success(true)
    } catch (_: Exception) {
      result.success(false)
    }
  }

  @SuppressLint("MissingPermission")
  private fun makeDirectCall(phone: String, result: MethodChannel.Result) {
    if (phone.isEmpty()) {
      result.success(false)
      return
    }
    try {
      val action = if (hasPermission(Manifest.permission.CALL_PHONE)) {
        Intent.ACTION_CALL
      } else {
        Intent.ACTION_DIAL
      }
      val intent = Intent(action, Uri.parse("tel:$phone")).apply {
        addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
      }
      startActivity(intent)
      result.success(true)
    } catch (_: Exception) {
      result.success(false)
    }
  }

  private fun startSiren() {
    if (sirenRunning) return
    sirenRunning = true
    try {
      val am = getSystemService(Context.AUDIO_SERVICE) as? AudioManager
      val maxVol = am?.getStreamMaxVolume(AudioManager.STREAM_ALARM) ?: 0
      if (am != null && maxVol > 0) {
        am.setStreamVolume(AudioManager.STREAM_ALARM, maxVol, 0)
      }
    } catch (_: Exception) {}

    sirenThread = thread(isDaemon = true, name = "SosSiren") {
      val sampleRate = 22050
      val minBuf = AudioTrack.getMinBufferSize(
        sampleRate,
        AudioFormat.CHANNEL_OUT_MONO,
        AudioFormat.ENCODING_PCM_16BIT,
      )
      val track = try {
        AudioTrack.Builder()
          .setAudioAttributes(
            AudioAttributes.Builder()
              .setUsage(AudioAttributes.USAGE_ALARM)
              .setContentType(AudioAttributes.CONTENT_TYPE_SONIFICATION)
              .build()
          )
          .setAudioFormat(
            AudioFormat.Builder()
              .setEncoding(AudioFormat.ENCODING_PCM_16BIT)
              .setSampleRate(sampleRate)
              .setChannelMask(AudioFormat.CHANNEL_OUT_MONO)
              .build()
          )
          .setBufferSizeInBytes(maxOf(minBuf, sampleRate / 2))
          .setTransferMode(AudioTrack.MODE_STREAM)
          .build()
      } catch (_: Exception) {
        sirenRunning = false
        return@thread
      }

      try {
        track.play()
        val chunk = ShortArray(1024)
        var phase = 0.0
        var tick = 0
        while (sirenRunning) {
          // Two-tone urgent emergency sweep 880 Hz <-> 1720 Hz
          val phaseCycle = (tick % 30) / 30.0
          val freq = if (phaseCycle < 0.5) 880.0 + (phaseCycle * 2.0) * 840.0 else 1720.0 - ((phaseCycle - 0.5) * 2.0) * 840.0
          val step = 2.0 * PI * freq / sampleRate
          for (i in chunk.indices) {
            chunk[i] = (sin(phase) * 32000.0).toInt().toShort()
            phase += step
            if (phase > 2.0 * PI) phase -= 2.0 * PI
          }
          track.write(chunk, 0, chunk.size)
          tick++
        }
      } catch (_: Exception) {
      } finally {
        try {
          track.stop()
          track.release()
        } catch (_: Exception) {}
      }
    }
  }

  private fun stopSiren() {
    sirenRunning = false
    try { sirenThread?.interrupt() } catch (_: Exception) {}
    sirenThread = null
  }

  private fun findBackFlashCameraId(cm: CameraManager): String? {
    for (id in cm.cameraIdList) {
      val chars = cm.getCameraCharacteristics(id)
      val hasFlash = chars.get(CameraCharacteristics.FLASH_INFO_AVAILABLE) == true
      val facing = chars.get(CameraCharacteristics.LENS_FACING)
      if (hasFlash && facing == CameraCharacteristics.LENS_FACING_BACK) {
        return id
      }
    }
    return null
  }

  private fun startMorseFlash() {
    if (morseRunning) return
    val cm = getSystemService(Context.CAMERA_SERVICE) as? CameraManager ?: return
    val camId = try { findBackFlashCameraId(cm) } catch (_: Exception) { null } ?: return
    morseRunning = true
    morseThread = thread(isDaemon = true, name = "SosMorse") {
      // SOS Morse: ... --- ...
      val pattern = longArrayOf(
        180, 180, 180, 180, 180, 380, // S (...)
        520, 180, 520, 180, 520, 380, // O (---)
        180, 180, 180, 180, 180, 900  // S (...) + gap
      )
      try {
        while (morseRunning) {
          for (idx in pattern.indices) {
            if (!morseRunning) break
            val on = idx % 2 == 0
            try { cm.setTorchMode(camId, on) } catch (_: Exception) {}
            Thread.sleep(pattern[idx])
          }
        }
      } catch (_: InterruptedException) {
      } finally {
        try { cm.setTorchMode(camId, false) } catch (_: Exception) {}
      }
    }
  }

  private fun stopMorseFlash() {
    morseRunning = false
    try { morseThread?.interrupt() } catch (_: Exception) {}
    morseThread = null
    try {
      val cm = getSystemService(Context.CAMERA_SERVICE) as? CameraManager ?: return
      val camId = findBackFlashCameraId(cm)
      if (camId != null) cm.setTorchMode(camId, false)
    } catch (_: Exception) {}
  }

  @SuppressLint("MissingPermission")
  private fun startBluetoothMesh(initialPayload: String, result: MethodChannel.Result) {
    val bm = getSystemService(Context.BLUETOOTH_SERVICE) as? BluetoothManager
    val adapter = bm?.adapter
    if (adapter == null || !adapter.isEnabled) {
      result.success(false)
      return
    }
    if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S &&
      (!hasPermission(Manifest.permission.BLUETOOTH_SCAN) ||
        !hasPermission(Manifest.permission.BLUETOOTH_ADVERTISE))
    ) {
      result.success(false)
      return
    }

    stopBluetoothMesh()
    meshActive = true
    codedPhySupported = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
      try { adapter.isLeCodedPhySupported } catch (_: Exception) { false }
    } else {
      false
    }
    extendedAdvSupported = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
      try { adapter.isLeExtendedAdvertisingSupported } catch (_: Exception) { false }
    } else {
      false
    }
    startRfcommServer(adapter)
    bleScanner = adapter.bluetoothLeScanner
    bleAdvertiser = adapter.bluetoothLeAdvertiser

    var bleStarted = false
    if (bleScanner != null) {
      val cb = object : ScanCallback() {
        override fun onScanResult(callbackType: Int, scanResult: ScanResult) {
          val mfg = scanResult.scanRecord?.getManufacturerSpecificData(BLE_MFG_ID) ?: return
          val peerAddr = try { scanResult.device?.address ?: "" } catch (_: Exception) { "" }
          val peerName = try {
            scanResult.scanRecord?.deviceName?.takeIf { it.isNotBlank() }
              ?: scanResult.device?.name?.takeIf { it.isNotBlank() }
          } catch (_: Exception) {
            null
          }
          handleIncomingBleChunk(mfg, scanResult.rssi, peerAddr, peerName)
        }
      }
      scanCallback = cb
      try {
        val filter = ScanFilter.Builder()
          .setManufacturerData(BLE_MFG_ID, byteArrayOf())
          .build()
        val settingsBuilder = ScanSettings.Builder()
          .setScanMode(ScanSettings.SCAN_MODE_LOW_LATENCY)
          .setCallbackType(ScanSettings.CALLBACK_TYPE_ALL_MATCHES)
          .setMatchMode(ScanSettings.MATCH_MODE_AGGRESSIVE)
          .setNumOfMatches(ScanSettings.MATCH_NUM_MAX_ADVERTISEMENT)
          .setReportDelay(0L)
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
          settingsBuilder.setLegacy(false)
          if (codedPhySupported) {
            settingsBuilder.setPhy(ScanSettings.PHY_LE_ALL_SUPPORTED)
          }
        }
        bleScanner?.startScan(listOf(filter), settingsBuilder.build(), cb)
        bleStarted = true
      } catch (_: Exception) {
        scanCallback = null
      }
    }

    if (initialPayload.isNotEmpty()) {
      sendRfcommLine(initialPayload)
      if (bleStarted) advertiseChunkedMessage(initialPayload)
    }
    startAutoGroupJoin(adapter)
    result.success(bleStarted || rfcommServerRunning || hasAnyRfcommPeer())
  }

  private fun hasAnyRfcommPeer(): Boolean {
    return rfcommPeers.values.any { it.socket.isConnected }
  }

  private fun emitGroupEvent(eventName: String, name: String, address: String) {
    val peersSnapshot = rfcommPeers.values.toList()
    emitSosEvent(
      hashMapOf(
        "event" to eventName,
        "name" to name,
        "address" to address,
        "groupCount" to peersSnapshot.size,
        "groupNames" to peersSnapshot.map { it.name },
        "groupAddresses" to peersSnapshot.map { it.address },
      )
    )
  }

  @SuppressLint("MissingPermission")
  private fun startAutoGroupJoin(passedAdapter: BluetoothAdapter? = null) {
    val adapter = passedAdapter
      ?: (getSystemService(Context.BLUETOOTH_SERVICE) as? BluetoothManager)?.adapter
      ?: return
    if (!adapter.isEnabled || autoGroupRunning) return
    if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S &&
      (!hasPermission(Manifest.permission.BLUETOOTH_SCAN) ||
        !hasPermission(Manifest.permission.BLUETOOTH_CONNECT))
    ) {
      return
    }
    autoGroupRunning = true
    if (autoGroupReceiver == null) {
      val rec = object : BroadcastReceiver() {
        override fun onReceive(context: Context?, intent: Intent?) {
          if (intent?.action != BluetoothDevice.ACTION_FOUND) return
          val device: BluetoothDevice? = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
            intent.getParcelableExtra(BluetoothDevice.EXTRA_DEVICE, BluetoothDevice::class.java)
          } else {
            @Suppress("DEPRECATION")
            intent.getParcelableExtra(BluetoothDevice.EXTRA_DEVICE)
          }
          val addr = device?.address?.uppercase() ?: return
          if (addr.isNotEmpty()) {
            nearbyAutoCandidates[addr] = System.currentTimeMillis()
          }
        }
      }
      autoGroupReceiver = rec
      try {
        val filter = IntentFilter(BluetoothDevice.ACTION_FOUND)
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
          registerReceiver(rec, filter, Context.RECEIVER_EXPORTED)
        } else {
          registerReceiver(rec, filter)
        }
      } catch (_: Exception) {
        autoGroupReceiver = null
      }
    }

    autoGroupThread = thread(isDaemon = true, name = "SosAutoGroup") {
      var pass = 0
      while (autoGroupRunning && meshActive && adapter.isEnabled) {
        try {
          if (!btVoiceCaptureRunning && rfcommPeers.size < 6) {
            val now = System.currentTimeMillis()
            val candidates = LinkedHashSet<String>()
            try {
              for (dev in adapter.bondedDevices.orEmpty()) {
                dev.address?.uppercase()?.let { if (it.isNotEmpty()) candidates.add(it) }
              }
            } catch (_: Exception) {}
            for ((addr, ts) in nearbyAutoCandidates) {
              if (now - ts < 180_000L) {
                candidates.add(addr)
              } else {
                nearbyAutoCandidates.remove(addr)
              }
            }

            for (addr in candidates) {
              if (!autoGroupRunning || !meshActive || rfcommPeers.size >= 6 || btVoiceCaptureRunning) break
              if (rfcommPeers[addr]?.socket?.isConnected == true) continue
              val lastTry = autoConnectCooldownMs[addr] ?: 0L
              if (now - lastTry < 35_000L) continue
              autoConnectCooldownMs[addr] = now
              try {
                if (adapter.isDiscovering && discoveryReceiver == null) {
                  adapter.cancelDiscovery()
                }
              } catch (_: Exception) {}
              try {
                val dev = adapter.getRemoteDevice(addr)
                val sock = dev.createInsecureRfcommSocketToServiceRecord(RFCOMM_UUID)
                sock.connect()
                if (rfcommPeers[addr]?.socket?.isConnected == true) {
                  try { sock.close() } catch (_: Exception) {}
                } else {
                  attachRfcommSocket(sock)
                }
              } catch (_: Exception) {}
              Thread.sleep((150L + (addr.hashCode().let { if (it < 0) -it else it } % 250)).toLong())
            }

            if (pass == 0 && rfcommPeers.size < 4 && discoveryReceiver == null && !liveMonitorRunning) {
              try {
                if (!adapter.isDiscovering) adapter.startDiscovery()
              } catch (_: Exception) {}
            }
            pass++
          }
          Thread.sleep(10_000L)
        } catch (_: InterruptedException) {
          break
        } catch (_: Exception) {
          try { Thread.sleep(5_000L) } catch (_: InterruptedException) { break }
        }
      }
    }
  }

  private fun stopAutoGroupJoin() {
    autoGroupRunning = false
    try { autoGroupThread?.interrupt() } catch (_: Exception) {}
    autoGroupThread = null
    autoGroupReceiver?.let {
      try { unregisterReceiver(it) } catch (_: Exception) {}
    }
    autoGroupReceiver = null
  }

  private fun broadcastBluetoothPayload(
    payload: String,
    bleOnly: Boolean,
    result: MethodChannel.Result,
  ) {
    if (payload.isEmpty()) {
      result.success(false)
      return
    }
    val rfcommSent = if (!bleOnly) sendRfcommLine(payload) else false
    if (meshActive && bleAdvertiser != null) {
      advertiseChunkedMessage(payload)
    }
    result.success(rfcommSent || meshActive)
  }

  @SuppressLint("MissingPermission")
  private fun startRfcommServer(adapter: BluetoothAdapter) {
    if (rfcommServerRunning) return
    if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S &&
      !hasPermission(Manifest.permission.BLUETOOTH_CONNECT)
    ) {
      return
    }
    rfcommServerRunning = true
    thread(isDaemon = true, name = "RfcommServer") {
      try {
        val srv = adapter.listenUsingInsecureRfcommWithServiceRecord(
          RFCOMM_SERVICE_NAME,
          RFCOMM_UUID,
        )
        rfcommServerSocket = srv
        while (rfcommServerRunning) {
          val client = try {
            srv.accept()
          } catch (_: Exception) {
            break
          } ?: continue
          attachRfcommSocket(client)
        }
      } catch (_: Exception) {
      } finally {
        rfcommServerRunning = false
      }
    }
  }

  @SuppressLint("MissingPermission")
  private fun attachRfcommSocket(socket: BluetoothSocket) {
    val peerName = try {
      socket.remoteDevice?.name?.takeIf { it.isNotBlank() } ?: socket.remoteDevice?.address ?: "Bluetooth"
    } catch (_: Exception) {
      "Bluetooth"
    }
    val peerAddr = try {
      (socket.remoteDevice?.address ?: "").uppercase()
    } catch (_: Exception) {
      ""
    }
    val key = peerAddr.ifEmpty { "PEER_${System.currentTimeMillis()}" }
    val existing = rfcommPeers[key]
    if (existing != null && existing.socket.isConnected) {
      // Avoid duplicate simultaneous connection collision dropping the active link.
      try { socket.close() } catch (_: Exception) {}
      emitGroupEvent("bt_connected", existing.name, key)
      return
    }

    val writer = OutputStreamWriter(socket.outputStream, Charsets.UTF_8)
    val peer = RfcommPeer(address = key, name = peerName, socket = socket, writer = writer)
    rfcommPeers[key] = peer
    emitGroupEvent("bt_connected", peerName, key)

    thread(isDaemon = true, name = "RfcommReader-$key") {
      try {
        val reader = BufferedReader(InputStreamReader(socket.inputStream, Charsets.UTF_8))
        while (socket.isConnected) {
          val line = reader.readLine() ?: break
          val trimmed = line.trim()
          if (trimmed.isNotEmpty()) {
            if (trimmed.contains("\"tp\":\"aud\"") || trimmed.contains("\"tp\": \"aud\"")) {
              try {
                val obj = JSONObject(trimmed)
                if (obj.optString("tp") == "aud") {
                  val b64 = obj.optString("d", "")
                  if (b64.isNotEmpty()) {
                    val pcm = Base64.decode(b64, Base64.DEFAULT)
                    playBtVoiceFrame(pcm)
                  }
                  continue
                }
              } catch (_: Exception) {}
            }
            emitSosEvent(
              hashMapOf(
                "event" to "bt_msg",
                "raw" to trimmed,
                "rssi" to -40,
                "receivedAt" to System.currentTimeMillis(),
              )
            )
          }
        }
      } catch (_: Exception) {
      } finally {
        if (rfcommPeers[key]?.socket === socket) {
          disconnectSinglePeer(key)
        }
      }
    }
  }

  private fun sendRfcommLine(payload: String): Boolean {
    if (rfcommPeers.isEmpty()) return false
    val line = payload.replace("\n", " ") + "\n"
    var sentAny = false
    lastRfcommWriteAtMs = System.currentTimeMillis()
    for (peer in rfcommPeers.values.toList()) {
      if (!peer.socket.isConnected) {
        disconnectSinglePeer(peer.address)
        continue
      }
      try {
        synchronized(peer.writer) {
          peer.writer.write(line)
          peer.writer.flush()
        }
        sentAny = true
      } catch (_: Exception) {
        disconnectSinglePeer(peer.address)
      }
    }
    return sentAny
  }

  private fun disconnectSinglePeer(address: String) {
    val removed = rfcommPeers.remove(address) ?: return
    try { removed.writer.close() } catch (_: Exception) {}
    try { removed.socket.close() } catch (_: Exception) {}
    if (!hasAnyRfcommPeer()) {
      stopLiveSignalMonitor()
      stopBtVoiceCapture()
      stopBtAudioPlayer()
    }
    emitGroupEvent("bt_disconnected", removed.name, address)
  }

  private fun disconnectRfcommPeer() {
    val hadAny = rfcommPeers.isNotEmpty()
    stopLiveSignalMonitor()
    stopBtVoiceCapture()
    stopBtAudioPlayer()
    for (key in rfcommPeers.keys.toList()) {
      val p = rfcommPeers.remove(key) ?: continue
      try { p.writer.close() } catch (_: Exception) {}
      try { p.socket.close() } catch (_: Exception) {}
    }
    if (hadAny) {
      emitGroupEvent("bt_disconnected", "", "")
    }
  }

  @SuppressLint("MissingPermission")
  private fun scanBluetoothDevices(result: MethodChannel.Result) {
    val bm = getSystemService(Context.BLUETOOTH_SERVICE) as? BluetoothManager
    val adapter = bm?.adapter
    if (adapter == null || !adapter.isEnabled) {
      result.success(false)
      return
    }
    if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S &&
      (!hasPermission(Manifest.permission.BLUETOOTH_SCAN) ||
        !hasPermission(Manifest.permission.BLUETOOTH_CONNECT))
    ) {
      result.success(false)
      return
    }

    stopBluetoothDiscovery()
    try {
      for (dev in adapter.bondedDevices.orEmpty()) {
        emitSosEvent(
          hashMapOf(
            "event" to "bt_device",
            "name" to (dev.name?.takeIf { it.isNotBlank() } ?: dev.address),
            "address" to dev.address,
            "bonded" to true,
          )
        )
      }
    } catch (_: Exception) {}

    val receiver = object : BroadcastReceiver() {
      override fun onReceive(context: Context?, intent: Intent?) {
        when (intent?.action) {
          BluetoothDevice.ACTION_FOUND -> {
            val device: BluetoothDevice? = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
              intent.getParcelableExtra(BluetoothDevice.EXTRA_DEVICE, BluetoothDevice::class.java)
            } else {
              @Suppress("DEPRECATION")
              intent.getParcelableExtra(BluetoothDevice.EXTRA_DEVICE)
            }
            if (device != null) {
              val rssi = intent.getShortExtra(BluetoothDevice.EXTRA_RSSI, Short.MIN_VALUE).toInt()
              emitSosEvent(
                hashMapOf(
                  "event" to "bt_device",
                  "name" to (device.name?.takeIf { it.isNotBlank() } ?: device.address),
                  "address" to device.address,
                  "bonded" to (device.bondState == BluetoothDevice.BOND_BONDED),
                  if (rssi != Short.MIN_VALUE.toInt()) "rssi" to rssi else "rssi" to null,
                )
              )
            }
          }
          BluetoothAdapter.ACTION_DISCOVERY_FINISHED -> {
            emitSosEvent(hashMapOf("event" to "bt_scan_done"))
          }
        }
      }
    }
    discoveryReceiver = receiver
    val filter = IntentFilter().apply {
      addAction(BluetoothDevice.ACTION_FOUND)
      addAction(BluetoothAdapter.ACTION_DISCOVERY_FINISHED)
    }
    if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
      registerReceiver(receiver, filter, Context.RECEIVER_EXPORTED)
    } else {
      registerReceiver(receiver, filter)
    }

    val started = try {
      adapter.startDiscovery()
    } catch (_: Exception) {
      false
    }
    result.success(started)
  }

  @SuppressLint("MissingPermission")
  private fun startLiveSignalMonitor(address: String) {
    val bm = getSystemService(Context.BLUETOOTH_SERVICE) as? BluetoothManager
    val adapter = bm?.adapter ?: return
    if (!adapter.isEnabled) return
    if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S &&
      (!hasPermission(Manifest.permission.BLUETOOTH_SCAN) ||
        !hasPermission(Manifest.permission.BLUETOOTH_CONNECT))
    ) {
      return
    }

    stopLiveSignalMonitor()
    liveMonitorAddress = address
    liveMonitorRunning = true

    val receiver = object : BroadcastReceiver() {
      override fun onReceive(context: Context?, intent: Intent?) {
        if (!liveMonitorRunning) return
        when (intent?.action) {
          BluetoothDevice.ACTION_FOUND -> {
            val device: BluetoothDevice? = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
              intent.getParcelableExtra(BluetoothDevice.EXTRA_DEVICE, BluetoothDevice::class.java)
            } else {
              @Suppress("DEPRECATION")
              intent.getParcelableExtra(BluetoothDevice.EXTRA_DEVICE)
            }
            if (device != null) {
              val devAddr = device.address ?: ""
              val targetMatch = liveMonitorAddress.isEmpty() ||
                devAddr.equals(liveMonitorAddress, ignoreCase = true)
              if (targetMatch) {
                val rssi = intent.getShortExtra(BluetoothDevice.EXTRA_RSSI, Short.MIN_VALUE).toInt()
                if (rssi != Short.MIN_VALUE.toInt()) {
                  emitSosEvent(
                    hashMapOf(
                      "event" to "bt_signal_rssi",
                      "address" to devAddr,
                      "name" to (device.name?.takeIf { it.isNotBlank() } ?: devAddr),
                      "rssi" to rssi,
                    )
                  )
                }
                if (liveMonitorAddress.isNotEmpty()) {
                  try {
                    if (adapter.isDiscovering) adapter.cancelDiscovery()
                  } catch (_: Exception) {}
                }
              }
            }
          }
          BluetoothAdapter.ACTION_DISCOVERY_FINISHED -> {
            scheduleNextLiveSignalProbe(adapter, 120L)
          }
        }
      }
    }
    liveMonitorReceiver = receiver
    val filter = IntentFilter().apply {
      addAction(BluetoothDevice.ACTION_FOUND)
      addAction(BluetoothAdapter.ACTION_DISCOVERY_FINISHED)
    }
    if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
      registerReceiver(receiver, filter, Context.RECEIVER_EXPORTED)
    } else {
      registerReceiver(receiver, filter)
    }

    scheduleNextLiveSignalProbe(adapter, 1500L)
  }

  @SuppressLint("MissingPermission")
  private fun scheduleNextLiveSignalProbe(adapter: BluetoothAdapter, delayMs: Long) {
    if (!liveMonitorRunning) return
    liveMonitorPending?.let { mainHandler.removeCallbacks(it) }
    val r = Runnable {
      if (!liveMonitorRunning || !adapter.isEnabled) return@Runnable
      if (btVoiceCaptureRunning) {
        scheduleNextLiveSignalProbe(adapter, 2500L)
        return@Runnable
      }
      // If active BLE Mesh frames arrived in last 4s, keep radio free for fast 280ms BLE RSSI updates
      // instead of blocking 2.4GHz with 10-second Classic inquiry.
      if (System.currentTimeMillis() - lastBlePacketAtMs < 4000L &&
        rfcommPeers.values.none { it.name.contains("PC", ignoreCase = true) || it.name.equals("SOS", ignoreCase = true) || it.name.contains("ADMIN", ignoreCase = true) }
      ) {
        scheduleNextLiveSignalProbe(adapter, 1200L)
        return@Runnable
      }
      val sinceWrite = System.currentTimeMillis() - lastRfcommWriteAtMs
      if (sinceWrite < 500L) {
        scheduleNextLiveSignalProbe(adapter, 550L - sinceWrite)
        return@Runnable
      }
      if (discoveryReceiver == null) {
        try {
          if (adapter.isDiscovering) adapter.cancelDiscovery()
          adapter.startDiscovery()
        } catch (_: Exception) {}
      } else {
        scheduleNextLiveSignalProbe(adapter, 3000L)
      }
    }
    liveMonitorPending = r
    mainHandler.postDelayed(r, delayMs)
  }

  @SuppressLint("MissingPermission")
  private fun stopLiveSignalMonitor() {
    liveMonitorRunning = false
    liveMonitorPending?.let { mainHandler.removeCallbacks(it) }
    liveMonitorPending = null
    liveMonitorReceiver?.let {
      try { unregisterReceiver(it) } catch (_: Exception) {}
    }
    liveMonitorReceiver = null
    try {
      val bm = getSystemService(Context.BLUETOOTH_SERVICE) as? BluetoothManager
      if (discoveryReceiver == null && bm?.adapter?.isDiscovering == true) {
        bm.adapter.cancelDiscovery()
      }
    } catch (_: Exception) {}
  }

  @SuppressLint("MissingPermission")
  private fun stopBluetoothDiscovery() {
    try {
      val bm = getSystemService(Context.BLUETOOTH_SERVICE) as? BluetoothManager
      if (bm?.adapter?.isDiscovering == true) {
        bm.adapter.cancelDiscovery()
      }
    } catch (_: Exception) {}
    discoveryReceiver?.let {
      try { unregisterReceiver(it) } catch (_: Exception) {}
    }
    discoveryReceiver = null
  }

  @SuppressLint("MissingPermission")
  private fun connectBluetoothDevice(address: String, result: MethodChannel.Result) {
    val bm = getSystemService(Context.BLUETOOTH_SERVICE) as? BluetoothManager
    val adapter = bm?.adapter
    if (adapter == null || !adapter.isEnabled || address.isEmpty()) {
      result.success(false)
      return
    }
    stopLiveSignalMonitor()
    stopBluetoothDiscovery()
    thread(isDaemon = true, name = "RfcommConnect") {
      try {
        Thread.sleep(250)
        val device = adapter.getRemoteDevice(address)
        val socket = try {
          val s = device.createInsecureRfcommSocketToServiceRecord(RFCOMM_UUID)
          s.connect()
          s
        } catch (_: Exception) {
          val fallback = device.createRfcommSocketToServiceRecord(RFCOMM_UUID)
          fallback.connect()
          fallback
        }
        if (!meshActive) meshActive = true
        startRfcommServer(adapter)
        attachRfcommSocket(socket)
        mainHandler.post { result.success(true) }
      } catch (_: Exception) {
        mainHandler.post { result.success(false) }
      }
    }
  }

  private fun emitSosEvent(payload: Map<String, Any?>) {
    mainHandler.post {
      sosEventSink?.success(payload)
    }
  }

  @SuppressLint("MissingPermission")
  private fun startCodedBleAdvertising(adv: BluetoothLeAdvertiser, packet: ByteArray) {
    if (Build.VERSION.SDK_INT < Build.VERSION_CODES.O || !codedPhySupported || !extendedAdvSupported) {
      return
    }
    stopCodedBleAdvertising(adv)
    try {
      val params = AdvertisingSetParameters.Builder()
        .setLegacyMode(false)
        .setConnectable(false)
        .setInterval(AdvertisingSetParameters.INTERVAL_LOW)
        .setTxPowerLevel(AdvertisingSetParameters.TX_POWER_HIGH)
        .setPrimaryPhy(BluetoothDevice.PHY_LE_CODED)
        .setSecondaryPhy(BluetoothDevice.PHY_LE_CODED)
        .build()
      val data = AdvertiseData.Builder()
        .setIncludeDeviceName(false)
        .addManufacturerData(BLE_MFG_ID, packet)
        .build()
      val extCb = object : AdvertisingSetCallback() {
        override fun onAdvertisingSetStarted(
          advertisingSet: AdvertisingSet?,
          txPower: Int,
          status: Int,
        ) {}
      }
      codedAdvCallback = extCb
      adv.startAdvertisingSet(params, data, null, null, null, extCb)
    } catch (_: Exception) {
      codedAdvCallback = null
    }
  }

  @SuppressLint("MissingPermission")
  private fun stopCodedBleAdvertising(adv: BluetoothLeAdvertiser?) {
    if (Build.VERSION.SDK_INT < Build.VERSION_CODES.O || adv == null) {
      codedAdvCallback = null
      return
    }
    val existing = codedAdvCallback as? AdvertisingSetCallback ?: return
    try {
      adv.stopAdvertisingSet(existing)
    } catch (_: Exception) {}
    codedAdvCallback = null
  }

  @SuppressLint("MissingPermission")
  private fun advertiseChunkedMessage(payload: String) {
    val adv = bleAdvertiser ?: return
    val isPing = payload.contains("\"p\":1")
    if (isPing && bleSendingNonPing) return

    val mySeq = ++bleBroadcastSeq
    if (!isPing) bleSendingNonPing = true

    val bytes = payload.toByteArray(Charsets.UTF_8)
    val chunkSize = 18
    val total = maxOf(1, (bytes.size + chunkSize - 1) / chunkSize).coerceAtMost(9)
    val msgId = ((System.currentTimeMillis() / 100) % 250).toInt() + 1
    val repeats = if (isPing && total == 1) 1 else 2
    val sleepMs = if (isPing && total == 1) 100L else 180L

    thread(isDaemon = true, name = "BleBroadcast") {
      try {
        for (repeat in 0 until repeats) {
          for (idx in 0 until total) {
            if (!meshActive || (isPing && bleBroadcastSeq != mySeq)) return@thread
          val start = idx * chunkSize
          val end = minOf(bytes.size, start + chunkSize)
          val slice = bytes.copyOfRange(start, end)
          val packet = ByteArray(3 + slice.size)
          packet[0] = msgId.toByte()
          packet[1] = idx.toByte()
          packet[2] = total.toByte()
          System.arraycopy(slice, 0, packet, 3, slice.size)

            synchronized(bleAdvLock) {
              try {
                advertiseCallback?.let { adv.stopAdvertising(it) }
              } catch (_: Exception) {}
              stopCodedBleAdvertising(adv)

              val cb = object : AdvertiseCallback() {}
              advertiseCallback = cb
              try {
            val settings = AdvertiseSettings.Builder()
              .setAdvertiseMode(AdvertiseSettings.ADVERTISE_MODE_LOW_LATENCY)
              .setTxPowerLevel(AdvertiseSettings.ADVERTISE_TX_POWER_HIGH)
              .setConnectable(false)
              .build()
            val data = AdvertiseData.Builder()
              .setIncludeDeviceName(false)
              .addManufacturerData(BLE_MFG_ID, packet)
              .build()
                adv.startAdvertising(settings, data, cb)
                startCodedBleAdvertising(adv, packet)
              } catch (_: Exception) {
                return@thread
              }
            }
            Thread.sleep(sleepMs)
          }
        }
      } finally {
        synchronized(bleAdvLock) {
          if (bleBroadcastSeq == mySeq) {
            try {
              advertiseCallback?.let { adv.stopAdvertising(it) }
            } catch (_: Exception) {}
            stopCodedBleAdvertising(adv)
          }
        }
        if (!isPing) bleSendingNonPing = false
      }
    }
  }

  @SuppressLint("MissingPermission")
  private fun handleIncomingBleChunk(
    data: ByteArray,
    rssi: Int,
    peerAddr: String = "",
    peerName: String? = null,
  ) {
    if (data.size < 4) return
    val msgId = data[0].toInt() and 0xFF
    val idx = data[1].toInt() and 0xFF
    val total = (data[2].toInt() and 0xFF).coerceIn(1, 9)
    if (idx >= total) return

    val now = System.currentTimeMillis()
    lastBlePacketAtMs = now
    if (peerAddr.isNotEmpty()) {
      nearbyAutoCandidates[peerAddr.uppercase()] = now
      val lastDevEmit = bleSeenDevicesMs[peerAddr] ?: 0L
      if (now - lastDevEmit >= 1200L) {
        bleSeenDevicesMs[peerAddr] = now
        emitSosEvent(
          hashMapOf(
            "event" to "bt_device",
            "name" to (peerName ?: "AI Omni SOS"),
            "address" to peerAddr,
            "bonded" to false,
            "rssi" to rssi,
            "isSosApp" to true,
          )
        )
      }
    }
    if (now - lastBleRssiEmitMs >= 80L) {
      lastBleRssiEmitMs = now
      emitSosEvent(
        hashMapOf(
          "event" to "bt_signal_rssi",
          "rssi" to rssi,
          "name" to (peerName ?: "BLE Mesh"),
          if (peerAddr.isNotEmpty()) "address" to peerAddr else "address" to null,
        )
      )
    }

    val dedupKey = "$msgId:$total"
    val lastSeen = seenPackets[dedupKey]
    if (lastSeen != null && now - lastSeen < 350L) return

    val partStr = String(data.copyOfRange(3, data.size), Charsets.UTF_8)
    val slots = chunkBuffers.getOrPut(msgId) { arrayOfNulls(total) }
    if (slots.size != total) return
    slots[idx] = partStr

    if (slots.all { it != null }) {
      val full = slots.joinToString("")
      chunkBuffers.remove(msgId)
      if (!full.contains("\"p\":1")) {
        seenPackets[dedupKey] = now
      }
      if (seenPackets.size > 40) {
        val oldest = seenPackets.keys.firstOrNull()
        if (oldest != null) seenPackets.remove(oldest)
      }
      mainHandler.post {
        sosEventSink?.success(
          hashMapOf(
            "raw" to full,
            "rssi" to rssi,
            "receivedAt" to now,
          )
        )
      }
    }
  }

  @SuppressLint("MissingPermission")
  private fun startBtVoiceCapture(senderName: String): Boolean {
    if (btVoiceCaptureRunning) return true
    if (!hasPermission(Manifest.permission.RECORD_AUDIO)) return false
    if (!hasAnyRfcommPeer()) return false

    val sampleRate = 8000
    val minBuf = AudioRecord.getMinBufferSize(
      sampleRate,
      AudioFormat.CHANNEL_IN_MONO,
      AudioFormat.ENCODING_PCM_16BIT,
    ).coerceAtLeast(3200)

    val rec = try {
      AudioRecord(
        MediaRecorder.AudioSource.VOICE_COMMUNICATION,
        sampleRate,
        AudioFormat.CHANNEL_IN_MONO,
        AudioFormat.ENCODING_PCM_16BIT,
        minBuf * 2,
      )
    } catch (_: Exception) {
      try {
        AudioRecord(
          MediaRecorder.AudioSource.MIC,
          sampleRate,
          AudioFormat.CHANNEL_IN_MONO,
          AudioFormat.ENCODING_PCM_16BIT,
          minBuf * 2,
        )
      } catch (_: Exception) {
        null
      }
    } ?: return false

    if (rec.state != AudioRecord.STATE_INITIALIZED) {
      try { rec.release() } catch (_: Exception) {}
      return false
    }

    btVoiceCaptureRunning = true
    val safeSender = senderName.replace("\"", "").take(16)
    btVoiceCaptureThread = thread(isDaemon = true, name = "BtVoiceCapture") {
      val frameBuf = ByteArray(1600) // 100ms @ 8kHz mono PCM16
      try {
        rec.startRecording()
        while (btVoiceCaptureRunning && hasAnyRfcommPeer()) {
          val n = rec.read(frameBuf, 0, frameBuf.size)
          if (n > 0) {
            val b64 = Base64.encodeToString(frameBuf, 0, n, Base64.NO_WRAP)
            val pkt = JSONObject().apply {
              put("n", safeSender)
              put("tp", "aud")
              put("d", b64)
            }.toString()
            if (!sendRfcommLine(pkt)) break
          }
        }
      } catch (_: Exception) {
      } finally {
        btVoiceCaptureRunning = false
        try { rec.stop() } catch (_: Exception) {}
        try { rec.release() } catch (_: Exception) {}
      }
    }
    return true
  }

  private fun stopBtVoiceCapture() {
    btVoiceCaptureRunning = false
    try { btVoiceCaptureThread?.join(250) } catch (_: Exception) {}
    btVoiceCaptureThread = null
  }

  private fun playBtVoiceFrame(pcm: ByteArray) {
    if (pcm.isEmpty()) return
    synchronized(btVoicePlayerLock) {
      var player = btVoicePlayer
      if (player == null || player.state != AudioTrack.STATE_INITIALIZED) {
        val sampleRate = 8000
        val minBuf = AudioTrack.getMinBufferSize(
          sampleRate,
          AudioFormat.CHANNEL_OUT_MONO,
          AudioFormat.ENCODING_PCM_16BIT,
        ).coerceAtLeast(3200)
        player = AudioTrack.Builder()
          .setAudioAttributes(
            AudioAttributes.Builder()
              .setUsage(AudioAttributes.USAGE_MEDIA)
              .setContentType(AudioAttributes.CONTENT_TYPE_SPEECH)
              .build()
          )
          .setAudioFormat(
            AudioFormat.Builder()
              .setEncoding(AudioFormat.ENCODING_PCM_16BIT)
              .setSampleRate(sampleRate)
              .setChannelMask(AudioFormat.CHANNEL_OUT_MONO)
              .build()
          )
          .setBufferSizeInBytes(minBuf * 3)
          .setTransferMode(AudioTrack.MODE_STREAM)
          .build()
        player.setVolume(1.0f)
        player.play()
        btVoicePlayer = player
      }
      try {
        player.write(pcm, 0, pcm.size)
      } catch (_: Exception) {}
    }
  }

  private fun stopBtAudioPlayer() {
    synchronized(btVoicePlayerLock) {
      try { btVoicePlayer?.stop() } catch (_: Exception) {}
      try { btVoicePlayer?.release() } catch (_: Exception) {}
      btVoicePlayer = null
    }
  }

  @SuppressLint("MissingPermission")
  private fun stopBluetoothMesh() {
    meshActive = false
    rfcommServerRunning = false
    stopAutoGroupJoin()
    stopBtVoiceCapture()
    stopBtAudioPlayer()
    stopLiveSignalMonitor()
    stopBluetoothDiscovery()
    disconnectRfcommPeer()
    try { rfcommServerSocket?.close() } catch (_: Exception) {}
    rfcommServerSocket = null
    try {
      scanCallback?.let { bleScanner?.stopScan(it) }
    } catch (_: Exception) {}
    synchronized(bleAdvLock) {
      try {
        advertiseCallback?.let { bleAdvertiser?.stopAdvertising(it) }
      } catch (_: Exception) {}
      stopCodedBleAdvertising(bleAdvertiser)
    }
    bleSendingNonPing = false
    scanCallback = null
    advertiseCallback = null
  }

  override fun onDestroy() {
    stopSiren()
    stopMorseFlash()
    stopBluetoothMesh()
    super.onDestroy()
  }
}
