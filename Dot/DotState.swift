import Foundation
#if canImport(CoreGraphics)
import CoreGraphics
#endif

/// Only the spacer changes how much room is available for other apps.
/// The button on its right must remain reachable while the left side is hidden.
struct DotState {
    enum Mode { case expanded, collapsed, arranging }
    enum Mark { case dot, ring, guide, empty }

    struct Slot: Equatable {
        let mark: Mark
        let width: Double

        static let dot = Slot(mark: .dot, width: 22)
        static let ring = Slot(mark: .ring, width: 22)
        static let spare = Slot(mark: .empty, width: 1)
        static let guide = Slot(mark: .guide, width: 141)
    }

    struct Layout: Equatable {
        let leading: Slot
        let spacer: Slot
        let trailing: Slot
    }

    private(set) var mode: Mode = .expanded
    var autoHide = false
    var menuOpen = false
    var collapseWidth: Double = 10_000

    static func width(osMajor: Int, screens: [Double]) -> Double {
        guard osMajor >= 27 else { return 10_000 }
        // macOS 27 can discard a single item as wide as half a display.
        let smallest = screens.filter { $0.isFinite && $0 > 0 }.min() ?? 1440
        return max(1, (smallest * 0.48).rounded(.down))
    }

    /// A notch usually leaves less than half a display for status items. On
    /// wide displays split the request so each separate item stays under the cap.
    static func extraCount(osMajor: Int, width: Double, largestArea: Double) -> Int {
        guard osMajor >= 27, width > 0, largestArea.isFinite, largestArea > width else { return 0 }
        // At least the clock and Dot are already in the status area.
        let additional = ((largestArea - 64) / width).rounded(.up) - 1
        return Int(min(6, max(0, additional)))
    }

    /// Return indices from the expandable side to the clock side. The host
    /// may restore unrelated positions for items created in a known order.
    /// Overlapping, off-screen or missing frames cannot establish an order.
    static func controlOrder(_ frames: [CGRect?], rightToLeft: Bool = false) -> [Int]? {
        let rects = frames.compactMap { $0 }
        guard rects.count == frames.count, rects.count >= 3,
              rects.allSatisfy({ !$0.isEmpty && $0.origin != .zero &&
                  abs($0.midY - rects[0].midY) < 8 }) else { return nil }
        let order = rects.indices.sorted { rects[$0].minX < rects[$1].minX }
        for (left, right) in zip(order, order.dropFirst()) {
            guard rects[left].maxX <= rects[right].minX else { return nil }
        }
        return rightToLeft ? Array(order.reversed()) : order
    }

    /// Only the space between the leading dot and the block of blank controls
    /// belongs to the user. Icons inside the block can survive a collapse.
    static func splitBoundary(_ frames: [CGRect?], rightToLeft: Bool = false) -> Bool {
        guard let order = controlOrder(frames, rightToLeft: rightToLeft) else { return false }
        let block = order.dropFirst().compactMap { frames[$0] }
        return zip(block, block.dropFirst()).contains { a, b in
            let gap = rightToLeft ? a.minX - b.maxX : b.minX - a.maxX
            return gap >= 12
        }
    }

    mutating func hideAll() {
        mode = .collapsed
    }

    var layout: Layout {
        switch mode {
        case .expanded:
            return Layout(leading: .dot, spacer: .spare, trailing: .spare)
        case .collapsed:
            let wide = Slot(mark: .empty, width: collapseWidth)
            return Layout(leading: .spare, spacer: wide, trailing: .ring)
        case .arranging:
            return Layout(leading: .dot, spacer: .guide, trailing: .spare)
        }
    }

    var shouldTimeOut: Bool {
        autoHide && !menuOpen && mode == .expanded
    }

    // A click on the dot always toggles. An adjacent spacer says nothing
    // about icons further left. Only an explicit menu choice opens setup.
    mutating func click() {
        mode = mode == .collapsed ? .expanded : .collapsed
    }

    mutating func toggleArrangement() {
        mode = mode == .arranging ? .expanded : .arranging
    }

    mutating func timeOut(dragInProgress: Bool) {
        guard shouldTimeOut, !dragInProgress else { return }
        mode = .collapsed
    }
}
