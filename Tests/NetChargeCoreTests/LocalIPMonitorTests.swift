import Darwin
import XCTest
@testable import NetChargeCore

final class LocalIPMonitorTests: XCTestCase {
    func testPrivateIPv4RangesAndBoundaries() {
        for address in ["10.0.0.1", "10.255.255.254", "172.16.0.1", "172.31.255.254", "192.168.1.22"] {
            XCTAssertTrue(LocalIPMonitor.isPrivateIPv4(address), address)
        }
        for address in ["172.15.255.255", "172.32.0.1", "192.169.1.1", "123.180.240.115",
                        "127.0.0.1", "169.254.1.2", "100.64.0.1", "0.0.0.0", "::1",
                        "192.168.1.256", "192.168.1", "192.168..1", "192.168.1.-1"] {
            XCTAssertFalse(LocalIPMonitor.isPrivateIPv4(address), address)
        }
    }

    func testInactiveVirtualLoopbackAndPublicAddressesAreExcluded() {
        let active = UInt32(IFF_UP | IFF_RUNNING)
        let candidates: [LocalIPMonitor.InterfaceAddress] = [
            .init(interface: "en0", address: "192.168.1.22", flags: active),
            .init(interface: "en1", address: "10.0.0.2", flags: UInt32(IFF_UP)),
            .init(interface: "en2", address: "10.0.0.3", flags: UInt32(IFF_RUNNING)),
            .init(interface: "en3", address: "10.0.0.4", flags: active | UInt32(IFF_LOOPBACK)),
            .init(interface: "en4", address: "123.180.240.115", flags: active),
            .init(interface: "en5", address: "169.254.1.2", flags: active),
            .init(interface: "utun0", address: "10.0.0.5", flags: active),
            .init(interface: "bridge100", address: "192.168.64.1", flags: active),
            .init(interface: "awdl0", address: "10.0.0.6", flags: active),
            .init(interface: "lo0", address: "127.0.0.1", flags: active)
        ]
        let selected = LocalIPMonitor.select(candidates, preferredInterface: "utun0")
        XCTAssertEqual(selected.map(\.address), ["192.168.1.22"])
    }

    func testMultipleConnectionsAreDeduplicatedAndPrimaryComesFirst() {
        let active = UInt32(IFF_UP | IFF_RUNNING)
        let wifi = LocalIPMonitor.InterfaceAddress(interface: "en0", address: "192.168.1.22", flags: active)
        let ethernet = LocalIPMonitor.InterfaceAddress(interface: "en7", address: "10.0.0.8", flags: active)
        let result = LocalIPMonitor.select([wifi, ethernet, wifi], preferredInterface: "en7")
        XCTAssertEqual(result.map(\.interface), ["en7", "en0"])
        XCTAssertEqual(LocalIPMonitor.select([ethernet, wifi], preferredInterface: nil).map(\.interface), ["en0", "en7"])
        XCTAssertTrue(LocalIPMonitor.select([], preferredInterface: nil).isEmpty)
    }

    func testReadingLocalInterfacesDoesNotReturnPublicAddresses() throws {
        let result = try LocalIPMonitor.read()
        XCTAssertEqual(result.count, Set(result).count)
        XCTAssertTrue(result.allSatisfy { LocalIPMonitor.isPrivateIPv4($0.address) })
    }
}
