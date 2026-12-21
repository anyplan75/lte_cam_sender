import Foundation
import Network

/// iOS 로컬 네트워크 권한 다이얼로그를 확실히 띄우기 위한 프로브.
/// - Info.plist: `NSLocalNetworkUsageDescription` + `NSBonjourServices`에 `_lte-cam-sender._tcp` 필수
/// - TN3179: link-local IPv6 UDP connect
/// - Nonstrict 방식: 같은 타입으로 NWListener 광고 + NWBrowser 검색
enum LocalNetworkProbe {
  /// Bonjour 서비스 타입 (Info.plist NSBonjourServices 와 동일해야 함)
  static let bonjourType = "_lte-cam-sender._tcp"

  private static var browser: NWBrowser?
  private static var listener: NWListener?
  private static var probing = false

  /// 메인 큐에서 권한 프롬프트 유도. 이미 진행 중이면 무시.
  static func trigger() {
    if Thread.isMainThread {
      start()
    } else {
      DispatchQueue.main.async { start() }
    }
  }

  private static func start() {
    guard !probing else { return }
    probing = true

    // 1) Apple TN3179: UDP connect → 트래픽 없이 알림 유도
    triggerUdpLinkLocal()

    // 2) Bonjour advertise + browse (리스너·브라우저가 서로를 찾을 때 권한 확정)
    startBonjourPreflight()

    // 잠시 유지 후 정리 (다이얼로그는 시스템이 띄움)
    DispatchQueue.main.asyncAfter(deadline: .now() + 8) {
      stopBonjourPreflight()
      probing = false
    }
  }

  // MARK: - Bonjour listener + browser

  private static func startBonjourPreflight() {
    stopBonjourPreflight()

    do {
      let lwParams = NWParameters.tcp
      let listener = try NWListener(using: lwParams)
      listener.service = NWListener.Service(
        name: "LTECam-\(UUID().uuidString.prefix(8))",
        type: bonjourType
      )
      // 필수: 미설정 시 POSIX 22
      listener.newConnectionHandler = { conn in
        conn.cancel()
      }
      listener.stateUpdateHandler = { _ in }
      listener.start(queue: .main)
      self.listener = listener
    } catch {
      // 리스너 실패해도 UDP·브라우저로 계속
    }

    let browseParams = NWParameters()
    browseParams.includePeerToPeer = true
    let browser = NWBrowser(for: .bonjour(type: bonjourType, domain: nil), using: browseParams)
    browser.stateUpdateHandler = { _ in }
    browser.browseResultsChangedHandler = { _, _ in }
    browser.start(queue: .main)
    self.browser = browser
  }

  private static func stopBonjourPreflight() {
    browser?.cancel()
    browser = nil
    listener?.cancel()
    listener = nil
  }

  // MARK: - TN3179 UDP link-local

  private static func triggerUdpLinkLocal() {
    let addresses = selectedLinkLocalIPv6Addresses()
    for address in addresses {
      let sock6 = socket(AF_INET6, SOCK_DGRAM, 0)
      guard sock6 >= 0 else { continue }
      defer { close(sock6) }
      var addr = address
      withUnsafePointer(to: &addr) { sa6 in
        sa6.withMemoryRebound(to: sockaddr.self, capacity: 1) { sa in
          _ = connect(sock6, sa, socklen_t(sa.pointee.sa_len))
        }
      }
    }
  }

  private static func selectedLinkLocalIPv6Addresses() -> [sockaddr_in6] {
    let r1 = (0..<8).map { _ in UInt8.random(in: 0...255) }
    let r2 = (0..<8).map { _ in UInt8.random(in: 0...255) }
    return Array(
      ipv6AddressesOfBroadcastCapableInterfaces()
        .filter { isIPv6AddressLinkLocal($0) }
        .map { var addr = $0; addr.sin6_port = UInt16(9).bigEndian; return addr }
        .map {
          [
            setIPv6LinkLocalAddressHostPart(of: $0, to: r1),
            setIPv6LinkLocalAddressHostPart(of: $0, to: r2),
          ]
        }
        .joined()
    )
  }

  private static func setIPv6LinkLocalAddressHostPart(
    of address: sockaddr_in6, to hostPart: [UInt8]
  ) -> sockaddr_in6 {
    precondition(hostPart.count == 8)
    var result = address
    withUnsafeMutableBytes(of: &result.sin6_addr) { buf in
      buf[8...].copyBytes(from: hostPart)
    }
    return result
  }

  private static func isIPv6AddressLinkLocal(_ address: sockaddr_in6) -> Bool {
    address.sin6_addr.__u6_addr.__u6_addr8.0 == 0xfe
      && (address.sin6_addr.__u6_addr.__u6_addr8.1 & 0xc0) == 0x80
  }

  private static func ipv6AddressesOfBroadcastCapableInterfaces() -> [sockaddr_in6] {
    var result: [sockaddr_in6] = []
    var ifaddrList: UnsafeMutablePointer<ifaddrs>?
    guard getifaddrs(&ifaddrList) == 0, let first = ifaddrList else { return [] }
    defer { freeifaddrs(ifaddrList) }

    var cursor: UnsafeMutablePointer<ifaddrs>? = first
    while let ptr = cursor {
      let ifa = ptr.pointee
      defer { cursor = ifa.ifa_next }
      guard (ifa.ifa_flags & UInt32(IFF_BROADCAST)) != 0 || (ifa.ifa_flags & UInt32(IFF_MULTICAST)) != 0
      else { continue }
      guard let sa = ifa.ifa_addr, sa.pointee.sa_family == UInt8(AF_INET6) else { continue }
      var addr = sockaddr_in6()
      memcpy(&addr, sa, MemoryLayout<sockaddr_in6>.size)
      result.append(addr)
    }
    return result
  }
}
