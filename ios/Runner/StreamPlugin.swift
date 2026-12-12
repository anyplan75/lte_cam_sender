import Flutter
import UIKit

/// iOS 송출 브리지.
/// 다음 단계: HaishinKit SRT/RTMP 연결.
/// 지금은 MethodChannel/EventChannel 골격 + 명시적 미구현 응답.
public class StreamPlugin: NSObject, FlutterPlugin, FlutterStreamHandler {
  private var eventSink: FlutterEventSink?
  private var running = false

  public static func register(with registrar: FlutterPluginRegistrar) {
    let method = FlutterMethodChannel(
      name: "com.anyplan.lte_cam_sender/stream",
      binaryMessenger: registrar.messenger()
    )
    let events = FlutterEventChannel(
      name: "com.anyplan.lte_cam_sender/stream_events",
      binaryMessenger: registrar.messenger()
    )
    let instance = StreamPlugin()
    registrar.addMethodCallDelegate(instance, channel: method)
    events.setStreamHandler(instance)
  }

  public func handle(_ call: FlutterMethodCall, result: @escaping FlutterResult) {
    switch call.method {
    case "start":
      let args = call.arguments as? [String: Any]
      let url = args?["url"] as? String ?? ""
      // TODO: HaishinKit SRT Caller / RTMP
      running = false
      result(
        FlutterError(
          code: "not_implemented",
          message: "HaishinKit 연동 전입니다. url=\(url) — docs/native-setup.md 참고",
          details: nil
        )
      )
    case "stop":
      running = false
      result(nil)
    case "setMuted", "setBitrate":
      result(nil)
    default:
      result(FlutterMethodNotImplemented)
    }
  }

  public func onListen(withArguments arguments: Any?, eventSink events: @escaping FlutterEventSink)
    -> FlutterError?
  {
    eventSink = events
    return nil
  }

  public func onCancel(withArguments arguments: Any?) -> FlutterError? {
    eventSink = nil
    return nil
  }
}
