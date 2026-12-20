#if DOT_MENU_TEST
import AppKit

// This file is compiled into a separate test bundle, never into the released
// application. A fixture between the dot and spacer stands in for a menu extra.
extension AppDelegate {
    func seedLegacyLayout() {
        // Only for the isolated test bundle. Reproduce 0.1.1's starting
        // positions, where a zero value can land the reveal on the wrong side.
        for (name, value) in [("Dot.Reveal", 0), ("Dot.Spacer", 1), ("Dot.Extra.0", 0)] {
            UserDefaults.standard.set(value, forKey: "NSStatusItem Preferred Position " + name)
        }
        print("TEST: split controls with icons running before and after Dot")
    }

    func makeProbeImage() -> NSImage {
        NSImage(size: NSSize(width: 16, height: 16), flipped: false) { rect in
            NSColor.magenta.setFill()
            NSBezierPath(rect: rect).fill()
            return true
        }
    }

    func exerciseDot() async {
        func settle() async {
            try? await Task.sleep(nanoseconds: 1_000_000_000)
        }
        func observe(_ phase: String) async {
            let width = Int(NSScreen.screens.first?.frame.width ?? 1280)
            print("DOT_PROBE " + phase + " " + String(width))
            fflush(stdout)
            await settle()
            await settle()
        }
        func require(_ success: Bool, _ detail: String) {
            if !success {
                print("FAIL: " + detail)
                exit(1)
            }
            print("PASS: " + detail)
        }

        print("DOT_READY")
        fflush(stdout)
        await settle()
        await settle()
        if ProcessInfo.processInfo.arguments.contains("--legacy-layout") {
            await settle()
        }
        var items = testItems
        guard let front = items.front.button,
              let sample = items.sample.button else {
            print("FAIL: could not create status bar buttons")
            exit(1)
        }
        let major = ProcessInfo.processInfo.operatingSystemVersion.majorVersion
        let expected = DotState.width(osMajor: major, screens: NSScreen.screens.map { Double($0.frame.width) })
        print("AppKit click test on macOS \(major), expected spacer width \(expected)")
        require(front.image != nil && front.isEnabled, "Leading dot accepts input")
        require(items.boundary.length < 12, "Spacer starts narrow")
        print("Display sizes:", NSScreen.screens.map { $0.frame.size })
        for item in [items.front, items.sample, items.boundary, items.back] {
            print("Initial status item:", item.length, String(describing: item.button?.window?.frame))
        }
        let original = sample.window?.frame
        let wasVisible = sample.window?.occlusionState.contains(.visible) == true
        print("Initial fixture frame: \(String(describing: original)), visible: \(wasVisible)")
        await observe("before")
        front.performClick(nil)
        await settle()
        items = testItems
        guard let back = items.back.button else { exit(1) }
        print("Resolved reveal:", String(describing: back.window?.frame))
        require(abs(Double(items.boundary.length) - expected) < 1, "First AppKit click expands the spacer")
        require(items.boundary.isVisible && back.isEnabled && back.image != nil && front.image == nil,
                "One enabled reveal button remains")
        if major >= 27 {
            let minWidth = NSScreen.screens.map { $0.frame.width }.min() ?? 1440
            require(items.boundary.length < minWidth / 2, "macOS 27 item size cap respected")
            require(testExtraWidths.allSatisfy { $0 == expected }, "Supplemental spacers sized correctly")
        }
        let during = sample.window?.frame
        let stillVisible = sample.window?.occlusionState.contains(.visible) == true
        print("Collapsed fixture frame: \(String(describing: during)), visible: \(stillVisible)")
        await observe("hidden")
        back.performClick(nil)
        await settle()
        require(items.boundary.length < 12 && front.isEnabled && front.image != nil && back.image == nil,
                "Second AppKit click restores the original controls")
        require(testExtraWidths.allSatisfy { $0 < 12 }, "Supplemental spacers restored")
        let restored = sample.window?.frame
        print("Restored fixture frame: \(String(describing: restored))")
        await observe("restored")
        if major < 27, wasVisible, let initial = original, initial.origin != .zero {
            require(!stillVisible || during?.intersects(initial) == false, "Test icon displaced or hidden")
            require(restored?.intersects(initial) == true, "Test icon returns")
        }
        if ProcessInfo.processInfo.arguments.contains("--legacy-layout") {
            testHideAll()
            await settle()
            let allItems = testItems
            require(allItems.back.button?.isEnabled == true &&
                    abs(Double(allItems.boundary.length) - expected) < 1,
                    "Hide All App Icons installs a reachable reveal control")
            await observe("all")
            allItems.back.button?.performClick(nil)
            await settle()
            require(allItems.front.button?.isEnabled == true && allItems.boundary.length < 12,
                    "Reveal works after Hide All App Icons")
            await observe("again")
        }
        exit(0)
    }
}
#endif
