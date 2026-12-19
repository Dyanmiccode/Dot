import Foundation
#if canImport(CoreGraphics)
import CoreGraphics
#endif

/// Only the spacer changes how much room is available for other apps.
/// The button on its right must remain reachable while the left side is hidden.
struct DotState {
    enum Mode { case expanded, collapsed, arranging }
    enum Mark { case dot, ring, guide, empty }
    enum Placement { case populated, empty, reversed, unknown }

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

    // Read only Dot's own windows. At launch and on newer system menu bars,
    // AppKit can temporarily return duplicate, missing or unplaced frames.
    static func placement(leading: CGRect?, spacer: CGRect?, trailing: CGRect?,
                          rightToLeft: Bool = false) -> Placement {
        guard let leading, let spacer, let trailing else { return .unknown }
        let frames = [leading, spacer, trailing]
        guard frames.allSatisfy({ !$0.isEmpty && $0.origin != .zero }),
              abs(leading.midY - spacer.midY) < 8,
              abs(spacer.midY - trailing.midY) < 8,
              !spacer.intersects(trailing), !leading.intersects(spacer),
              !leading.intersects(trailing) else { return .unknown }
        let direction: CGFloat = rightToLeft ? -1 : 1
        guard (trailing.midX - spacer.midX) * direction > 0,
              (spacer.midX - leading.midX) * direction > 0 else { return .reversed }
        let gap = rightToLeft ? leading.minX - spacer.maxX : spacer.minX - leading.maxX
        return gap < 12 ? .empty : .populated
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

    mutating func click(placement: Placement = .unknown) {
        if mode != .expanded {
            mode = .expanded
        } else if placement == .empty || placement == .reversed {
            mode = .arranging
        } else {
            mode = .collapsed
        }
    }

    mutating func toggleArrangement() {
        mode = mode == .arranging ? .expanded : .arranging
    }

    mutating func timeOut(dragInProgress: Bool, placement: Placement = .unknown) {
        guard shouldTimeOut, !dragInProgress,
              placement != .empty, placement != .reversed else { return }
        mode = .collapsed
    }
}
