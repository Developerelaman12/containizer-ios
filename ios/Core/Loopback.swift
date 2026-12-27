import Foundation
#if canImport(Glibc)
import Glibc
#endif

/// Whether a VPN on this iPhone hands back what is sent to `address`. Only this way an app reaches the part of its own iPhone
/// that allows translated code. Any program that does so is good, whatever its name and its own address are.
enum Loopback {
    static let address = "10.7.0.1"

    /// The app knocks at a door of its own by way of the VPN. Blocks its thread, at most for `seconds`.
    static func works(_ address: String = address, within seconds: Double = 0.4) -> Bool {
        let door = Self.socket(), guest = Self.socket()
        defer { close(door); close(guest) }
        guard door >= 0, guest >= 0, var here = place("0.0.0.0", 0) else { return false }
        guard call(&here, { bind(door, $0, $1) }) == 0, listen(door, 4) == 0, let port = port(of: door) else { return false }
        guard var there = place(address, port), call(&there, { connect(guest, $0, $1) }) == 0 || errno == EINPROGRESS else { return false }

        let end = Date().addingTimeInterval(seconds)
        while true {
            var wait = pollfd(fd: door, events: Int16(POLLIN), revents: 0)
            let left = Int32(end.timeIntervalSinceNow * 1000)
            guard left > 0, poll(&wait, 1, left) > 0 else { return false }
            var from = sockaddr_in(), size = socklen_t(MemoryLayout<sockaddr_in>.size)
            let visit = withUnsafeMutablePointer(to: &from) {
                $0.withMemoryRebound(to: sockaddr.self, capacity: 1) { accept(door, $0, &size) }
            }
            guard visit >= 0 else { return false }
            close(visit)
            // Somebody else in the network may have knocked. The port of the app stays the same on the way.
            if UInt16(bigEndian: from.sin_port) == self.port(of: guest) { return true }
        }
    }

    private static func socket() -> Int32 {
        #if canImport(Glibc)
        let new = Glibc.socket(AF_INET, Int32(SOCK_STREAM.rawValue), 0)
        #else
        let new = Darwin.socket(AF_INET, SOCK_STREAM, 0)
        #endif
        if new >= 0 { _ = fcntl(new, F_SETFL, fcntl(new, F_GETFL) | O_NONBLOCK) }
        return new
    }

    private static func place(_ address: String, _ port: UInt16) -> sockaddr_in? {
        var place = sockaddr_in()
        #if !canImport(Glibc)
        place.sin_len = UInt8(MemoryLayout<sockaddr_in>.size)
        #endif
        place.sin_family = sa_family_t(AF_INET)
        place.sin_port = port.bigEndian
        return inet_pton(AF_INET, address, &place.sin_addr) == 1 ? place : nil
    }

    private static func call(_ place: inout sockaddr_in, _ body: (UnsafePointer<sockaddr>, socklen_t) -> Int32) -> Int32 {
        withUnsafePointer(to: &place) {
            $0.withMemoryRebound(to: sockaddr.self, capacity: 1) { body($0, socklen_t(MemoryLayout<sockaddr_in>.size)) }
        }
    }

    private static func port(of socket: Int32) -> UInt16? {
        var place = sockaddr_in(), size = socklen_t(MemoryLayout<sockaddr_in>.size)
        let result = withUnsafeMutablePointer(to: &place) {
            $0.withMemoryRebound(to: sockaddr.self, capacity: 1) { getsockname(socket, $0, &size) }
        }
        return result == 0 ? UInt16(bigEndian: place.sin_port) : nil
    }
}
