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

    private lazy var dot = symbol("circle.fill", size: 11)
    private lazy var guide = symbol("chevron.left", size: 12)

    func applicationDidFinishLaunching(_ notification: Notification) {
        state.autoHide = UserDefaults.standard.bool(forKey: defaultsKey)
        trailing = makeItem("Dot.Reveal", width: state.layout.trailing.width)
        spacer = makeItem("Dot.Spacer", width: state.layout.spacer.width)
        leading = makeItem("Dot.Leading", width: state.layout.leading.width)
        render()
    }

    func applicationWillTerminate(_ notification: Notification) {
        timer?.invalidate()
        spacer?.length = DotState.Slot.spare.width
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
        // Change the widths once in a single main-thread pass. Interpolating
        // a 10,000-point item would repeatedly reflow unrelated status icons.
        NSAnimationContext.runAnimationGroup { context in
            context.duration = 0
            context.allowsImplicitAnimation = false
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
        if item.length != slot.width { item.length = slot.width }
        guard let button = item.button else { return }
        let label: String?
        switch slot.mark {
        case .empty:
            button.image = nil
            label = nil
        case .dot:
            button.image = dot
            switch state.mode {
            case .collapsed: label = "Show menu bar icons"
            case .expanded: label = "Hide menu bar icons. Right-click to arrange."
            case .arranging: label = "Finish arranging icons"
            }
        case .guide:
            button.image = guide
            label = "Command-drag icons between the dot and this arrow. Click to finish."
        }
        button.toolTip = label
        button.isEnabled = label != nil
        button.setAccessibilityElement(label != nil)
        button.setAccessibilityLabel(label)
    }

    @objc private func pressed(_ sender: NSStatusBarButton) {
        let event = NSApp.currentEvent
        if event?.type == .rightMouseUp || event?.modifierFlags.contains(.control) == true {
            showMenu(from: sender)
        } else if event?.modifierFlags.contains(.command) != true {
            toggle()
        }
    }

    @objc private func toggle() {
        state.click()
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

        if button == nil && state.mode != .arranging {
            add(state.mode == .expanded ? "Hide Icons" : "Show Icons", #selector(toggle))
        }
        add(state.mode == .arranging ? "Finish Arranging" : "Arrange Icons", #selector(arrange))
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
        state.timeOut(dragInProgress: dragging)
        if state.mode == .collapsed { render() } else { resetTimer() }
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

    @objc private func quit() { NSApp.terminate(nil) }
}
