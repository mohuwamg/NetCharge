import Darwin
import Foundation

public struct LocalIPAddress: Identifiable, Hashable {
    public let interface: String
    public let address: String
    public var id: String { "\(interface):\(address)" }
}

/// Reads assigned addresses locally. No DNS queries or external IP services.
public enum LocalIPMonitor {
    struct InterfaceAddress {
        let interface: String
        let address: String
        let flags: UInt32
    }

    public static func read() throws -> [LocalIPAddress] {
        var interfaces: UnsafeMutablePointer<ifaddrs>?
        guard getifaddrs(&interfaces) == 0 else {
            throw POSIXError(POSIXErrorCode(rawValue: errno) ?? .EIO)
        }
        defer { freeifaddrs(interfaces) }

        var candidates: [InterfaceAddress] = []
        var node = interfaces
        while let current = node {
            defer { node = current.pointee.ifa_next }
            guard let socketAddress = current.pointee.ifa_addr,
                  socketAddress.pointee.sa_family == UInt8(AF_INET) else { continue }
            var host = [CChar](repeating: 0, count: Int(NI_MAXHOST))
            guard getnameinfo(
                socketAddress, socklen_t(socketAddress.pointee.sa_len),
                &host, socklen_t(host.count), nil, 0, NI_NUMERICHOST
            ) == 0 else { continue }
            candidates.append(InterfaceAddress(
                interface: String(cString: current.pointee.ifa_name),
                address: String(cString: host), flags: current.pointee.ifa_flags
            ))
        }
        return select(candidates, preferredInterface: NetworkMonitor.primaryInterface())
    }

    static func select(_ candidates: [InterfaceAddress], preferredInterface: String?) -> [LocalIPAddress] {
        let addresses = candidates.compactMap { candidate -> LocalIPAddress? in
            let flags = Int32(bitPattern: candidate.flags)
            // Wi-Fi and Ethernet BSD interface names on macOS are en<number>.
            // Ignore VPN tunnels, VM bridges, peer-to-peer and loopback interfaces.
            let suffix = candidate.interface.dropFirst(2)
            guard candidate.interface.hasPrefix("en"), !suffix.isEmpty,
                  suffix.allSatisfy({ $0.isASCII && $0.isNumber }),
                  flags & IFF_UP != 0, flags & IFF_RUNNING != 0,
                  flags & IFF_LOOPBACK == 0,
                  isPrivateIPv4(candidate.address) else { return nil }
            return LocalIPAddress(interface: candidate.interface, address: candidate.address)
        }
        return Set(addresses).sorted { lhs, rhs in
            if (lhs.interface == preferredInterface) != (rhs.interface == preferredInterface) {
                return lhs.interface == preferredInterface
            }
            if lhs.interface != rhs.interface {
                return lhs.interface.localizedStandardCompare(rhs.interface) == .orderedAscending
            }
            return lhs.address.localizedStandardCompare(rhs.address) == .orderedAscending
        }
    }

    static func isPrivateIPv4(_ address: String) -> Bool {
        let parts = address.split(separator: ".", omittingEmptySubsequences: false)
        guard parts.count == 4 else { return false }
        var octets: [UInt8] = []
        for part in parts {
            guard !part.isEmpty, part.allSatisfy({ $0.isASCII && $0.isNumber }),
                  let value = UInt8(part) else { return false }
            octets.append(value)
        }
        return octets[0] == 10
            || (octets[0] == 172 && (16...31).contains(octets[1]))
            || (octets[0] == 192 && octets[1] == 168)
    }
}
