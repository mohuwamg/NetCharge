import CoreGraphics
import Foundation

/// Display bounds use Quartz global coordinates (origin at the main display's top left).
public struct DockDisplay: Identifiable, Equatable {
    public let id: String
    public let name: String
    public let bounds: CGRect

    public init(id: String, name: String, bounds: CGRect) {
        self.id = id
        self.name = name
        self.bounds = bounds
    }
}

public enum DockLockPolicy {
    /// Keep ordinary movement intact, adjusting only the bottom three points of
    /// another display. Never block an entire edge or move across display boundaries.
    public static func correctedLocation(
        for point: CGPoint, displays: [DockDisplay], targetID: String
    ) -> CGPoint? {
        guard displays.count > 1,
              displays.contains(where: { $0.id == targetID }),
              let display = displays.first(where: { $0.bounds.contains(point) }),
              display.id != targetID,
              display.bounds.height > 5,
              point.y >= display.bounds.maxY - 3 else { return nil }

        // Shared seams are passages to another monitor, not Dock trigger edges.
        // Preserve them even when the screens overlap only along part of this edge.
        let belowEdge = CGPoint(x: point.x, y: display.bounds.maxY + 0.5)
        guard !displays.contains(where: {
            $0.id != display.id && $0.bounds.contains(belowEdge)
        }) else { return nil }

        return CGPoint(x: point.x, y: display.bounds.maxY - 5)
    }
}
