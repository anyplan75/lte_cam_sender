import AVFoundation
import Flutter
import HaishinKit
import SRTHaishinKit
import UIKit

/// iOS 송출: HaishinKit MediaMixer + SRT/RTMP publish (2.0.x)
/// Direct MediaMTX: SRT `publish:liveu` · RTMP path `vidiu` / `iphone`
/// 미리보기: MTHKView PlatformView (GO LIVE 전에도 카메라 표시)
public class StreamPlugin: NSObject, FlutterPlugin, FlutterStreamHandler {
  private var eventSink: FlutterEventSink?
  private var mixer: MediaMixer?
  private var previewView: MTHKView?
  private var srtConnection: SRTConnection?
  private var srtStream: SRTStream?
  private var rtmpConnection: RTMPConnection?
  private var rtmpStream: RTMPStream?
  private var startTask: Task<Void, Never>?
  private var previewTask: Task<Void, Never>?
  private var statsTask: Task<Void, Never>?
  private var muted = false
  private var previewRunning = false
  private var publishing = false
  /// PlatformView 가 붙일 미리보기 (플러그인 싱글톤)
  static weak var shared: StreamPlugin?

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
    StreamPlugin.shared = instance
    registrar.addMethodCallDelegate(instance, channel: method)
    events.setStreamHandler(instance)

    let factory = PreviewViewFactory(messenger: registrar.messenger())
    registrar.register(factory, withId: "com.anyplan.lte_cam_sender/preview")
  }

  public func handle(_ call: FlutterMethodCall, result: @escaping FlutterResult) {
    switch call.method {
    case "startPreview":
      startPreview(result: result)
    case "stopPreview":
      previewTask?.cancel()
      previewTask = nil
      startTask?.cancel()
      startTask = nil
      Task { await stopAllInternal() }
      result(nil)
    case "start":
      start(call: call, result: result)
    case "stop":
      // 송출만 중지 · 미리보기는 유지
      startTask?.cancel()
      startTask = nil
      Task { await stopPublishInternal(keepPreview: true) }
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
    case "probeLocalNetwork":
      LocalNetworkProbe.trigger()
      result(nil)
    default:
      result(FlutterMethodNotImplemented)
    }
  }

  /// Flutter PlatformView 가 생성된 MTHKView 를 믹서에 연결
  func attachPreviewView(_ view: MTHKView) {
    previewView = view
    view.videoGravity = .resizeAspectFill
    Task { await bindPreviewToMixer() }
  }

  func detachPreviewView(_ view: MTHKView) {
    if previewView === view {
      previewView = nil
    }
    Task {
      if let mixer {
        await mixer.removeOutput(view)
      }
    }
  }

  private func startPreview(result: @escaping FlutterResult) {
    LocalNetworkProbe.trigger()
    previewTask?.cancel()
    previewTask = Task { [weak self] in
      guard let self else { return }
      do {
        try self.configureAudioSession()
        try await self.ensureMixerRunning(attachAudio: false)
        await self.bindPreviewToMixer()
        self.previewRunning = true
        self.emit(["type": "state", "state": "preview"])
        await MainActor.run { result(nil) }
      } catch is CancellationError {
        await MainActor.run { result(nil) }
      } catch {
        let code = Self.classify(error.localizedDescription)
        self.emit(["type": "error", "code": code, "message": error.localizedDescription])
        await MainActor.run {
          result(FlutterError(code: code, message: error.localizedDescription, details: nil))
        }
      }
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

    LocalNetworkProbe.trigger()
    startTask?.cancel()
    startTask = Task { [weak self] in
      guard let self else { return }
      do {
        // 기존 송출만 정리 (미리보기 유지)
        await self.stopPublishInternal(keepPreview: true)
        try self.configureAudioSession()
        self.emit(["type": "state", "state": "connecting"])

        try await self.ensureMixerRunning(attachAudio: !self.muted)
        guard let mixer = self.mixer else {
          throw StreamPluginError.invalidUrl
        }
        await mixer.setFrameRate(Float64(fps))
        await self.bindPreviewToMixer()

        if protocolName == "rtmp" {
          try await self.startRtmp(
            url: url, mixer: mixer, width: width, height: height, bitrateKbps: bitrateKbps)
        } else {
          try await self.startSrt(
            url: url, mixer: mixer, width: width, height: height, bitrateKbps: bitrateKbps)
        }

        self.publishing = true
        self.startStatsLoop()
        self.emit(["type": "state", "state": "streaming"])
        await MainActor.run { result(nil) }
      } catch is CancellationError {
        await MainActor.run { result(nil) }
      } catch {
        let code = Self.classify(error.localizedDescription)
        await self.stopPublishInternal(keepPreview: true)
        self.emit(["type": "error", "code": code, "message": error.localizedDescription])
        await MainActor.run {
          result(FlutterError(code: code, message: error.localizedDescription, details: nil))
        }
      }
    }
  }

  private func ensureMixerRunning(attachAudio: Bool) async throws {
    if mixer == nil {
      let m = MediaMixer()
      mixer = m
      try await m.attachVideo(
        AVCaptureDevice.default(.builtInWideAngleCamera, for: .video, position: .back)
      )
      await m.startRunning()
      previewRunning = true
    }
    guard let mixer else { return }
    if attachAudio && !muted {
      try await mixer.attachAudio(AVCaptureDevice.default(for: .audio))
    }
  }

  private func bindPreviewToMixer() async {
    guard let mixer, let previewView else { return }
    await mixer.addOutput(previewView)
  }

  private func startSrt(
    url: String, mixer: MediaMixer, width: Int, height: Int, bitrateKbps: Int
  ) async throws {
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
    // MediaMTX: stream key 비움. HaishinKit에서 nil은 "중지"이므로 빈 문자열을 보냄.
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

  /// HaishinKit RTMPStream.info.byteCount → Flutter 통계(Mbps). 없으면 UI가 항상 0.0.
  private func startStatsLoop() {
    statsTask?.cancel()
    statsTask = Task { [weak self] in
      var lastBytes = 0
      while let self, !Task.isCancelled {
        try? await Task.sleep(nanoseconds: 1_000_000_000)
        guard self.publishing else { continue }
        if let stream = self.rtmpStream {
          let info = await stream.info
          let total = info.byteCount
          let delta = max(0, total - lastBytes)
          lastBytes = total
          let mbps = (Double(delta) * 8.0) / 1_000_000.0
          self.emit(["type": "stats", "bitrateMbps": mbps])
        }
      }
    }
  }

  private func stopPublishInternal(keepPreview: Bool) async {
    statsTask?.cancel()
    statsTask = nil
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
    srtStream = nil
    srtConnection = nil
    rtmpStream = nil
    rtmpConnection = nil
    publishing = false

    if keepPreview {
      emit(["type": "state", "state": previewRunning ? "preview" : "idle"])
      return
    }
    await stopAllInternal()
  }

  private func stopAllInternal() async {
    await stopPublishInternal(keepPreview: true)
    if let previewView, let mixer {
      await mixer.removeOutput(previewView)
    }
    if let mixer {
      await mixer.stopRunning()
    }
    mixer = nil
    previewRunning = false
    publishing = false
    emit(["type": "state", "state": "idle"])
  }

  private func configureAudioSession() throws {
    let session = AVAudioSession.sharedInstance()
    try session.setCategory(
      .playAndRecord, mode: .videoRecording, options: [.defaultToSpeaker, .allowBluetooth])
    try session.setActive(true)
  }

  /// MediaMTX RTMP 경로 규칙 (OBS와 동일)
  /// - URL path 전체가 MediaMTX path. Stream key는 비움.
  /// - Direct: `rtmp://host:1935/iphone` → connect 그 URL, publish `""`
  /// - Relay: `rtmp://host:1935/live/t/vidiu?user&pass` → connect 그 URL(쿼리 유지), publish `""`
  /// - 예전 nginx식(connect `/` + publish path)은 MediaMTX에서 path가 안 맞거나 거절됨.
  static func splitRtmpUrl(_ raw: String) -> (connectUrl: String, streamName: String) {
    guard var comps = URLComponents(string: raw) else {
      return (raw, "")
    }
    let trimmed = comps.path.trimmingCharacters(in: CharacterSet(charactersIn: "/"))
    if trimmed.isEmpty {
      comps.path = "/"
      return (comps.string ?? raw, "iphone")
    }
    // path 세그먼트는 모두 connect URL에 남기고, publish 이름은 빈 문자열(OBS Stream key 비움).
    comps.path = "/\(trimmed)"
    return (comps.string ?? raw, "")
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

// MARK: - PlatformView (카메라 미리보기)

final class PreviewViewFactory: NSObject, FlutterPlatformViewFactory {
  private let messenger: FlutterBinaryMessenger

  init(messenger: FlutterBinaryMessenger) {
    self.messenger = messenger
    super.init()
  }

  func createArgsCodec() -> (any FlutterMessageCodec & NSObjectProtocol) {
    FlutterStandardMessageCodec.sharedInstance()
  }

  func create(
    withFrame frame: CGRect,
    viewIdentifier viewId: Int64,
    arguments args: Any?
  ) -> any FlutterPlatformView {
    PreviewPlatformView(frame: frame)
  }
}

final class PreviewPlatformView: NSObject, FlutterPlatformView {
  private let mthk: MTHKView

  init(frame: CGRect) {
    mthk = MTHKView(frame: frame)
    mthk.videoGravity = .resizeAspectFill
    mthk.autoresizingMask = [.flexibleWidth, .flexibleHeight]
    super.init()
    StreamPlugin.shared?.attachPreviewView(mthk)
  }

  func view() -> UIView {
    mthk
  }

  deinit {
    StreamPlugin.shared?.detachPreviewView(mthk)
  }
}

private enum StreamPluginError: Error {
  case invalidUrl
}
