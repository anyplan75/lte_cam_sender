package com.anyplan.lte_cam_sender

import android.app.Activity
import android.content.Context
import android.content.res.Configuration
import android.os.Handler
import android.os.Looper
import android.view.Surface
import android.view.WindowManager
import com.pedro.common.ConnectChecker
import com.pedro.common.VideoCodec
import com.pedro.library.rtmp.RtmpCamera2
import com.pedro.library.srt.SrtCamera2
import io.flutter.embedding.engine.plugins.FlutterPlugin
import io.flutter.embedding.engine.plugins.activity.ActivityAware
import io.flutter.embedding.engine.plugins.activity.ActivityPluginBinding
import io.flutter.plugin.common.EventChannel
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel

/**
 * Android 송출: RootEncoder SrtCamera2 / RtmpCamera2
 */
class StreamPlugin : FlutterPlugin, ActivityAware, MethodChannel.MethodCallHandler,
  EventChannel.StreamHandler, ConnectChecker {
  private lateinit var method: MethodChannel
  private lateinit var events: EventChannel
  private lateinit var appContext: Context
  private var activity: Activity? = null
  private var sink: EventChannel.EventSink? = null
  private val main = Handler(Looper.getMainLooper())

  private var srt: SrtCamera2? = null
  private var rtmp: RtmpCamera2? = null
  private var protocol: String = "srt"
  private var muted: Boolean = false
  private var pendingResult: MethodChannel.Result? = null
  private var startSucceeded = false
  private var wantLive = false

  override fun onAttachedToEngine(binding: FlutterPlugin.FlutterPluginBinding) {
    appContext = binding.applicationContext
    method = MethodChannel(binding.binaryMessenger, "com.anyplan.lte_cam_sender/stream")
    events = EventChannel(binding.binaryMessenger, "com.anyplan.lte_cam_sender/stream_events")
    method.setMethodCallHandler(this)
    events.setStreamHandler(this)
  }

  override fun onDetachedFromEngine(binding: FlutterPlugin.FlutterPluginBinding) {
    stopInternal()
    method.setMethodCallHandler(null)
    events.setStreamHandler(null)
  }

  override fun onAttachedToActivity(binding: ActivityPluginBinding) {
    activity = binding.activity
    if (wantLive) setKeepScreenOn(true)
  }

  override fun onDetachedFromActivityForConfigChanges() {
    activity = null
  }

  override fun onReattachedToActivityForConfigChanges(binding: ActivityPluginBinding) {
    activity = binding.activity
    if (wantLive) setKeepScreenOn(true)
  }

  override fun onDetachedFromActivity() {
    activity = null
  }

  /** GO LIVE 중 화면 유지 */
  private fun setKeepScreenOn(on: Boolean) {
    main.post {
      val win = activity?.window ?: return@post
      if (on) {
        win.addFlags(WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON)
      } else {
        win.clearFlags(WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON)
      }
    }
  }

  override fun onMethodCall(call: MethodCall, result: MethodChannel.Result) {
    when (call.method) {
      "startPreview", "stopPreview", "probeLocalNetwork" -> {
        // iOS 미리보기/로컬망 프로브. Android는 GO LIVE 시 OpenGL 프리뷰와 함께 기동.
        result.success(null)
      }
      "start" -> start(call, result)
      "stop" -> {
        wantLive = false
        setKeepScreenOn(false)
        stopInternal()
        result.success(null)
      }
      "setMuted" -> {
        muted = call.argument<Boolean>("muted") ?: false
        try {
          if (muted) {
            srt?.disableAudio()
            rtmp?.disableAudio()
          } else {
            srt?.enableAudio()
            rtmp?.enableAudio()
          }
        } catch (_: Exception) {
        }
        result.success(null)
      }
      "setBitrate" -> {
        val kbps = call.argument<Int>("bitrateKbps") ?: return result.success(null)
        val bps = kbps * 1024
        try {
          srt?.setVideoBitrateOnFly(bps)
          rtmp?.setVideoBitrateOnFly(bps)
        } catch (_: Exception) {
        }
        result.success(null)
      }
      else -> result.notImplemented()
    }
  }

  private fun start(call: MethodCall, result: MethodChannel.Result) {
    val url = call.argument<String>("url") ?: ""
    protocol = (call.argument<String>("protocol") ?: "srt").lowercase()
    var width = call.argument<Int>("width") ?: 1280
    var height = call.argument<Int>("height") ?: 720
    val portrait =
      (activity?.resources?.configuration?.orientation ?: Configuration.ORIENTATION_PORTRAIT) ==
        Configuration.ORIENTATION_PORTRAIT
    // 지면 기준: 세로면 짧은 변×긴 변, 가로면 긴 변×짧은 변
    if (portrait) {
      val shortSide = minOf(width, height)
      val longSide = maxOf(width, height)
      width = shortSide
      height = longSide
    } else {
      val shortSide = minOf(width, height)
      val longSide = maxOf(width, height)
      width = longSide
      height = shortSide
    }
    val rotation = when (activity?.windowManager?.defaultDisplay?.rotation ?: Surface.ROTATION_0) {
      Surface.ROTATION_90 -> 90
      Surface.ROTATION_180 -> 180
      Surface.ROTATION_270 -> 270
      else -> 0
    }
    val fps = call.argument<Int>("fps") ?: 30
    val bitrateKbps = call.argument<Int>("bitrateKbps") ?: 4000
    val codec = (call.argument<String>("codec") ?: "h264").lowercase()
    muted = call.argument<Boolean>("muted") ?: false

    if (url.isBlank()) {
      result.error("invalid_url", "송출 URL이 비어 있습니다", null)
      return
    }

    stopInternal()
    pendingResult = result
    startSucceeded = false
    wantLive = true
    setKeepScreenOn(true)

    try {
      val bitrate = bitrateKbps * 1024
      if (protocol == "rtmp") {
        val cam = RtmpCamera2(appContext, this)
        rtmp = cam
        if (codec == "hevc" || codec == "h265") {
          cam.setVideoCodec(VideoCodec.H265)
        } else {
          cam.setVideoCodec(VideoCodec.H264)
        }
        if (!cam.prepareVideo(width, height, fps, bitrate, 1, rotation)) {
          failStart("prepare_video", "비디오 인코더 준비 실패")
          return
        }
        if (!muted && !cam.prepareAudio()) {
          failStart("prepare_audio", "오디오 인코더 준비 실패")
          return
        }
        cam.startStream(url)
      } else {
        val cam = SrtCamera2(appContext, this)
        srt = cam
        if (codec == "hevc" || codec == "h265") {
          cam.setVideoCodec(VideoCodec.H265)
        } else {
          cam.setVideoCodec(VideoCodec.H264)
        }
        if (!cam.prepareVideo(width, height, fps, bitrate, 1, rotation)) {
          failStart("prepare_video", "비디오 인코더 준비 실패")
          return
        }
        if (!muted && !cam.prepareAudio()) {
          failStart("prepare_audio", "오디오 인코더 준비 실패")
          return
        }
        cam.startStream(url)
      }
      emit(mapOf("type" to "state", "state" to "connecting"))
      // 연결 성공/실패는 ConnectChecker 콜백에서 pendingResult 완료
      main.postDelayed({
        if (!startSucceeded && pendingResult != null) {
          // 아직 콜백 없으면 타임아웃으로 간주하지 않고 connecting 유지 — RootEncoder가 곧 응답
        }
      }, 100)
    } catch (e: Exception) {
      failStart(classifyNative(e.message ?: e.toString()), e.message ?: "start 실패")
    }
  }

  private fun stopInternal() {
    try {
      srt?.stopStream()
    } catch (_: Exception) {
    }
    try {
      rtmp?.stopStream()
    } catch (_: Exception) {
    }
    srt = null
    rtmp = null
    if (!wantLive) setKeepScreenOn(false)
    emit(mapOf("type" to "state", "state" to "idle"))
  }

  private fun failStart(code: String, message: String) {
    val r = pendingResult
    pendingResult = null
    wantLive = false
    setKeepScreenOn(false)
    stopInternal()
    emit(mapOf("type" to "error", "code" to code, "message" to message))
    r?.error(code, message, null)
  }

  private fun completeStartOk() {
    startSucceeded = true
    val r = pendingResult
    pendingResult = null
    emit(mapOf("type" to "state", "state" to "streaming"))
    r?.success(null)
  }

  // --- ConnectChecker ---
  override fun onConnectionStarted(url: String) {
    emit(mapOf("type" to "state", "state" to "connecting", "url" to url))
  }

  override fun onConnectionSuccess() {
    completeStartOk()
  }

  override fun onConnectionFailed(reason: String) {
    val code = classifyNative(reason)
    val r = pendingResult
    pendingResult = null
    stopInternal()
    emit(mapOf("type" to "error", "code" to code, "message" to reason))
    r?.error(code, reason, null)
  }

  override fun onNewBitrate(bitrate: Long) {
    val mbps = bitrate.toDouble() / 1_000_000.0
    emit(mapOf("type" to "stats", "bitrateMbps" to mbps))
  }

  override fun onDisconnect() {
    emit(mapOf("type" to "state", "state" to "idle"))
  }

  override fun onAuthError() {
    val reason = "authentication failed"
    val r = pendingResult
    pendingResult = null
    stopInternal()
    emit(mapOf("type" to "error", "code" to "auth_failed", "message" to reason))
    r?.error("auth_failed", reason, null)
  }

  override fun onAuthSuccess() {
    // RTMP auth OK — connection success follows
  }

  override fun onListen(arguments: Any?, events: EventChannel.EventSink?) {
    sink = events
  }

  override fun onCancel(arguments: Any?) {
    sink = null
  }

  private fun emit(map: Map<String, Any?>) {
    main.post { sink?.success(map) }
  }

  companion object {
    fun classifyNative(msg: String): String {
      val m = msg.lowercase()
      return when {
        m.contains("auth") || m.contains("401") || m.contains("forbidden") -> "auth_failed"
        m.contains("timed out") || m.contains("timeout") -> "stream_timeout"
        m.contains("refused") || m.contains("econnrefused") || m.contains("blocked") -> "port_blocked"
        m.contains("unreachable") || m.contains("no route") || m.contains("unknown host") ||
          m.contains("enotfound") || m.contains("network is unreachable") -> "host_unreachable"
        else -> "unknown"
      }
    }
  }
}
