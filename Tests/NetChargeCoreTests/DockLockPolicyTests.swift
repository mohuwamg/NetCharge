import XCTest
@testable import NetChargeCore

final class DockLockPolicyTests: XCTestCase {
    private let primary = DockDisplay(id: "main", name: "Main", bounds: CGRect(x: 0, y: 0, width: 1440, height: 900))
    private let external = DockDisplay(id: "external", name: "External", bounds: CGRect(x: -1920, y: -300, width: 1920, height: 1080))

    func testOnlyOtherDisplayBottomEdgeIsAdjusted() {
        let displays = [primary, external]
        XCTAssertEqual(correct(CGPoint(x: -500, y: 779), displays), CGPoint(x: -500, y: 775))
        XCTAssertNil(correct(CGPoint(x: -500, y: 776), displays))
        XCTAssertNil(correct(CGPoint(x: 500, y: 899), displays))
        XCTAssertNil(correct(CGPoint(x: -1919, y: 100), displays))
        XCTAssertNil(correct(CGPoint(x: -500, y: -299), displays))
        XCTAssertNil(correct(CGPoint(x: 2000, y: 899), displays))
    }

    func testSelectionUsesIdentityRatherThanScreenOrder() {
        let point = CGPoint(x: 500, y: 899)
        XCTAssertEqual(
            DockLockPolicy.correctedLocation(for: point, displays: [external, primary], targetID: "external"),
            CGPoint(x: 500, y: 895)
        )
        XCTAssertNil(DockLockPolicy.correctedLocation(
            for: CGPoint(x: -500, y: 779), displays: [primary, external], targetID: "external"
        ))
    }

    func testMissingTargetAndSingleDisplayLeaveCursorAlone() {
        XCTAssertNil(correct(CGPoint(x: -500, y: 779), [external]))
        XCTAssertNil(DockLockPolicy.correctedLocation(
            for: CGPoint(x: 500, y: 899), displays: [primary, external], targetID: "unplugged"
        ))
    }

    func testStackedDisplayBoundaryBelongsToLowerDisplay() {
        let lower = DockDisplay(id: "lower", name: "Lower", bounds: CGRect(x: 0, y: 900, width: 1440, height: 900))
        XCTAssertNil(correct(CGPoint(x: 500, y: 900), [primary, lower]))
        XCTAssertEqual(correct(CGPoint(x: 500, y: 1799), [primary, lower]), CGPoint(x: 500, y: 1795))
    }

    func testCanMoveDownFromNonSelectedDisplayToSelectedDisplay() {
        let upper = DockDisplay(id: "upper", name: "Upper", bounds: CGRect(x: 0, y: -900, width: 1440, height: 900))
        XCTAssertNil(correct(CGPoint(x: 500, y: -1), [primary, upper]))
    }

    func testPartiallySharedEdgeOnlyBlocksExposedSection() {
        let upper = DockDisplay(id: "upper", name: "Upper", bounds: CGRect(x: -500, y: -900, width: 1440, height: 900))
        XCTAssertNil(correct(CGPoint(x: 500, y: -1), [primary, upper]))
        XCTAssertEqual(correct(CGPoint(x: -250, y: -1), [primary, upper]), CGPoint(x: -250, y: -5))
    }

    private func correct(_ point: CGPoint, _ displays: [DockDisplay]) -> CGPoint? {
        DockLockPolicy.correctedLocation(for: point, displays: displays, targetID: "main")
    }
}
