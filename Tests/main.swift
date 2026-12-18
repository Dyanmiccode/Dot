var checks = 0
func check(_ condition: Bool, _ message: String) {
    checks += 1
    if !condition { fatalError(message) }
}

func verifySlots(_ state: DotState) {
    let layout = state.layout
    let slots = [layout.leading, layout.spacer, layout.trailing]
    check(slots.filter { $0.mark == .dot }.count == 1, "Exactly one dot")
    check((layout.trailing == .dot) == (state.mode == .collapsed), "Reveal control location")
    check((layout.leading == .dot) == (state.mode != .collapsed), "Leading control location")
    check((layout.spacer.width == 10_000) == (state.mode == .collapsed), "Spacer width")
    check((layout.spacer.mark == .guide) == (state.mode == .arranging), "Temporary guide only")
    check((layout.spacer == .spare) == (state.mode == .expanded), "No divider when expanded")
}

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
state.click()
check(state.mode == .expanded && state.shouldTimeOut, "Click ends arrangement")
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
