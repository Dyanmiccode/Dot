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

    // Create right to left, then let macOS remember Command-drag positions.
    private var trailing: NSStatusItem!
    private var spacer: NSStatusItem!
    private var leading: NSStatusItem!
    private var extensionsForWideScreens: [NSStatusItem] = []

    private lazy var dot = symbol("circle.fill", size: 11)
    private lazy var ring = symbol("circle", size: 11)
    private lazy var guide = symbol("chevron.left", size: 11)

    func applicationDidFinishLaunching(_ notification: Notification) {
        state.autoHide = UserDefaults.standard.bool(forKey: defaultsKey)
        NotificationCenter.default.addObserver(
            self, selector: #selector(screensChanged),
            name: NSApplication.didChangeScreenParametersNotification, object: nil
        )
        installControls()
        #if DOT_MENU_TEST
        Task { @MainActor in await exerciseDot() }
        #endif
    }

    private func installControls() {
        // AppKit normally adds *all* new items on the left. Give the boundary
        // and reveal control a right-edge starting position on a fresh install.
        // Only touch our own keys. Existing Command-drag positions take priority.
        let defaults = UserDefaults.standard
        for (name, position) in [("Dot.Reveal", 0), ("Dot.Spacer", 1)] {
            let key = "NSStatusItem Preferred Position " + name
            if defaults.object(forKey: key) == nil { defaults.set(position, forKey: key) }
        }
        trailing = makeItem("Dot.Reveal", width: state.layout.trailing.width)
        spacer = makeItem("Dot.Spacer", width: state.layout.spacer.width)
        updateDisplaySizes()
        #if DOT_MENU_TEST
        probe = NSStatusBar.system.statusItem(withLength: 32)
        probe.button?.image = makeProbeImage()
        #endif
        leading = makeItem("Dot.Leading", width: state.layout.leading.width)
        render()
    }

    @objc private func resetPositions() {
        timer?.invalidate()
        if state.mode != .expanded { state.click() }
        spacer.length = DotState.Slot.spare.width
        for item in [leading!, spacer!, trailing!] + extensionsForWideScreens {
            let name = item.autosaveName ?? ""
            NSStatusBar.system.removeStatusItem(item)
            UserDefaults.standard.removeObject(forKey: "NSStatusItem Preferred Position " + name)
        }
        extensionsForWideScreens.removeAll()
        state.toggleArrangement()
        installControls()
    }

    @objc private func screensChanged() {
        // In particular, a newly connected, smaller display reduces the
        // maximum accepted status-item width on macOS 27.
        guard leading != nil else { return }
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
        while extensionsForWideScreens.count > count {
            NSStatusBar.system.removeStatusItem(extensionsForWideScreens.removeLast())
        }
        while extensionsForWideScreens.count < count {
            let index = extensionsForWideScreens.count
            let name = "Dot.Extra." + String(index)
            let defaults = UserDefaults.standard
            let key = "NSStatusItem Preferred Position " + name
            if defaults.object(forKey: key) == nil {
                let edge = defaults.double(forKey: "NSStatusItem Preferred Position Dot.Spacer")
                defaults.set(edge + Double(index + 1), forKey: key)
            }
            let extra = makeItem(name, width: 0)
            extra.button?.isEnabled = false
            extra.button?.setAccessibilityElement(false)
            extensionsForWideScreens.append(extra)
        }
    }

    private var placement: DotState.Placement {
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
        return DotState.placement(
            leading: menuFrame(leading),
            spacer: menuFrame(spacer),
            trailing: menuFrame(trailing),
            rightToLeft: NSApp.userInterfaceLayoutDirection == .rightToLeft
        )
    }

    func applicationWillTerminate(_ notification: Notification) {
        timer?.invalidate()
        spacer?.length = DotState.Slot.spare.width
        for extra in extensionsForWideScreens { extra.length = 0 }
    }

    // Spotlight or Finder can always bring up the controls, even if an app
    // with a long menu has crowded the dot off a notched display.
    func applicationShouldHandleReopen(_ sender: NSApplication,
                                       hasVisibleWindows flag: Bool) -> Bool {
        guard leading != nil, !state.menuOpen else { return false }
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
            for extra in extensionsForWideScreens {
                extra.length = state.mode == .collapsed ? state.collapseWidth : 0
            }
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
            case .arranging: label = "Finish arranging icons"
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
        let event = NSApp.currentEvent
        if event?.type == .rightMouseUp || event?.modifierFlags.contains(.control) == true {
            showMenu(from: sender)
        } else if event?.modifierFlags.contains(.command) != true {
            toggle(checkForEmptyGroup: true)
        }
    }

    @objc private func toggleFromMenu() {
        // Also allow hiding items further left than the leading dot.
        toggle(checkForEmptyGroup: false)
    }

    private func toggle(checkForEmptyGroup: Bool) {
        let order = state.mode == .expanded ? placement : .unknown
        if order == .reversed {
            // Recreate only our controls after the original click completes.
            DispatchQueue.main.async { [weak self] in self?.resetPositions() }
            return
        }
        state.click(placement: checkForEmptyGroup ? order : .unknown)
        render()
    }

    @objc private func arrange() {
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
        state.timeOut(dragInProgress: dragging, placement: placement)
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
    var testExtraWidths: [Double] { extensionsForWideScreens.map { Double($0.length) } }
    var testItems: (front: NSStatusItem, boundary: NSStatusItem, back: NSStatusItem, sample: NSStatusItem) {
        (leading, spacer, trailing, probe)
    }
    #endif

    @objc private func quit() { NSApp.terminate(nil) }
}
