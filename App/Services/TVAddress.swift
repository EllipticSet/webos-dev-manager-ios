import Foundation

/// A TV's address as people type it: an IP address, or a hostname such as `lgwebostv.local`.
enum TVAddress {
  /// Leaves only the host of a pasted link, without its port or user, and drops the dot that can end a full hostname.
  static func normalized(_ text: String) -> String {
    var host = text.trimmingCharacters(in: .whitespacesAndNewlines)
    if let scheme = host.range(of: "://") { host = String(host[scheme.upperBound...]) }
    if let end = host.firstIndex(where: { "/?#".contains($0) }) { host = String(host[..<end]) }
    if let user = host.lastIndex(of: "@") { host = String(host[host.index(after: user)...]) }
    if host.hasPrefix("["), let bracket = host.firstIndex(of: "]") {
      // How links write an IPv6 address.
      host = String(host[host.index(after: host.startIndex)..<bracket])
    } else if let colon = host.firstIndex(of: ":"), colon == host.lastIndex(of: ":") {
      // More than one colon is an IPv6 address instead.
      host = String(host[..<colon])
    }
    if host.count > 1, host.hasSuffix(".") { host.removeLast() }
    return host
  }

  /// Looks up a hostname, preferring IPv4 as TVs don't always answer over IPv6. An IP address is
  /// returned as it is.
  static func ipAddress(for host: String) async throws -> String {
    try await withCheckedThrowingContinuation { continuation in
      // The lookup blocks its thread, for several seconds if nothing answers.
      DispatchQueue.global(qos: .userInitiated).async {
        if let address = lookUp(host, family: AF_INET) ?? lookUp(host, family: AF_INET6) {
          continuation.resume(returning: address)
        } else {
          continuation.resume(throwing: DeviceError.hostNotFound(host))
        }
      }
    }
  }

  private static func lookUp(_ host: String, family: Int32) -> String? {
    var hints = addrinfo()
    hints.ai_family = family
    hints.ai_socktype = SOCK_STREAM
    var result: UnsafeMutablePointer<addrinfo>?
    guard getaddrinfo(host, nil, &hints, &result) == 0, let info = result else { return nil }
    defer { freeaddrinfo(info) }
    var buffer = [CChar](repeating: 0, count: Int(NI_MAXHOST))
    guard
      getnameinfo(
        info.pointee.ai_addr, info.pointee.ai_addrlen, &buffer, socklen_t(buffer.count), nil, 0,
        NI_NUMERICHOST) == 0
    else { return nil }
    return String(cString: buffer)
  }
}
