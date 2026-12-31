package com.kietphan.aiomniscanner.ai_omni_scanner

import android.Manifest
import android.annotation.SuppressLint
import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.app.Service
import android.bluetooth.BluetoothAdapter
import android.bluetooth.BluetoothDevice
import android.bluetooth.BluetoothManager
import android.bluetooth.le.AdvertiseCallback
import android.bluetooth.le.AdvertiseData
import android.bluetooth.le.AdvertiseSettings
import android.bluetooth.le.BluetoothLeAdvertiser
import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.content.IntentFilter
import android.content.pm.PackageManager
import android.graphics.Color
import android.graphics.PixelFormat
import android.graphics.Typeface
import android.graphics.drawable.GradientDrawable
import android.hardware.camera2.CameraManager
import android.location.Location
import android.location.LocationManager
import android.media.AudioAttributes
import android.media.AudioFormat
import android.media.AudioManager
import android.media.AudioTrack
import android.net.Uri
import android.os.Build
import android.os.Bundle
import android.os.Handler
import android.os.IBinder
import android.os.Looper
import android.provider.Settings
import android.speech.RecognitionListener
import android.speech.RecognizerIntent
import android.speech.SpeechRecognizer
import android.speech.tts.TextToSpeech
import android.telephony.SmsManager
import android.util.TypedValue
import android.view.Gravity
import android.view.MotionEvent
import android.view.View
import android.view.WindowManager
import android.widget.Button
import android.widget.LinearLayout
import android.widget.RemoteViews
import android.widget.TextView
import androidx.core.app.NotificationCompat
import androidx.core.content.ContextCompat
import org.json.JSONObject
import java.util.Locale
import kotlin.concurrent.thread
import kotlin.math.PI
import kotlin.math.sin

class SosFloatingOverlayService : Service(), TextToSpeech.OnInitListener {
  companion object {
    const val CHANNEL_ID = "ai_omni_sos_overlay_v1"
    const val NOTIF_ID = 3901
    const val ACTION_START_VOICE = "com.kietphan.aiomniscanner.OVERLAY_START_VOICE"
    const val ACTION_TOGGLE_VOICE = "com.kietphan.aiomniscanner.OVERLAY_TOGGLE_VOICE"
    const val ACTION_TRIGGER_SOS = "com.kietphan.aiomniscanner.OVERLAY_TRIGGER_SOS"
    const val ACTION_SCAN_BT = "com.kietphan.aiomniscanner.OVERLAY_SCAN_BT"
    const val ACTION_GET_GPS = "com.kietphan.aiomniscanner.OVERLAY_GET_GPS"
    const val ACTION_TOGGLE_MORSE = "com.kietphan.aiomniscanner.OVERLAY_TOGGLE_MORSE"
    const val ACTION_STOP = "com.kietphan.aiomniscanner.OVERLAY_STOP"
    private const val BLE_MFG_ID = 0x534F

    @Volatile var isRunning = false
  }

  private val mainHandler = Handler(Looper.getMainLooper())
  private var windowManager: WindowManager? = null
  private var overlayRoot: LinearLayout? = null
  private var bubbleView: TextView? = null
  private var panelView: LinearLayout? = null
  private var statusText: TextView? = null
  private var btnPtk: Button? = null
  private var btnMorse: Button? = null
  private var btnSiren: Button? = null
  private var layoutParams: WindowManager.LayoutParams? = null
  private var expanded = false

  private var tts: TextToSpeech? = null
  private var ttsReady = false
  private var speechRecognizer: SpeechRecognizer? = null
  @Volatile private var voiceListening = false
  @Volatile private var sirenRunning = false
  private var sirenThread: Thread? = null
  @Volatile private var morseRunning = false
  private var morseThread: Thread? = null
  private var btScanReceiver: BroadcastReceiver? = null
  private var bleAdvCallback: AdvertiseCallback? = null

  override fun onBind(intent: Intent?): IBinder? = null

  override fun onCreate() {
    super.onCreate()
    isRunning = true
    createNotificationChannel()
    startForeground(NOTIF_ID, buildNotification("Nút SOS • PTK đang chạy ngầm ngoài màn hình"))
    tts = TextToSpeech(this, this)
    setupOverlayUi()
  }

  override fun onStartCommand(intent: Intent?, flags: Int, startId: Int): Int {
    when (intent?.action) {
      ACTION_STOP -> {
        stopSelf()
        return START_NOT_STICKY
      }
      ACTION_TRIGGER_SOS -> {
        triggerQuickSos()
      }
      ACTION_START_VOICE -> {
        if (!voiceListening) startBackgroundVoiceLoop()
      }
      ACTION_TOGGLE_VOICE -> {
        if (voiceListening) stopBackgroundVoiceLoop() else startBackgroundVoiceLoop()
      }
      ACTION_SCAN_BT -> {
        scanBtFromOverlay()
      }
      ACTION_GET_GPS -> {
        announceGpsFromOverlay()
      }
      ACTION_TOGGLE_MORSE -> {
        if (morseRunning) stopMorse() else startMorse()
      }
    }
    return START_STICKY
  }

  override fun onDestroy() {
    isRunning = false
    stopBackgroundVoiceLoop()
    stopSiren()
    stopMorse()
    try { btScanReceiver?.let { unregisterReceiver(it) } } catch (_: Exception) {}
    btScanReceiver = null
    try { overlayRoot?.let { windowManager?.removeView(it) } } catch (_: Exception) {}
    overlayRoot = null
    try { tts?.shutdown() } catch (_: Exception) {}
    tts = null
    super.onDestroy()
  }

  override fun onInit(status: Int) {
    if (status == TextToSpeech.SUCCESS) {
      val res = tts?.setLanguage(Locale("vi", "VN"))
      ttsReady = res != TextToSpeech.LANG_MISSING_DATA && res != TextToSpeech.LANG_NOT_SUPPORTED
      if (!ttsReady) {
        tts?.language = Locale.getDefault()
        ttsReady = true
      }
    }
  }

  private fun speak(text: String) {
    mainHandler.post {
      statusText?.text = text
      refreshNotification(text)
      if (ttsReady) {
        try {
          tts?.speak(text, TextToSpeech.QUEUE_FLUSH, null, "sos_bg_${System.currentTimeMillis()}")
        } catch (_: Exception) {}
      }
    }
  }

  private fun refreshNotification(status: String = "Nút SOS • PTK đang chạy ngầm") {
    try {
      val nm = getSystemService(Context.NOTIFICATION_SERVICE) as? NotificationManager ?: return
      nm.notify(NOTIF_ID, buildNotification(status))
    } catch (_: Exception) {}
  }

  private fun serviceActionPi(action: String, reqCode: Int): PendingIntent {
    val i = Intent(this, SosFloatingOverlayService::class.java).apply { this.action = action }
    return if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
      PendingIntent.getForegroundService(
        this,
        reqCode,
        i,
        PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE,
      )
    } else {
      PendingIntent.getService(
        this,
        reqCode,
        i,
        PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE,
      )
    }
  }

  private fun createNotificationChannel() {
    if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
      val nm = getSystemService(Context.NOTIFICATION_SERVICE) as? NotificationManager ?: return
      val ch = NotificationChannel(
        CHANNEL_ID,
        "AI Omni SOS • PTK Chạy Ngầm",
        NotificationManager.IMPORTANCE_LOW,
      )
      nm.createNotificationChannel(ch)
    }
  }

  private fun buildNotification(text: String): Notification {
    val openIntent = Intent(this, MainActivity::class.java).apply {
      flags = Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_SINGLE_TOP
    }
    val openPi = PendingIntent.getActivity(
      this,
      0,
      openIntent,
      PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE,
    )
    val rv = RemoteViews(packageName, R.layout.sos_notification_bar).apply {
      setTextViewText(R.id.notif_status, text)
      setTextViewText(R.id.notif_btn_ptk, if (voiceListening) "PTK: Bật" else "PTK")
      setTextViewText(R.id.notif_btn_morse, if (morseRunning) "Tắt Đèn" else "Morse")
      setOnClickPendingIntent(R.id.notif_btn_sos, serviceActionPi(ACTION_TRIGGER_SOS, 201))
      setOnClickPendingIntent(R.id.notif_btn_ptk, serviceActionPi(ACTION_TOGGLE_VOICE, 202))
      setOnClickPendingIntent(R.id.notif_btn_bt, serviceActionPi(ACTION_SCAN_BT, 203))
      setOnClickPendingIntent(R.id.notif_btn_gps, serviceActionPi(ACTION_GET_GPS, 204))
      setOnClickPendingIntent(R.id.notif_btn_morse, serviceActionPi(ACTION_TOGGLE_MORSE, 205))
    }
    return NotificationCompat.Builder(this, CHANNEL_ID)
      .setContentTitle("AI Omni SOS • PTK")
      .setContentText(text)
      .setSmallIcon(R.mipmap.ic_launcher)
      .setOngoing(true)
      .setStyle(NotificationCompat.DecoratedCustomViewStyle())
      .setCustomContentView(rv)
      .setCustomBigContentView(rv)
      .setContentIntent(openPi)
      .build()
  }

  private fun dp(v: Int): Int {
    return TypedValue.applyDimension(
      TypedValue.COMPLEX_UNIT_DIP,
      v.toFloat(),
      resources.displayMetrics,
    ).toInt()
  }

  private fun pillBg(colorHex: String, radiusDp: Int = 18): GradientDrawable {
    return GradientDrawable().apply {
      setColor(Color.parseColor(colorHex))
      cornerRadius = dp(radiusDp).toFloat()
      setStroke(dp(1), Color.parseColor("#38BDF8"))
    }
  }

  @SuppressLint("ClickableViewAccessibility")
  private fun setupOverlayUi() {
    if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.M && !Settings.canDrawOverlays(this)) {
      return
    }
    windowManager = getSystemService(Context.WINDOW_SERVICE) as? WindowManager ?: return
    val type = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
      WindowManager.LayoutParams.TYPE_APPLICATION_OVERLAY
    } else {
      @Suppress("DEPRECATION")
      WindowManager.LayoutParams.TYPE_PHONE
    }
    val lp = WindowManager.LayoutParams(
      WindowManager.LayoutParams.WRAP_CONTENT,
      WindowManager.LayoutParams.WRAP_CONTENT,
      type,
      WindowManager.LayoutParams.FLAG_NOT_FOCUSABLE or WindowManager.LayoutParams.FLAG_LAYOUT_IN_SCREEN,
      PixelFormat.TRANSLUCENT,
    ).apply {
      gravity = Gravity.TOP or Gravity.START
      x = dp(12)
      y = dp(140)
    }
    layoutParams = lp

    val root = LinearLayout(this).apply {
      orientation = LinearLayout.VERTICAL
    }

    val bubble = TextView(this).apply {
      text = "SOS • PTK  ☰"
      setTextColor(Color.WHITE)
      textSize = 12.5f
      typeface = Typeface.DEFAULT_BOLD
      setPadding(dp(12), dp(9), dp(12), dp(9))
      background = GradientDrawable().apply {
        setColor(Color.parseColor("#DC2626"))
        cornerRadius = dp(24).toFloat()
        setStroke(dp(2), Color.parseColor("#FCA5A5"))
      }
    }

    var startX = 0
    var startY = 0
    var touchX = 0f
    var touchY = 0f
    var moved = false
    bubble.setOnTouchListener { _, ev ->
      when (ev.action) {
        MotionEvent.ACTION_DOWN -> {
          startX = lp.x
          startY = lp.y
          touchX = ev.rawX
          touchY = ev.rawY
          moved = false
          true
        }
        MotionEvent.ACTION_MOVE -> {
          val dx = (ev.rawX - touchX).toInt()
          val dy = (ev.rawY - touchY).toInt()
          if (kotlin.math.abs(dx) > 8 || kotlin.math.abs(dy) > 8) moved = true
          lp.x = startX + dx
          lp.y = startY + dy
          try { windowManager?.updateViewLayout(root, lp) } catch (_: Exception) {}
          true
        }
        MotionEvent.ACTION_UP -> {
          if (!moved) toggleExpandedPanel()
          true
        }
        else -> false
      }
    }
    bubbleView = bubble
    root.addView(bubble)

    val panel = LinearLayout(this).apply {
      orientation = LinearLayout.VERTICAL
      visibility = View.GONE
      setPadding(dp(10), dp(10), dp(10), dp(10))
      background = pillBg("#0E1525", 14)
    }

    val st = TextView(this).apply {
      text = "Nút SOS • PTK chạy ngầm sẵn sàng"
      setTextColor(Color.parseColor("#7DD3FC"))
      textSize = 11.5f
      setPadding(0, 0, 0, dp(8))
    }
    statusText = st
    panel.addView(st)

    val row1 = LinearLayout(this).apply { orientation = LinearLayout.HORIZONTAL }
    val bSos = makeOverlayBtn("SOS KHẨN", "#DC2626") { triggerQuickSos() }
    val ptkBtn = makeOverlayBtn("PTK: Tắt", "#0284C7") {
      if (voiceListening) stopBackgroundVoiceLoop() else startBackgroundVoiceLoop()
    }
    btnPtk = ptkBtn
    row1.addView(bSos)
    row1.addView(ptkBtn)
    panel.addView(row1)

    val row2 = LinearLayout(this).apply {
      orientation = LinearLayout.HORIZONTAL
      setPadding(0, dp(6), 0, 0)
    }
    val bBt = makeOverlayBtn("Quét BT", "#0F766E") { scanBtFromOverlay() }
    val bGps = makeOverlayBtn("GPS", "#1D4ED8") { announceGpsFromOverlay() }
    val morseBtn = makeOverlayBtn("Morse", "#334155") {
      if (morseRunning) stopMorse() else startMorse()
    }
    btnMorse = morseBtn
    row2.addView(bBt)
    row2.addView(bGps)
    row2.addView(morseBtn)
    panel.addView(row2)

    val row3 = LinearLayout(this).apply {
      orientation = LinearLayout.HORIZONTAL
      setPadding(0, dp(6), 0, 0)
    }
    val sirenBtn = makeOverlayBtn("Còi hú", "#334155") {
      if (sirenRunning) stopSiren() else startSiren()
    }
    btnSiren = sirenBtn
    val bOpen = makeOverlayBtn("Mở App", "#10B981") { openMainApp() }
    val bClose = makeOverlayBtn("Tắt nút", "#475569") { stopSelf() }
    row3.addView(sirenBtn)
    row3.addView(bOpen)
    row3.addView(bClose)
    panel.addView(row3)

    panelView = panel
    root.addView(panel)
    overlayRoot = root
    try {
      windowManager?.addView(root, lp)
    } catch (_: Exception) {
      overlayRoot = null
    }
  }

  private fun makeOverlayBtn(label: String, hex: String, onClick: () -> Unit): Button {
    return Button(this).apply {
      text = label
      setTextColor(Color.WHITE)
      textSize = 11f
      isAllCaps = false
      typeface = Typeface.DEFAULT_BOLD
      setPadding(dp(8), dp(4), dp(8), dp(4))
      background = GradientDrawable().apply {
        setColor(Color.parseColor(hex))
        cornerRadius = dp(10).toFloat()
      }
      val lp = LinearLayout.LayoutParams(
        LinearLayout.LayoutParams.WRAP_CONTENT,
        dp(34),
      ).apply {
        setMargins(0, 0, dp(6), 0)
      }
      layoutParams = lp
      setOnClickListener { onClick() }
    }
  }

  private fun toggleExpandedPanel() {
    expanded = !expanded
    panelView?.visibility = if (expanded) View.VISIBLE else View.GONE
  }

  private fun openMainApp() {
    val i = Intent(this, MainActivity::class.java).apply {
      flags = Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_SINGLE_TOP
    }
    startActivity(i)
  }

  // ================= BACKGROUND VOICE WAKE ("PTK" / "KIỆT") =================

  private fun hasMicPermission(): Boolean {
    return ContextCompat.checkSelfPermission(this, Manifest.permission.RECORD_AUDIO) ==
      PackageManager.PERMISSION_GRANTED
  }

  private fun startBackgroundVoiceLoop() {
    if (!hasMicPermission()) {
      speak("Chưa có quyền micro. Hãy mở app để cấp quyền micro.")
      return
    }
    if (!SpeechRecognizer.isRecognitionAvailable(this)) {
      speak("Máy chưa hỗ trợ nhận diện giọng nói.")
      return
    }
    voiceListening = true
    mainHandler.post {
      btnPtk?.text = "PTK: Đang nghe"
      bubbleView?.text = "PTK • Nghe  ☰"
      refreshNotification("PTK / Kiệt đang nghe ngầm ngoài app...")
      scheduleSpeechSession()
    }
  }

  private fun stopBackgroundVoiceLoop() {
    voiceListening = false
    mainHandler.post {
      try { speechRecognizer?.destroy() } catch (_: Exception) {}
      speechRecognizer = null
      btnPtk?.text = "PTK: Tắt"
      bubbleView?.text = "SOS • PTK  ☰"
      refreshNotification("Nút SOS • PTK đang chạy ngầm")
    }
  }

  private fun scheduleSpeechSession() {
    if (!voiceListening) return
    try { speechRecognizer?.destroy() } catch (_: Exception) {}
    val sr = SpeechRecognizer.createSpeechRecognizer(this)
    speechRecognizer = sr
    sr.setRecognitionListener(object : RecognitionListener {
      override fun onReadyForSpeech(params: Bundle?) {}
      override fun onBeginningOfSpeech() {}
      override fun onRmsChanged(rmsdB: Float) {}
      override fun onBufferReceived(buffer: ByteArray?) {}
      override fun onEndOfSpeech() {}
      override fun onPartialResults(partialResults: Bundle?) {}
      override fun onEvent(eventType: Int, params: Bundle?) {}
      override fun onError(error: Int) {
        if (voiceListening) {
          mainHandler.postDelayed({ scheduleSpeechSession() }, 450L)
        }
      }
      override fun onResults(results: Bundle?) {
        val list = results?.getStringArrayList(SpeechRecognizer.RESULTS_RECOGNITION)
        val heard = list?.firstOrNull()?.trim().orEmpty()
        if (heard.isNotEmpty()) handleVoiceCommand(heard)
        if (voiceListening) {
          mainHandler.postDelayed({ scheduleSpeechSession() }, 350L)
        }
      }
    })
    val recIntent = Intent(RecognizerIntent.ACTION_RECOGNIZE_SPEECH).apply {
      putExtra(RecognizerIntent.EXTRA_LANGUAGE_MODEL, RecognizerIntent.LANGUAGE_MODEL_FREE_FORM)
      putExtra(RecognizerIntent.EXTRA_LANGUAGE, "vi-VN")
      putExtra(RecognizerIntent.EXTRA_MAX_RESULTS, 1)
    }
    try {
      sr.startListening(recIntent)
    } catch (_: Exception) {
      if (voiceListening) mainHandler.postDelayed({ scheduleSpeechSession() }, 900L)
    }
  }

  private fun handleVoiceCommand(raw: String) {
    val low = raw.lowercase(Locale("vi", "VN"))
    val hasWake = low.contains("ptk") || low.contains("kiệt") || low.contains("kiet") || low.contains("sos")
    if (!hasWake) return

    when {
      low.contains("tắt còi") || low.contains("tat coi") -> {
        stopSiren()
        speak("Đã tắt còi hú.")
      }
      low.contains("bật còi") || low.contains("bat coi") || low.contains("còi hú") -> {
        startSiren()
        speak("Đã bật còi hú.")
      }
      low.contains("tắt morse") || low.contains("tat morse") || low.contains("tắt đèn") -> {
        stopMorse()
        speak("Đã tắt đèn Morse.")
      }
      low.contains("morse") || low.contains("bật đèn") -> {
        startMorse()
        speak("Đã bật đèn Morse SOS.")
      }
      low.contains("quét") || low.contains("bluetooth") -> {
        scanBtFromOverlay()
      }
      low.contains("gps") || low.contains("tọa độ") || low.contains("toa do") || low.contains("vị trí") -> {
        announceGpsFromOverlay()
      }
      low.contains("mở app") || low.contains("mo app") -> {
        openMainApp()
      }
      low.contains("sos") || low.contains("cứu") || low.contains("cuu") || low.contains("gửi tin") -> {
        triggerQuickSos()
      }
      else -> {
        speak("PTK đã nghe: $raw. Hãy nói SOS, quét bluetooth, tọa độ GPS hoặc bật morse.")
      }
    }
  }

  // ================= QUICK SOS + GPS + SMS + BLE + BT SCAN + MORSE =================

  @SuppressLint("MissingPermission")
  private fun getCurrentLocation(): Location? {
    val lm = getSystemService(Context.LOCATION_SERVICE) as? LocationManager ?: return null
    val hasFine = ContextCompat.checkSelfPermission(this, Manifest.permission.ACCESS_FINE_LOCATION) == PackageManager.PERMISSION_GRANTED
    val hasCoarse = ContextCompat.checkSelfPermission(this, Manifest.permission.ACCESS_COARSE_LOCATION) == PackageManager.PERMISSION_GRANTED
    if (!hasFine && !hasCoarse) return null
    val providers = listOf(LocationManager.GPS_PROVIDER, LocationManager.NETWORK_PROVIDER, LocationManager.PASSIVE_PROVIDER)
    var best: Location? = null
    for (p in providers) {
      val loc = try { lm.getLastKnownLocation(p) } catch (_: Exception) { null } ?: continue
      if (best == null || loc.time > best.time) best = loc
    }
    return best
  }

  private fun announceGpsFromOverlay() {
    val loc = getCurrentLocation()
    if (loc == null) {
      speak("Chưa lấy được tọa độ GPS. Hãy bật vị trí trên điện thoại.")
    } else {
      val lat = String.format(Locale.US, "%.5f", loc.latitude)
      val lng = String.format(Locale.US, "%.5f", loc.longitude)
      speak("Tọa độ GPS hiện tại: $lat, $lng")
    }
  }

  private fun triggerQuickSos() {
    startSiren()
    val loc = getCurrentLocation()
    val code = "SOS-${(100000..999999).random()}"
    val latStr = loc?.let { String.format(Locale.US, "%.5f", it.latitude) }
    val lngStr = loc?.let { String.format(Locale.US, "%.5f", it.longitude) }
    broadcastBleSosBeacon(code, latStr, lngStr)

    var smsSent = 0
    try {
      val prefs = getSharedPreferences("FlutterSharedPreferences", Context.MODE_PRIVATE)
      val rawCfg = prefs.getString("flutter.sos_contact_config_v1", null)
      if (!rawCfg.isNullOrEmpty()) {
        val obj = JSONObject(rawCfg)
        val sender = obj.optString("senderName", "Người dùng AI Omni")
        val msg = obj.optString("sosMessage", "KHẨN CẤP! Tôi đang gặp nguy hiểm.")
        val phones = obj.optJSONArray("phones")
        val gpsLine = if (latStr != null && lngStr != null) {
          "\nTọa độ GPS: $latStr, $lngStr\nhttps://maps.google.com/?q=$latStr,$lngStr"
        } else ""
        val fullSms = "[$code] Từ $sender: $msg$gpsLine"
        val hasSms = ContextCompat.checkSelfPermission(this, Manifest.permission.SEND_SMS) == PackageManager.PERMISSION_GRANTED
        if (phones != null && hasSms) {
          val sm = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
            getSystemService(SmsManager::class.java)
          } else {
            @Suppress("DEPRECATION")
            SmsManager.getDefault()
          }
          for (i in 0 until phones.length()) {
            val ph = phones.optString(i).trim()
            if (ph.isNotEmpty() && sm != null) {
              val parts = sm.divideMessage(fullSms)
              sm.sendMultipartTextMessage(ph, null, parts, null, null)
              smsSent++
            }
          }
        }
      }
    } catch (_: Exception) {}

    speak("Đã kích hoạt $code! Còi hú bật" + (if (smsSent > 0) ", đã gửi $smsSent SMS SIM" else "") + (if (latStr != null) ", GPS $latStr, $lngStr" else ""))
  }

  @SuppressLint("MissingPermission")
  private fun broadcastBleSosBeacon(code: String, lat: String?, lng: String?) {
    try {
      val bm = getSystemService(Context.BLUETOOTH_SERVICE) as? BluetoothManager ?: return
      val adv: BluetoothLeAdvertiser = bm.adapter?.bluetoothLeAdvertiser ?: return
      val payload = "B|$code|${lat ?: "0"}|${lng ?: "0"}|1|SOS".toByteArray(Charsets.UTF_8)
      val settings = AdvertiseSettings.Builder()
        .setAdvertiseMode(AdvertiseSettings.ADVERTISE_MODE_LOW_LATENCY)
        .setTxPowerLevel(AdvertiseSettings.ADVERTISE_TX_POWER_HIGH)
        .setConnectable(false)
        .build()
      val data = AdvertiseData.Builder()
        .setIncludeDeviceName(false)
        .addManufacturerData(BLE_MFG_ID, payload)
        .build()
      bleAdvCallback?.let { try { adv.stopAdvertising(it) } catch (_: Exception) {} }
      val cb = object : AdvertiseCallback() {}
      bleAdvCallback = cb
      adv.startAdvertising(settings, data, cb)
    } catch (_: Exception) {}
  }

  @SuppressLint("MissingPermission")
  private fun scanBtFromOverlay() {
    val bm = getSystemService(Context.BLUETOOTH_SERVICE) as? BluetoothManager
    val adapter = bm?.adapter
    if (adapter == null || !adapter.isEnabled) {
      speak("Bluetooth đang tắt.")
      return
    }
    try { btScanReceiver?.let { unregisterReceiver(it) } } catch (_: Exception) {}
    val foundNames = LinkedHashSet<String>()
    val rec = object : BroadcastReceiver() {
      override fun onReceive(context: Context?, intent: Intent?) {
        when (intent?.action) {
          BluetoothDevice.ACTION_FOUND -> {
            val d: BluetoothDevice? = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
              intent.getParcelableExtra(BluetoothDevice.EXTRA_DEVICE, BluetoothDevice::class.java)
            } else {
              @Suppress("DEPRECATION")
              intent.getParcelableExtra(BluetoothDevice.EXTRA_DEVICE)
            }
            val nm = try { d?.name } catch (_: Exception) { null }
            if (!nm.isNullOrBlank()) foundNames.add(nm)
          }
          BluetoothAdapter.ACTION_DISCOVERY_FINISHED -> {
            speak(if (foundNames.isEmpty()) "Quét xong, chưa thấy thiết bị Bluetooth xung quanh." else "Tìm thấy ${foundNames.size} máy: ${foundNames.take(3).joinToString(", ")}")
          }
        }
      }
    }
    btScanReceiver = rec
    val filter = IntentFilter().apply {
      addAction(BluetoothDevice.ACTION_FOUND)
      addAction(BluetoothAdapter.ACTION_DISCOVERY_FINISHED)
    }
    if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
      registerReceiver(rec, filter, Context.RECEIVER_EXPORTED)
    } else {
      registerReceiver(rec, filter)
    }
    speak("Đang quét Bluetooth xung quanh...")
    try { adapter.startDiscovery() } catch (_: Exception) {}
  }

  private fun startSiren() {
    if (sirenRunning) return
    sirenRunning = true
    mainHandler.post { btnSiren?.text = "Tắt còi" }
    try {
      val am = getSystemService(Context.AUDIO_SERVICE) as? AudioManager
      if (am != null) {
        try { am.mode = AudioManager.MODE_NORMAL } catch (_: Exception) {}
        @Suppress("DEPRECATION")
        try { am.isSpeakerphoneOn = true } catch (_: Exception) {}
        try {
          val maxMusic = am.getStreamMaxVolume(AudioManager.STREAM_MUSIC)
          if (maxMusic > 0) am.setStreamVolume(AudioManager.STREAM_MUSIC, maxMusic, 0)
        } catch (_: Exception) {}
      }
    } catch (_: Exception) {}
    sirenThread = thread(isDaemon = true, name = "OverlaySiren") {
      val sr = 22050
      val minBuf = AudioTrack.getMinBufferSize(sr, AudioFormat.CHANNEL_OUT_MONO, AudioFormat.ENCODING_PCM_16BIT)
      val track = try {
        AudioTrack.Builder()
          .setAudioAttributes(
            AudioAttributes.Builder()
              .setUsage(AudioAttributes.USAGE_MEDIA)
              .setContentType(AudioAttributes.CONTENT_TYPE_MUSIC)
              .build()
          )
          .setAudioFormat(
            AudioFormat.Builder()
              .setEncoding(AudioFormat.ENCODING_PCM_16BIT)
              .setSampleRate(sr)
              .setChannelMask(AudioFormat.CHANNEL_OUT_MONO)
              .build()
          )
          .setBufferSizeInBytes(maxOf(minBuf * 2, sr / 2))
          .setTransferMode(AudioTrack.MODE_STREAM)
          .build()
      } catch (_: Exception) {
        sirenRunning = false
        return@thread
      }
      try {
        try { track.setVolume(1.0f) } catch (_: Exception) {}
        track.play()
        val chunk = ShortArray(1024)
        var phase = 0.0
        var tick = 0
        while (sirenRunning) {
          val cycle = (tick % 30) / 30.0
          val freq = if (cycle < 0.5) 880.0 + cycle * 2.0 * 840.0 else 1720.0 - (cycle - 0.5) * 2.0 * 840.0
          val step = 2.0 * PI * freq / sr
          for (i in chunk.indices) {
            chunk[i] = (sin(phase) * 32000.0).toInt().toShort()
            phase += step
            if (phase > 2.0 * PI) phase -= 2.0 * PI
          }
          track.write(chunk, 0, chunk.size, AudioTrack.WRITE_BLOCKING)
          tick++
        }
      } catch (_: Exception) {
      } finally {
        try { track.stop(); track.release() } catch (_: Exception) {}
      }
    }
  }

  private fun stopSiren() {
    sirenRunning = false
    try { sirenThread?.interrupt() } catch (_: Exception) {}
    sirenThread = null
    mainHandler.post { btnSiren?.text = "Còi hú" }
  }

  private fun startMorse() {
    if (morseRunning) return
    morseRunning = true
    mainHandler.post {
      btnMorse?.text = "Tắt Morse"
      refreshNotification("Đèn Morse SOS đang nháy...")
    }
    val cm = getSystemService(Context.CAMERA_SERVICE) as? CameraManager ?: return
    val camId = try {
      cm.cameraIdList.firstOrNull { id ->
        cm.getCameraCharacteristics(id).get(android.hardware.camera2.CameraCharacteristics.FLASH_INFO_AVAILABLE) == true
      }
    } catch (_: Exception) { null } ?: run {
      morseRunning = false
      return
    }
    morseThread = thread(isDaemon = true, name = "OverlayMorse") {
      val pattern = longArrayOf(180, 180, 180, 180, 180, 420, 520, 180, 520, 180, 520, 420, 180, 180, 180, 180, 180, 1000)
      try {
        while (morseRunning) {
          for (i in pattern.indices) {
            if (!morseRunning) break
            try { cm.setTorchMode(camId, i % 2 == 0) } catch (_: Exception) {}
            Thread.sleep(pattern[i])
          }
        }
      } catch (_: InterruptedException) {
      } finally {
        try { cm.setTorchMode(camId, false) } catch (_: Exception) {}
      }
    }
  }

  private fun stopMorse() {
    morseRunning = false
    try { morseThread?.interrupt() } catch (_: Exception) {}
    morseThread = null
    mainHandler.post {
      btnMorse?.text = "Morse"
      refreshNotification("Nút SOS • PTK đang chạy ngầm")
    }
  }
}
