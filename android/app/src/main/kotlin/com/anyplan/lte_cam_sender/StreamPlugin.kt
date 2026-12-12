package com.anyplan.lte_cam_sender

import android.os.Handler
import android.os.Looper
import io.flutter.embedding.engine.plugins.FlutterPlugin
import io.flutter.plugin.common.EventChannel
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel

/**
 * Android 송출 브리지.
 * 다음 단계: RootEncoder(SRT/RTMP) 연결.
 * 지금은 MethodChannel/EventChannel 골격 + 명시적 미구현 응답.
 */
class StreamPlugin : FlutterPlugin, MethodChannel.MethodCallHandler, EventChannel.StreamHandler {
  private lateinit var method: MethodChannel
  private lateinit var events: EventChannel
  private var sink: EventChannel.EventSink? = null
  private val main = Handler(Looper.getMainLooper())
  private var running = false

  override fun onAttachedToEngine(binding: FlutterPlugin.FlutterPluginBinding) {
    method = MethodChannel(binding.binaryMessenger, "com.anyplan.lte_cam_sender/stream")
    events = EventChannel(binding.binaryMessenger, "com.anyplan.lte_cam_sender/stream_events")
    method.setMethodCallHandler(this)
    events.setStreamHandler(this)
  }

  override fun onDetachedFromEngine(binding: FlutterPlugin.FlutterPluginBinding) {
    method.setMethodCallHandler(null)
    events.setStreamHandler(null)
  }

  override fun onMethodCall(call: MethodCall, result: MethodChannel.Result) {
    when (call.method) {
      "start" -> {
        val url = call.argument<String>("url") ?: ""
        // TODO: RootEncoder SRT Caller / RTMP publish
        running = false
        result.error(
          "not_implemented",
          "RootEncoder 연동 전입니다. url=$url — docs/native-setup.md 참고",
          null
        )
      }
      "stop" -> {
        running = false
        result.success(null)
      }
      "setMuted", "setBitrate" -> result.success(null)
      else -> result.notImplemented()
    }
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
}
