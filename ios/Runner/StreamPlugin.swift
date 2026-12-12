import AVFoundation
import Flutter
import HaishinKit
import SRTHaishinKit
import UIKit

/// iOS 송출: HaishinKit MediaMixer + SRT/RTMP publish (2.0.x)
/// Direct MediaMTX: SRT `publish:liveu` · RTMP path `vidiu`
public class StreamPlugin: NSObject, FlutterPlugin, FlutterStreamHandler {
  private var eventSink: FlutterEventSink?
  private var mixer: MediaMixer?
  private var srtConnection: SRTConnection?
  private var srtStream: SRTStream?
  private var rtmpConnection: RTMPConnection?
  private var rtmpStream: RTMPStream?
  private var startTask: Task<Void, Never>?
  private var muted = false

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
      start(call: call, result: result)
    case "stop":
      startTask?.cancel()
      startTask = nil
      Task { await stopInternal() }
      result(nil)
    case "setMuted":
      let args = call.arguments as? [String: Any]
      muted = args?["muted"] as? Bool ?? false
      Task { await applyMute() }
      result(nil)
    case "setBitrate":
      let args = call.arguments as? [String: Any]
      let kbps = args?["bitrateKbps"] as? Int ?? 0
      Task { await applyBitrate(kbps: kbps) }
      result(nil)
    default:
      result(FlutterMethodNotImplemented)
    }
  }

  private func start(call: FlutterMethodCall, result: @escaping FlutterResult) {
    let args = call.arguments as? [String: Any]
    let url = args?["url"] as? String ?? ""
    let protocolName = (args?["protocol"] as? String ?? "srt").lowercased()
    let width = args?["width"] as? Int ?? 854
    let height = args?["height"] as? Int ?? 480
    let fps = args?["fps"] as? Int ?? 30
    let bitrateKbps = args?["bitrateKbps"] as? Int ?? 800
    muted = args?["muted"] as? Bool ?? false

    guard !url.isEmpty else {
      result(
        FlutterError(code: "invalid_url", message: "송출 URL이 비어 있습니다", details: nil)
      )
      return
    }

    startTask?.cancel()
    startTask = Task { [weak self] in
      guard let self else { return }
      do {
        await self.stopInternal()
        try self.configureAudioSession()
        self.emit(["type": "state", "state": "connecting"])

        let mixer = MediaMixer()
        self.mixer = mixer
        await mixer.setFrameRate(Float64(fps))

        if !self.muted {
          try await mixer.attachAudio(AVCaptureDevice.default(for: .audio))
        }
        try await mixer.attachVideo(
          AVCaptureDevice.default(.builtInWideAngleCamera, for: .video, position: .back)
        )
        await mixer.startRunning()

        if protocolName == "rtmp" {
          try await self.startRtmp(
            url: url, mixer: mixer, width: width, height: height, bitrateKbps: bitrateKbps)
        } else {
          try await self.startSrt(
            url: url, mixer: mixer, width: width, height: height, bitrateKbps: bitrateKbps)
        }

        self.emit(["type": "state", "state": "streaming"])
        await MainActor.run { result(nil) }
      } catch is CancellationError {
        await MainActor.run { result(nil) }
      } catch {
        let code = Self.classify(error.localizedDescription)
        await self.stopInternal()
        self.emit(["type": "error", "code": code, "message": error.localizedDescription])
        await MainActor.run {
          result(FlutterError(code: code, message: error.localizedDescription, details: nil))
        }
      }
    }
  }

  private func startSrt(
    url: String, mixer: MediaMixer, width: Int, height: Int, bitrateKbps: Int
  ) async throws {
    // mode=caller 명시 (HaishinKit SRTSocketURL 기본과 동일, 쿼리 파싱 안정)
    var connectUrl = url
    if !connectUrl.contains("mode=") {
      connectUrl += connectUrl.contains("?") ? "&mode=caller" : "?mode=caller"
    }
    guard let uri = URL(string: connectUrl) else {
      throw StreamPluginError.invalidUrl
    }
    let connection = SRTConnection()
    let stream = SRTStream(connection: connection)
    srtConnection = connection
    srtStream = stream
    await applyVideoSettings(to: stream, width: width, height: height, bitrateKbps: bitrateKbps)
    await mixer.addOutput(stream)
    try await connection.connect(uri)
    await stream.publish()
  }

  private func startRtmp(
    url: String, mixer: MediaMixer, width: Int, height: Int, bitrateKbps: Int
  ) async throws {
    let parts = Self.splitRtmpUrl(url)
    let connection = RTMPConnection()
    let stream = RTMPStream(connection: connection)
    rtmpConnection = connection
    rtmpStream = stream
    await applyVideoSettings(to: stream, width: width, height: height, bitrateKbps: bitrateKbps)
    await mixer.addOutput(stream)
    _ = try await connection.connect(parts.connectUrl)
    _ = try await stream.publish(parts.streamName)
  }

  private func applyVideoSettings(
    to stream: some HKStream, width: Int, height: Int, bitrateKbps: Int
  ) async {
    var vs = await stream.videoSettings
    let w = max(160, width)
    let h = max(160, height)
    vs.videoSize = .init(width: CGFloat(w), height: CGFloat(h))
    vs.bitRate = max(200_000, bitrateKbps * 1000)
    await stream.setVideoSettings(vs)
  }

  private func applyBitrate(kbps: Int) async {
    let bps = max(200_000, kbps * 1000)
    if let stream = srtStream {
      var vs = await stream.videoSettings
      vs.bitRate = bps
      await stream.setVideoSettings(vs)
    }
    if let stream = rtmpStream {
      var vs = await stream.videoSettings
      vs.bitRate = bps
      await stream.setVideoSettings(vs)
    }
  }

  private func applyMute() async {
    guard let mixer else { return }
    if muted {
      try? await mixer.attachAudio(nil)
    } else {
      try? await mixer.attachAudio(AVCaptureDevice.default(for: .audio))
    }
  }

  private func stopInternal() async {
    if let stream = srtStream {
      await stream.close()
    }
    if let connection = srtConnection {
      await connection.close()
    }
    if let stream = rtmpStream {
      _ = try? await stream.close()
    }
    if let connection = rtmpConnection {
      _ = try? await connection.close()
    }
    if let mixer {
      await mixer.stopRunning()
    }
    srtStream = nil
    srtConnection = nil
    rtmpStream = nil
    rtmpConnection = nil
    mixer = nil
    emit(["type": "state", "state": "idle"])
  }

  private func configureAudioSession() throws {
    let session = AVAudioSession.sharedInstance()
    try session.setCategory(
      .playAndRecord, mode: .videoRecording, options: [.defaultToSpeaker, .allowBluetooth])
    try session.setActive(true)
  }

  /// MediaMTX path 규칙: 첫 path 세그먼트가 경로명.
  /// `rtmp://host:1935/vidiu` → connect `…/vidiu`, publish `cam`
  /// `rtmp://host:1935/live/t/vidiu` → connect `…/live/t`, publish `vidiu`
  static func splitRtmpUrl(_ raw: String) -> (connectUrl: String, streamName: String) {
    guard var comps = URLComponents(string: raw) else {
      return (raw, "cam")
    }
    let path = comps.path.trimmingCharacters(in: CharacterSet(charactersIn: "/"))
    let segments = path.split(separator: "/").map(String.init)
    if segments.isEmpty {
      comps.path = "/"
      return (comps.string ?? raw, "cam")
    }
    if segments.count == 1 {
      // Direct: /vidiu → app=vidiu, stream=cam (MediaMTX path = vidiu)
      comps.path = "/\(segments[0])"
      return (comps.string ?? raw, "cam")
    }
    let streamName = segments.last ?? "cam"
    let appPath = segments.dropLast().joined(separator: "/")
    comps.path = "/\(appPath)"
    return (comps.string ?? raw, streamName)
  }

  static func classify(_ msg: String) -> String {
    let m = msg.lowercased()
    if m.contains("auth") || m.contains("401") || m.contains("forbidden") { return "auth_failed" }
    if m.contains("timed out") || m.contains("timeout") || m.contains("not connected") {
      return "stream_timeout"
    }
    if m.contains("refused") || m.contains("econnrefused") || m.contains("blocked")
      || m.contains("could not connect")
    {
      return "port_blocked"
    }
    if m.contains("unreachable") || m.contains("no route") || m.contains("unknown host")
      || m.contains("enotfound") || m.contains("network is unreachable")
      || m.contains("local network")
    {
      return "host_unreachable"
    }
    return "unknown"
  }

  private func emit(_ map: [String: Any]) {
    DispatchQueue.main.async { self.eventSink?(map) }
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

private enum StreamPluginError: Error {
  case invalidUrl
}
