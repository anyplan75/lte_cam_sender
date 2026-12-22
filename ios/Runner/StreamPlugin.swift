import AVFoundation
import Flutter
import HaishinKit
import SRTHaishinKit
import UIKit

/// iOS 송출: HaishinKit MediaMixer + SRT/RTMP publish (2.0.x)
/// 외부 Relay(폰): SRT UDP 8890 — `publish:live/<tenant>/<path>:<user>:<pass>`
/// RTMP는 외부 LTE에서 쓰지 않음(셀룰러 opened→EOF). 미리보기: MTHKView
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
  private var statusWatchTask: Task<Void, Never>?
  private var reconnectTask: Task<Void, Never>?
  private var muted = false
  private var previewRunning = false
  private var publishing = false
  /// 사용자가 GO LIVE 유지 중이면 끊겨도 자동 재연결
  private var wantLive = false
  private var liveUrl = ""
  private var liveProtocol = "rtmp"
  private var liveWidth = 854
  private var liveHeight = 480
  private var liveFps = 30
  private var liveBitrateKbps = 800
  private var reconnectAttempt = 0
  /// LIVE 중 백그라운드 재연결용
  private var bgTask = UIBackgroundTaskIdentifier.invalid
  private var lifecycleObservers: [NSObjectProtocol] = []
  /// 지면 기준 기기 회전 → 송출 영상 방향
  private var currentVideoOrientation: AVCaptureVideoOrientation = .portrait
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
    instance.observeAppLifecycle()
    instance.observeDeviceOrientation()

    let factory = PreviewViewFactory(messenger: registrar.messenger())
    registrar.register(factory, withId: "com.anyplan.lte_cam_sender/preview")
  }

  deinit {
    for obs in lifecycleObservers {
      NotificationCenter.default.removeObserver(obs)
    }
    endBackgroundTask()
    setIdleTimerDisabled(false)
  }

  /// GO LIVE 중 화면 꺼짐(idle sleep) 금지 — 절전은 사용자가 LIVE 종료 후에만
  private func setIdleTimerDisabled(_ disabled: Bool) {
    DispatchQueue.main.async {
      UIApplication.shared.isIdleTimerDisabled = disabled
    }
  }

  private func beginBackgroundTask() {
    endBackgroundTask()
    bgTask = UIApplication.shared.beginBackgroundTask(withName: "lte-cam-live") { [weak self] in
      self?.endBackgroundTask()
    }
  }

  private func endBackgroundTask() {
    guard bgTask != .invalid else { return }
    UIApplication.shared.endBackgroundTask(bgTask)
    bgTask = .invalid
  }

  private func observeDeviceOrientation() {
    UIDevice.current.beginGeneratingDeviceOrientationNotifications()
    lifecycleObservers.append(
      NotificationCenter.default.addObserver(
        forName: UIDevice.orientationDidChangeNotification, object: nil, queue: .main
      ) { [weak self] _ in
        self?.applyDeviceOrientation()
      }
    )
    applyDeviceOrientation()
  }

  /// 세로/가로(지면 기준)로 캡처·인코드 크기를 맞춤
  private func applyDeviceOrientation() {
    guard let mapped = DeviceUtil.videoOrientation(by: UIDevice.current.orientation) else { return }
    currentVideoOrientation = mapped
    Task { await self.syncOrientationToPipeline() }
  }

  private func encodedSize() -> (Int, Int) {
    let longSide = max(liveWidth, liveHeight)
    let shortSide = min(liveWidth, liveHeight)
    switch currentVideoOrientation {
    case .portrait, .portraitUpsideDown:
      return (shortSide, longSide)
    default:
      return (longSide, shortSide)
    }
  }

  private func syncOrientationToPipeline() async {
    if let mixer {
      await mixer.setVideoOrientation(currentVideoOrientation)
    }
    let size = encodedSize()
    if let stream = srtStream {
      await applyVideoSettings(to: stream, width: size.0, height: size.1, bitrateKbps: liveBitrateKbps)
    }
    if let stream = rtmpStream {
      await applyVideoSettings(to: stream, width: size.0, height: size.1, bitrateKbps: liveBitrateKbps)
    }
  }

  private func observeAppLifecycle() {
    let center = NotificationCenter.default
    lifecycleObservers.append(
      center.addObserver(
        forName: UIApplication.didBecomeActiveNotification, object: nil, queue: .main
      ) { [weak self] _ in
        self?.onBecameActive()
      }
    )
    lifecycleObservers.append(
      center.addObserver(
        forName: UIApplication.willEnterForegroundNotification, object: nil, queue: .main
      ) { [weak self] _ in
        self?.onBecameActive()
      }
    )
    lifecycleObservers.append(
      center.addObserver(
        forName: UIApplication.didEnterBackgroundNotification, object: nil, queue: .main
      ) { [weak self] _ in
        self?.onEnteredBackground()
      }
    )
  }

  private func onBecameActive() {
    guard wantLive else { return }
    setIdleTimerDisabled(true)
    // 락스크린/백그라운드에서 끊긴 뒤 복귀 시 즉시 재연결
    if !publishing {
      scheduleAutoReconnect(reason: "foreground_resume", forceImmediate: true)
    } else {
      // 연결은 살아 있어도 감시 루프가 멈췄을 수 있음
      if liveProtocol == "srt", statusWatchTask == nil {
        watchSrtConnected()
      } else if liveProtocol == "rtmp", statusWatchTask == nil {
        watchRtmpStatus()
      }
    }
  }

  private func onEnteredBackground() {
    guard wantLive else { return }
    beginBackgroundTask()
    // 오디오 세션 유지 → UIBackgroundModes audio 로 송출 지속
    try? configureAudioSession()
  }

  public func handle(_ call: FlutterMethodCall, result: @escaping FlutterResult) {
    switch call.method {
    case "startPreview":
      startPreview(result: result)
    case "stopPreview":
      previewTask?.cancel()
      previewTask = nil
      cancelLiveTasks()
      wantLive = false
      setIdleTimerDisabled(false)
      endBackgroundTask()
      Task { await stopAllInternal() }
      result(nil)
    case "start":
      start(call: call, result: result)
    case "stop":
      // 송출만 중지 · 미리보기는 유지
      wantLive = false
      setIdleTimerDisabled(false)
      endBackgroundTask()
      cancelLiveTasks()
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

  private func cancelLiveTasks() {
    startTask?.cancel()
    startTask = nil
    statusWatchTask?.cancel()
    statusWatchTask = nil
    reconnectTask?.cancel()
    reconnectTask = nil
    statsTask?.cancel()
    statsTask = nil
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

    liveUrl = url
    liveProtocol = protocolName
    liveWidth = width
    liveHeight = height
    liveFps = fps
    liveBitrateKbps = bitrateKbps
    wantLive = true
    reconnectAttempt = 0
    setIdleTimerDisabled(true)
    beginBackgroundTask()

    LocalNetworkProbe.trigger()
    cancelLiveTasks()
    startTask = Task { [weak self] in
      guard let self else { return }
      do {
        try await self.publishOnce()
        await MainActor.run { result(nil) }
      } catch is CancellationError {
        await MainActor.run { result(nil) }
      } catch {
        self.wantLive = false
        self.setIdleTimerDisabled(false)
        self.endBackgroundTask()
        let code = Self.classify(error.localizedDescription)
        await self.stopPublishInternal(keepPreview: true)
        self.emit(["type": "error", "code": code, "message": error.localizedDescription])
        await MainActor.run {
          result(FlutterError(code: code, message: error.localizedDescription, details: nil))
        }
      }
    }
  }

  /// 한 번 연결·게시. 성공 시 상태 감시·통계 시작.
  private func publishOnce() async throws {
    await stopPublishInternal(keepPreview: true)
    try configureAudioSession()
    emit(["type": "state", "state": reconnectAttempt > 0 ? "reconnecting" : "connecting"])

    try await ensureMixerRunning(attachAudio: !muted)
    guard let mixer else {
      throw StreamPluginError.invalidUrl
    }
    await mixer.setFrameRate(Float64(liveFps))
    await mixer.setVideoOrientation(currentVideoOrientation)
    await bindPreviewToMixer()
    let size = encodedSize()

    if liveProtocol == "rtmp" {
      try await startRtmp(
        url: liveUrl, mixer: mixer, width: size.0, height: size.1,
        bitrateKbps: liveBitrateKbps)
      watchRtmpStatus()
    } else {
      try await startSrt(
        url: liveUrl, mixer: mixer, width: size.0, height: size.1,
        bitrateKbps: liveBitrateKbps)
      watchSrtConnected()
    }

    publishing = true
    reconnectAttempt = 0
    startStatsLoop()
    emit(["type": "state", "state": "streaming"])
  }

  private func watchRtmpStatus() {
    statusWatchTask?.cancel()
    guard let connection = rtmpConnection else { return }
    statusWatchTask = Task { [weak self] in
      guard let self else { return }
      // 연결 status + 1초 폴링(소켓 RST는 status 전에 올 수 있음)
      await withTaskGroup(of: Void.self) { group in
        group.addTask {
          for await event in await connection.status {
            if Task.isCancelled || !self.wantLive { return }
            let code = event.code
            let closed =
              code == RTMPConnection.Code.connectClosed.rawValue
              || code == RTMPConnection.Code.connectFailed.rawValue
              || code == RTMPConnection.Code.connectIdleTimeOut.rawValue
              || code == RTMPConnection.Code.connectAppshutdown.rawValue
            if closed {
              self.scheduleAutoReconnect(reason: code)
              return
            }
          }
        }
        group.addTask {
          try? await Task.sleep(nanoseconds: 2_000_000_000)
          while !Task.isCancelled && self.wantLive {
            let connected = await connection.connected
            if !connected {
              self.scheduleAutoReconnect(reason: "rtmp_disconnected")
              return
            }
            try? await Task.sleep(nanoseconds: 1_000_000_000)
          }
        }
        await group.next()
        group.cancelAll()
      }
    }
  }

  /// SRT는 status 스트림이 약해서 connected 폴링으로 끊김을 감지합니다.
  private func watchSrtConnected() {
    statusWatchTask?.cancel()
    guard let connection = srtConnection else { return }
    statusWatchTask = Task { [weak self] in
      guard let self else { return }
      // 연결 안정화 여유
      try? await Task.sleep(nanoseconds: 2_000_000_000)
      while !Task.isCancelled && self.wantLive {
        let ok = await connection.connected
        if !ok {
          self.scheduleAutoReconnect(reason: "srt_disconnected")
          return
        }
        try? await Task.sleep(nanoseconds: 1_000_000_000)
      }
    }
  }

  private func scheduleAutoReconnect(reason: String, forceImmediate: Bool = false) {
    guard wantLive else { return }
    if reconnectTask != nil {
      if forceImmediate {
        reconnectTask?.cancel()
        reconnectTask = nil
      } else {
        return
      }
    }
    publishing = false
    statsTask?.cancel()
    statsTask = nil
    statusWatchTask?.cancel()
    statusWatchTask = nil
    beginBackgroundTask()
    if forceImmediate {
      reconnectAttempt = 0
    }
    reconnectAttempt += 1
    // 포그라운드 복귀는 즉시, 그 외 1회차 0.5s → 이후 1·2·4·8s
    let sec: Double
    if forceImmediate {
      sec = 0.15
    } else {
      sec = reconnectAttempt == 1 ? 0.5 : Double(min(8, 1 << min(reconnectAttempt - 1, 3)))
    }
    let delayNs = UInt64(sec * 1_000_000_000)
    emit([
      "type": "state",
      "state": "reconnecting",
      "message": "재연결 \(reconnectAttempt) · \(reason)",
    ])
    reconnectTask = Task { [weak self] in
      guard let self else { return }
      try? await Task.sleep(nanoseconds: delayNs)
      self.reconnectTask = nil
      guard !Task.isCancelled, self.wantLive else { return }
      do {
        try await self.publishOnce()
      } catch is CancellationError {
        // ignore
      } catch {
        // 계속 재시도 (사용자가 정지할 때까지)
        if self.wantLive {
          self.scheduleAutoReconnect(reason: error.localizedDescription)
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
      await m.setVideoOrientation(currentVideoOrientation)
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

  /// MediaMTX SRT Caller 게시.
  /// URL 예: `srt://host:8890?streamid=publish:live/<tenant>/<path>:<user>:<pass>&latency=500&mode=caller`
  private func startSrt(
    url: String, mixer: MediaMixer, width: Int, height: Int, bitrateKbps: Int
  ) async throws {
    // libsrt/MediaMTX는 streamid query를 decode하지 않음 → %3A/%2F 원문이면 invalid stream ID
    let connectUrl = Self.srtUrlWithDecodedStreamId(url)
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

  /// percent-encoded streamid 를 디코드한 SRT URL 문자열로 재조립 (mode=caller 보장)
  static func srtUrlWithDecodedStreamId(_ url: String) -> String {
    guard var comps = URLComponents(string: url) else {
      return url.contains("mode=") ? url : (url.contains("?") ? "\(url)&mode=caller" : "\(url)?mode=caller")
    }
    var items = comps.queryItems ?? []
    if let idx = items.firstIndex(where: { $0.name == "streamid" }), let raw = items[idx].value {
      // queryItems 값은 이미 디코드됨. 재설정하면 absoluteString 에 % 없이 들어감.
      items[idx] = URLQueryItem(name: "streamid", value: raw)
    }
    if !items.contains(where: { $0.name == "mode" }) {
      items.append(URLQueryItem(name: "mode", value: "caller"))
    }
    comps.queryItems = items
    return comps.url?.absoluteString ?? url
  }

  private func startRtmp(
    url: String, mixer: MediaMixer, width: Int, height: Int, bitrateKbps: Int
  ) async throws {
    let parts = Self.splitRtmpUrl(url)
    // MediaMTX는 E-RTMP fourCcList 등을 싫어해 연결을 바로 끊는 경우가 있음
    // (HaishinKit 문서: 미지원 서버는 fourCcList/videoFourCcInfoMap/audioFourCcInfoMap=nil).
    // LTE 왕복이 길 수 있어 requestTimeout도 여유 있게. chunk는 셀룰러 MTU 대비 작게.
    let connection = RTMPConnection(
      fourCcList: nil,
      videoFourCcInfoMap: nil,
      audioFourCcInfoMap: nil,
      capsEx: 0,
      requestTimeout: 15_000,
      chunkSize: 4096
    )
    let stream = RTMPStream(connection: connection)
    rtmpConnection = connection
    rtmpStream = stream
    await applyVideoSettings(to: stream, width: width, height: height, bitrateKbps: bitrateKbps)
    await mixer.addOutput(stream)
    _ = try await connection.connect(parts.connectUrl)
    // HaishinKit 권장: stream key는 publish()에. nil은 "중지"이므로 빈 문자열 금지.
    _ = try await stream.publish(parts.streamName)
  }

  private func applyVideoSettings(
    to stream: some HKStream, width: Int, height: Int, bitrateKbps: Int
  ) async {
    var vs = await stream.videoSettings
    let w = max(160, width)
    let h = max(160, height)
    // Wi‑Fi Direct: 과도 비트레이트는 MediaMTX 큐 적체·Cam RST(~20초)를 키움 → 상한
    let cappedKbps = min(max(bitrateKbps, 400), 2000)
    vs.videoSize = .init(width: CGFloat(w), height: CGFloat(h))
    vs.bitRate = cappedKbps * 1000
    // 키프레임 1초 — Bridge BGRA 디코드·재연결 시 빠른 IDR
    vs.maxKeyFrameIntervalDuration = 1
    vs.bitRateMode = .average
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

  /// RTMP는 `RTMPStream.info.byteCount`, SRT는 `SRTConnection.performanceData.mbpsSendRate`.
  private func startStatsLoop() {
    statsTask?.cancel()
    statsTask = Task { [weak self] in
      var lastBytes = 0
      while let self, !Task.isCancelled {
        try? await Task.sleep(nanoseconds: 1_000_000_000)
        guard self.publishing else { continue }
        if let connection = self.srtConnection {
          // SRTStream에는 RTMP식 info가 없음 → 연결 performanceData 사용
          if let perf = await connection.performanceData {
            self.emit(["type": "stats", "bitrateMbps": perf.mbpsSendRate])
          }
        } else if let stream = self.rtmpStream {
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
    statusWatchTask?.cancel()
    statusWatchTask = nil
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

    // wantLive면 재연결 중이라 preview 상태로 올리지 않음(UI가 LIVE 유지)
    if keepPreview {
      if !wantLive {
        emit(["type": "state", "state": previewRunning ? "preview" : "idle"])
      }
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
    // LIVE·백그라운드 유지를 위해 녹음 카테고리 활성 (UIBackgroundModes audio)
    try session.setCategory(
      .playAndRecord,
      mode: .videoRecording,
      options: [.defaultToSpeaker, .allowBluetooth, .mixWithOthers]
    )
    try session.setActive(true, options: [])
  }

  /// MediaMTX + HaishinKit RTMP 경로 (OBS Studio와 동일)
  /// - connect: `rtmp://host:port/live/<tenant>` (app 경로만)
  /// - publish: `cam?user=…&pass=…` (stream key + 인증 쿼리)
  /// - Direct 단층: `rtmp://host/iphone` → connect `/`, publish `iphone`
  ///
  /// 이전(connect에 path 전체 + publish `""`)은 ffmpeg는 되지만, HaishinKit·셀룰러에서
  /// MediaMTX가 connect 직후 EOF로 끊는 경우가 많음(서버 로그: opened→EOF, auth 로그 없음).
  static func splitRtmpUrl(_ raw: String) -> (connectUrl: String, streamName: String) {
    guard var comps = URLComponents(string: raw) else {
      return (raw, "cam")
    }
    let segments = comps.path.split(separator: "/").map(String.init).filter { !$0.isEmpty }
    let query = comps.percentEncodedQuery
    // 인증은 MediaMTX/OBS처럼 stream key 쪽에 붙인다.
    comps.percentEncodedQuery = nil

    if segments.isEmpty {
      comps.path = "/"
      let stream = query.map { "cam?\($0)" } ?? "cam"
      return (comps.string ?? raw, stream)
    }

    if segments.count == 1 {
      comps.path = "/"
      let name = segments[0]
      let stream = query.map { "\(name)?\($0)" } ?? name
      return (comps.string ?? raw, stream)
    }

    let app = segments.dropLast().joined(separator: "/")
    let key = segments.last!
    comps.path = "/\(app)"
    let stream = query.map { "\(key)?\($0)" } ?? key
    return (comps.string ?? raw, stream)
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
