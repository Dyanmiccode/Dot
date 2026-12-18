/// AppKit only pushes status items to the left. A separate control to the
/// right of the spacer takes over while the leading control is off screen.
struct DotState {
    enum Mode { case expanded, collapsed, arranging }
    enum Mark { case dot, guide, empty }

    struct Slot: Equatable {
        let mark: Mark
        let width: Double

        static let dot = Slot(mark: .dot, width: 22)
        static let spare = Slot(mark: .empty, width: 1)
        static let guide = Slot(mark: .guide, width: 22)
        static let wide = Slot(mark: .empty, width: 10_000)
    }

    struct Layout: Equatable {
        let leading: Slot
        let spacer: Slot
        let trailing: Slot
    }

    private(set) var mode: Mode = .expanded
    var autoHide = false
    var menuOpen = false

    var layout: Layout {
        switch mode {
        case .expanded:
            return Layout(leading: .dot, spacer: .spare, trailing: .spare)
        case .collapsed:
            return Layout(leading: .spare, spacer: .wide, trailing: .dot)
        case .arranging:
            return Layout(leading: .dot, spacer: .guide, trailing: .spare)
        }
    }

    var shouldTimeOut: Bool {
        autoHide && !menuOpen && mode == .expanded
    }

    mutating func click() {
        mode = mode == .expanded ? .collapsed : .expanded
    }

    mutating func toggleArrangement() {
        mode = mode == .arranging ? .expanded : .arranging
    }

    mutating func timeOut(dragInProgress: Bool) {
        if shouldTimeOut && !dragInProgress { mode = .collapsed }
    }
}
