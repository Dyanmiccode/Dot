import AppKit
import ServiceManagement

@main
@MainActor
enum DotMain {
    static func main() {
        let app = NSApplication.shared
        let delegate = AppDelegate()
        app.setActivationPolicy(.accessory)
        app.delegate = delegate
        withExtendedLifetime(delegate) { app.run() }
    }
}

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    private let defaultsKey = "autoHideAfterFiveSeconds"
    private var state = DotState()
    private var timer: Timer?

    private let pairedKey = "pairedBoundary"
    private var boundaryPrefix: String {
        UserDefaults.standard.bool(forKey: pairedKey) ? "Dot.Paired." : "Dot."
    }

    // Create right to left, then let macOS remember Command-drag positions.
    // Keep the objects in creation order separately from their display roles.
    // Assigning roles never removes a status item or moves another app.
    private var controls: [NSStatusItem] = []
    private var ordered: [NSStatusItem] = []
    private var leading: NSStatusItem { ordered[0] }
    private var trailing: NSStatusItem { ordered[ordered.count - 1] }
    private var spacer: NSStatusItem { ordered[ordered.count - 2] }
    private var extensionsForWideScreens: ArraySlice<NSStatusItem> {
        ordered.dropFirst().dropLast(2)
    }

    private lazy var dot = symbol("circle.fill", size: 11)
    private lazy var ring = symbol("circle", size: 11)
    private lazy var guide = symbol("chevron.left", size: 11)

    func applicationDidFinishLaunching(_ notification: Notification) {
        state.autoHide = UserDefaults.standard.bool(forKey: defaultsKey)
        NotificationCenter.default.addObserver(
            self, selector: #selector(screensChanged),
            name: NSApplication.didChangeScreenParametersNotification, object: nil
        )
        #if DOT_MENU_TEST
        if ProcessInfo.processInfo.arguments.contains("--legacy-layout") {
            seedLegacyLayout()
        }
        #endif
        installControls()
        #if DOT_MENU_TEST
        Task { @MainActor in await exerciseDot() }
        #endif
    }

    private func installBoundary() {
        // AppKit normally adds *all* new items on the left. Give the boundary
        // and reveal control a right-edge starting position on a fresh install.
        // Only touch our own keys. Existing Command-drag positions take priority.
        let defaults = UserDefaults.standard
        for (name, position) in [(boundaryPrefix + "Reveal", 1), (boundaryPrefix + "Spacer", 2)] {
            let key = "NSStatusItem Preferred Position " + name
            if defaults.object(forKey: key) == nil { defaults.set(position, forKey: key) }
        }
        controls = [makeItem(boundaryPrefix + "Reveal", width: 1),
                    makeItem(boundaryPrefix + "Spacer", width: 1)]
        updateDisplaySizes()
    }

    private func installControls() {
        installBoundary()
        #if DOT_MENU_TEST
        probe = NSStatusBar.system.statusItem(withLength: 32)
        if !ProcessInfo.processInfo.arguments.contains("--legacy-layout") {
            probe.button?.image = makeProbeImage()
        }
        #endif
        controls.append(makeItem("Dot.Leading", width: state.layout.leading.width))
        ordered = Array(controls.reversed())
        render()
    }

    @objc private func resetPositions() {
        timer?.invalidate()
        if state.mode == .collapsed { state.click() }
        spacer.length = DotState.Slot.spare.width
        for item in controls {
            let name = item.autosaveName ?? ""
            NSStatusBar.system.removeStatusItem(item)
            UserDefaults.standard.removeObject(forKey: "NSStatusItem Preferred Position " + name)
        }
        controls.removeAll()
        ordered.removeAll()
        if state.mode != .arranging { state.toggleArrangement() }
        installControls()
    }

    @objc private func screensChanged() {
        // In particular, a newly connected, smaller display reduces the
        // maximum accepted status-item width on macOS 27.
        guard !ordered.isEmpty else { return }
        updateDisplaySizes()
        render()
    }

    private func updateDisplaySizes() {
        let os = ProcessInfo.processInfo.operatingSystemVersion.majorVersion
        let displays = NSScreen.screens
        state.collapseWidth = DotState.width(osMajor: os, screens: displays.map { Double($0.frame.width) })
        let largest = displays.map { screen in
            let side = NSApp.userInterfaceLayoutDirection == .rightToLeft
                ? screen.auxiliaryTopLeftArea : screen.auxiliaryTopRightArea
            if let side, side.width > 0 { return Double(side.width) }
            return Double(screen.frame.width)
        }.max() ?? 0
        let count = DotState.extraCount(osMajor: os, width: state.collapseWidth, largestArea: largest)
        let installing = ordered.isEmpty
        let oldCount = controls.count - (installing ? 2 : 3)
        guard count != oldCount else { return }
        // Extra controls live between the two fixed controls and Dot.Leading.
        // Remove by identity, even if one was serving as the reveal button.
        while controls.count > count + (installing ? 2 : 3) {
            let item = controls.remove(at: controls.count - (installing ? 1 : 2))
            ordered.removeAll { $0 === item }
            NSStatusBar.system.removeStatusItem(item)
        }
        while controls.count < count + (installing ? 2 : 3) {
            let index = controls.count - (installing ? 2 : 3)
            let name = boundaryPrefix + "Extra." + String(index)
            let defaults = UserDefaults.standard
            let key = "NSStatusItem Preferred Position " + name
            if defaults.object(forKey: key) == nil {
                let edge = defaults.double(forKey: "NSStatusItem Preferred Position " + boundaryPrefix + "Spacer")
                defaults.set(edge + Double(index + 1), forKey: key)
            }
            let extra = makeItem(name, width: 1)
            extra.button?.isEnabled = false
            extra.button?.setAccessibilityElement(false)
            if installing {
                controls.append(extra)
            } else {
                controls.insert(extra, at: controls.count - 1)
                ordered.insert(extra, at: ordered.count - 2)
            }
        }
    }

    private func resolveRoles() {
        guard state.mode != .collapsed, !ordered.isEmpty else { return }
        // A hosted menu bar can report placeholder windows that happen to be
        // in the wrong order. Only trust frames inside an actual menu bar.
        func menuFrame(_ item: NSStatusItem) -> CGRect? {
            guard let frame = item.button?.window?.frame else { return nil }
            let inMenuBar = NSScreen.screens.contains { screen in
                let top = screen.frame.maxY
                let height = max(NSStatusBar.system.thickness, screen.safeAreaInsets.top)
                return abs(top - frame.maxY) <= height && screen.frame.intersects(frame)
            }
            return inMenuBar ? frame : nil
        }
        let frames = controls.map(menuFrame)
        let rtl = NSApp.userInterfaceLayoutDirection == .rightToLeft
        if let indices = DotState.controlOrder(frames, rightToLeft: rtl) {
            ordered = indices.map { controls[$0] }
        }
        // The old zero-position reveal could land hundreds of points away
        // from its spacer. Sorting them alone left those intervening apps out.
        // Repair once, then respect subsequent intentional Command-drags.
        if !UserDefaults.standard.bool(forKey: pairedKey),
           DotState.splitBoundary(frames, rightToLeft: rtl) {
            pairBoundary()
        }
    }

    /// Keep the original leading dot. Only re-register Dot's own blank items,
    /// with consecutive nonzero positions next to the system controls.
    private func pairBoundary() {
        guard let front = controls.last else { return }
        let defaults = UserDefaults.standard
        ordered.removeAll()
        for item in controls.dropLast() {
            NSStatusBar.system.removeStatusItem(item)
        }
        defaults.set(true, forKey: pairedKey)
        let names = ["Reveal", "Spacer"] + (0..<6).map { "Extra." + String($0) }
        for name in names {
            defaults.removeObject(forKey: "NSStatusItem Preferred Position " + boundaryPrefix + name)
        }
        installBoundary()
        controls.append(front)
        ordered = Array(controls.reversed())
    }

    @objc private func hideAllAppIcons() {
        pairBoundary()
        state.hideAll()
        render()
    }

    func applicationWillTerminate(_ notification: Notification) {
        timer?.invalidate()
        for item in controls { item.length = DotState.Slot.spare.width }
    }

    // Spotlight or Finder can always bring up the controls, even if an app
    // with a long menu has crowded the dot off a notched display.
    func applicationShouldHandleReopen(_ sender: NSApplication,
                                       hasVisibleWindows flag: Bool) -> Bool {
        guard !ordered.isEmpty, !state.menuOpen else { return false }
        showMenu(from: nil)
        return false
    }

    private func symbol(_ name: String, size: CGFloat) -> NSImage? {
        let image = NSImage(systemSymbolName: name, accessibilityDescription: nil)?
            .withSymbolConfiguration(.init(pointSize: size, weight: .medium))
        image?.isTemplate = true
        return image
    }

    private func makeItem(_ name: String, width: Double) -> NSStatusItem {
        let item = NSStatusBar.system.statusItem(withLength: width)
        item.autosaveName = name
        item.isVisible = true
        if let button = item.button {
            button.imagePosition = .imageOnly
            button.target = self
            button.action = #selector(pressed(_:))
            button.sendAction(on: [.leftMouseUp, .rightMouseUp])
        }
        return item
    }

    private func render() {
        let layout = state.layout
        // Update the controls together. Animating through intermediate widths
        // repeatedly moves unrelated menu bar items.
        NSAnimationContext.runAnimationGroup { context in
            context.duration = 0
            context.allowsImplicitAnimation = false
            // Always clear stale images, actions and titles when a previous
            // dot or arrow is repurposed as a supplemental spacer.
            let filler = state.mode == .collapsed ? layout.spacer : DotState.Slot.spare
            for extra in extensionsForWideScreens { apply(filler, to: extra) }
            if state.mode == .collapsed {
                apply(layout.leading, to: leading)
                apply(layout.trailing, to: trailing)
                apply(layout.spacer, to: spacer)
            } else {
                apply(layout.spacer, to: spacer)
                apply(layout.trailing, to: trailing)
                apply(layout.leading, to: leading)
            }
        }
        resetTimer()
    }

    private func apply(_ slot: DotState.Slot, to item: NSStatusItem) {
        guard let button = item.button else { return }
        button.title = ""
        button.imagePosition = .imageOnly
        button.isHighlighted = false
        let label: String?
        switch slot.mark {
        case .empty:
            button.image = nil
            label = nil
        case .dot, .ring:
            button.image = slot.mark == .dot ? dot : ring
            switch state.mode {
            case .collapsed: label = "Show menu bar icons"
            case .expanded: label = "Hide menu bar icons. Right-click to arrange."
            case .arranging: label = "Hide arranged icons"
            }
        case .guide:
            button.image = guide
            button.imagePosition = .imageLeading
            button.font = .systemFont(ofSize: 12, weight: .medium)
            button.title = " ⌘-drag icons here"
            label = "Command-drag icons between the dot and this arrow. Click to finish."
        }
        button.toolTip = label
        button.isEnabled = label != nil
        button.setAccessibilityElement(label != nil)
        button.setAccessibilityLabel(label)
        // Keep the empty spacer in the bar. Removing it defeats the push.
        if !item.isVisible { item.isVisible = true }
        let length = CGFloat(slot.width)
        if item.length != length { item.length = length }
    }

    @objc private func pressed(_ sender: NSStatusBarButton) {
        let flags = NSEvent.modifierFlags
        let rightButton = NSEvent.pressedMouseButtons & 2 != 0
        if NSApp.currentEvent?.type == .rightMouseUp || rightButton || flags.contains(.control) {
            showMenu(from: sender)
        } else if !flags.contains(.command) {
            if state.mode == .arranging && sender === spacer.button {
                arrange()
            } else if sender === leading.button || sender === trailing.button {
                toggleFromMenu()
            }
        }
    }

    @objc private func toggleFromMenu() {
        resolveRoles()
        state.click()
        render()
    }

    @objc private func arrange() {
        resolveRoles()
        state.toggleArrangement()
        render()
    }

    private func showMenu(from button: NSStatusBarButton?) {
        guard !state.menuOpen else { return }
        state.menuOpen = true
        resetTimer()
        defer {
            state.menuOpen = false
            resetTimer()
        }

        let menu = NSMenu()
        func add(_ title: String, _ action: Selector, key: String = "",
                 check: NSControl.StateValue = .off) {
            let item = NSMenuItem(title: title, action: action, keyEquivalent: key)
            item.target = self
            item.state = check
            menu.addItem(item)
        }

        if state.mode != .arranging {
            add(state.mode == .expanded ? "Hide Icons" : "Show Icons", #selector(toggleFromMenu))
        }
        add("Hide All App Icons", #selector(hideAllAppIcons))
        add(state.mode == .arranging ? "Finish Arranging" : "Arrange Icons", #selector(arrange))
        add("Reset Dot Positions", #selector(resetPositions))
        menu.addItem(.separator())
        add("Auto-hide after 5 seconds", #selector(autoHide), check: state.autoHide ? .on : .off)
        let status = SMAppService.mainApp.status
        let check: NSControl.StateValue = status == .enabled ? .on :
            (status == .requiresApproval ? .mixed : .off)
        add("Launch at Login", #selector(login), check: check)
        menu.addItem(.separator())
        add("Quit", #selector(quit), key: "q")

        if let button {
            let y = button.isFlipped ? button.bounds.maxY + 3 : button.bounds.minY - 3
            menu.popUp(positioning: nil, at: NSPoint(x: button.bounds.minX, y: y), in: button)
        } else {
            menu.popUp(positioning: nil, at: NSEvent.mouseLocation, in: nil)
        }
    }

    @objc private func autoHide() {
        state.autoHide.toggle()
        UserDefaults.standard.set(state.autoHide, forKey: defaultsKey)
        resetTimer()
    }

    private func resetTimer() {
        timer?.invalidate()
        timer = nil
        guard state.shouldTimeOut else { return }
        timer = Timer.scheduledTimer(timeInterval: 5, target: self,
                                     selector: #selector(timerFired(_:)), userInfo: nil,
                                     repeats: false)
    }

    @objc private func timerFired(_ sender: Timer) {
        guard sender === timer else { return }
        let dragging = NSEvent.pressedMouseButtons != 0 || NSEvent.modifierFlags.contains(.command)
        if !dragging { resolveRoles() }
        state.timeOut(dragInProgress: dragging)
        if state.mode == .collapsed {
            render()
        } else if dragging {
            resetTimer()
        } else {
            timer = nil
        }
    }

    @objc private func login() {
        let service = SMAppService.mainApp
        do {
            switch service.status {
            case .enabled:
                try service.unregister()
            case .requiresApproval:
                SMAppService.openSystemSettingsLoginItems()
                return
            default:
                try service.register()
            }
            if service.status == .requiresApproval {
                SMAppService.openSystemSettingsLoginItems()
            }
        } catch {
            let alert = NSAlert()
            alert.messageText = "Couldn’t change Launch at Login"
            alert.informativeText = error.localizedDescription
            alert.runModal()
        }
    }

    #if DOT_MENU_TEST
    private var probe: NSStatusItem!
    func testHideAll() { hideAllAppIcons() }
    var testExtraWidths: [Double] { extensionsForWideScreens.map { Double($0.length) } }
    var testItems: (front: NSStatusItem, boundary: NSStatusItem, back: NSStatusItem, sample: NSStatusItem) {
        (leading, spacer, trailing, probe)
    }
    #endif

    @objc private func quit() { NSApp.terminate(nil) }
}
