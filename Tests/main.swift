import Foundation
#if canImport(CoreGraphics)
import CoreGraphics
#endif

var checks = 0
func check(_ condition: Bool, _ message: String) {
    checks += 1
    if !condition { fatalError(message) }
}

func verifySlots(_ state: DotState) {
    let layout = state.layout
    let slots = [layout.leading, layout.spacer, layout.trailing]
    check(slots.filter { $0.mark == .dot || $0.mark == .ring }.count == 1, "Exactly one dot")
    check((layout.trailing == .ring) == (state.mode == .collapsed), "Reveal control location")
    check((layout.leading == .dot) == (state.mode != .collapsed), "Leading control location")
    check((layout.spacer.width == state.collapseWidth) == (state.mode == .collapsed), "Spacer width")
    check((layout.spacer.mark == .guide) == (state.mode == .arranging), "Temporary guide only")
    check((layout.spacer == .spare) == (state.mode == .expanded), "No divider when expanded")
}

for os in [13, 14, 15, 26] {
    check(DotState.width(osMajor: os, screens: [1512, 3440]) == 10_000, "Legacy width")
}
for width: Double in [1024, 1280, 1440, 1470, 1512, 1728, 1920, 2560, 3440] {
    let request = DotState.width(osMajor: 27, screens: [3840, width])
    check(request < width / 2, "macOS 27 drops over-wide status items")
    check(request > width * 0.45, "Should fill the available area on a notched Mac")
    check(request == DotState.width(osMajor: 27, screens: [width, 3840]), "Screen order")
}
check(DotState.width(osMajor: 27, screens: []) < 720, "Fallback during display change")
check(DotState.width(osMajor: 27, screens: [0, .nan, .infinity, 1512]) == 725, "Invalid displays")
check(DotState.extraCount(osMajor: 26, width: 10_000, largestArea: 12_000) == 0, "No legacy extras")
check(DotState.extraCount(osMajor: 27, width: 705, largestArea: 650) == 0, "Built-in notch")
check(DotState.extraCount(osMajor: 27, width: 705, largestArea: 1470) == 1, "No notch")
check(DotState.extraCount(osMajor: 27, width: 705, largestArea: 2560) == 3, "Wide monitor")
check(DotState.extraCount(osMajor: 27, width: 705, largestArea: 0) == 0, "Screen change")
check(DotState.extraCount(osMajor: 27, width: 705, largestArea: 10_000) == 6, "Bounded extras")
var modern = DotState()
modern.collapseWidth = DotState.width(osMajor: 27, screens: [1470])
modern.click()
check(modern.layout.spacer.width == 705 && modern.layout.trailing == .ring, "13-inch Mac")
modern.collapseWidth = DotState.width(osMajor: 27, screens: [1470, 1280])
check(modern.layout.spacer.width == 614, "Recalculate while collapsed")
modern.click()
check(modern.layout.leading == .dot && modern.layout.spacer == .spare, "Restore on second click")

func frame(_ x: CGFloat, width: CGFloat = 20) -> CGRect {
    CGRect(x: x, y: 800, width: width, height: 24)
}
// Observed on macOS 27.0.1. In creation order the reveal slot was at
// x=740, the spacer at x=804 and the leading button at x=654.
let reversed = [frame(740, width: 17), frame(804, width: 17), frame(654, width: 38)]
check(DotState.controlOrder(reversed) == [2, 0, 1], "Use rightmost control to reveal")
check(DotState.controlOrder(reversed, rightToLeft: true) == [1, 0, 2], "RTL")
check(DotState.controlOrder([frame(740), frame(804), frame(770), frame(654)]) == [3,0,2,1], "Extra")
check(DotState.controlOrder([frame(20), frame(40), frame(60)]) == [0,1,2], "Adjacent")
check(DotState.controlOrder([frame(50), frame(50), frame(20)]) == nil, "Placeholder")
check(DotState.controlOrder([nil, frame(50), frame(70)]) == nil, "No window yet")
check(DotState.controlOrder([frame(10), .zero, .zero]) == nil, "Unplaced")
// A notched 1710pt display. The gap after the leading dot is intentional.
// A gap between the spacer and the reveal ring left several apps visible.
let split: [CGRect?] = [frame(1220, width: 17), frame(1490, width: 17), frame(1080, width: 38)]
check(DotState.splitBoundary(split), "Detect icons between spacer and ring")
check(!DotState.splitBoundary([frame(1080), frame(1470), frame(1490)]), "Keep the intended group")
check(!DotState.splitBoundary([frame(1080), frame(1470), frame(1499)]), "Allow small padding")
check(DotState.splitBoundary([frame(1080), frame(1290), frame(1470), frame(1490)]), "Split extra")
check(DotState.splitBoundary([frame(120), frame(320), frame(610)], rightToLeft: true), "RTL split")
check(!DotState.splitBoundary([frame(120), frame(140), frame(610)], rightToLeft: true), "RTL adjacent")
check(!DotState.splitBoundary([nil, frame(1220), frame(1490)]), "Wait for all frames")
check(!DotState.splitBoundary([frame(10), frame(100), frame(100)]), "Ignore duplicate frames")
check(DotState.extraCount(osMajor: 27, width: 820, largestArea: 760) == 0, "Notched display")
var full = DotState()
full.hideAll()
full.hideAll()
check(full.mode == .collapsed, "Hide all stays collapsed")
full.click()
check(full.mode == .expanded, "Click to recover all")
modern.toggleArrangement()
modern.click()
check(modern.mode == .collapsed, "Dot hides directly while arranging")
modern.click()
modern.autoHide = true
modern.timeOut(dragInProgress: false)
check(modern.mode == .collapsed, "Geometry cannot veto collapse")

var state = DotState()
check(state.mode == .expanded, "Launch expanded")
verifySlots(state)
state.timeOut(dragInProgress: false)
check(state.mode == .expanded, "Auto-hide defaults to off")
state.click()
check(state.mode == .collapsed, "First click collapses")
verifySlots(state)
state.click()
check(state.mode == .expanded, "Second click reveals")
state.autoHide = true
check(state.shouldTimeOut, "Auto-hide arms when expanded")
state.menuOpen = true
state.timeOut(dragInProgress: false)
check(state.mode == .expanded && !state.shouldTimeOut, "Menu pauses auto-hide")
state.menuOpen = false
state.timeOut(dragInProgress: true)
check(state.mode == .expanded && state.shouldTimeOut, "Drag defers auto-hide")
state.timeOut(dragInProgress: false)
check(state.mode == .collapsed && !state.shouldTimeOut, "Auto-hide disarms on collapse")
state.toggleArrangement()
verifySlots(state)
state.timeOut(dragInProgress: false)
check(state.mode == .arranging && !state.shouldTimeOut, "Arrangement suspends timer")
state.toggleArrangement()
check(state.mode == .expanded && state.shouldTimeOut, "Arrow ends arrangement")
state.toggleArrangement()
state.toggleArrangement()
check(state.mode == .expanded, "Menu can finish arrangement")
state.autoHide = false
check(!state.shouldTimeOut, "Switching off disarms the timer")

for _ in 0..<100 {
    state.click()
    verifySlots(state)
}
check(state.mode == .expanded, "Rapid clicks preserve parity")
print("Passed " + String(checks) + " Dot state checks")
