// Test tool only. Detect the magenta test square in a menu bar strip from a
// GitHub-hosted desktop. Nothing from the desktop is included in the release.
import AppKit
import Foundation

// A separate menu bar app. Only this process draws the marker during the
// upgrade test, so changing Dot's own images cannot fool the visual check.
if CommandLine.arguments.dropFirst().first == "--fixture" {
    let app = NSApplication.shared
    app.setActivationPolicy(.accessory)
    let count = CommandLine.arguments.contains("--early") ? 3 : 1
    let items = (0..<count).map { _ -> NSStatusItem in
        let item = NSStatusBar.system.statusItem(withLength: 24)
        item.button?.image = NSImage(size: NSSize(width: 16, height: 16), flipped: false) { rect in
            NSColor.magenta.setFill()
            NSBezierPath(rect: rect).fill()
            return true
        }
        return item
    }
    print("FIXTURE_READY")
    fflush(stdout)
    withExtendedLifetime(items) { app.run() }
    exit(0)
}

guard CommandLine.arguments.count == 2,
      let data = try? Data(contentsOf: URL(fileURLWithPath: CommandLine.arguments[1])),
      let image = NSBitmapImageRep(data: data)
else { exit(2) }

// Count separate horizontal runs on the same scanline so that hiding just
// one of several app icons cannot produce a passing result.
var markerCount = 0
for y in 0..<image.pixelsHigh {
    var streak = 0
    var count = 0
    for x in 0..<image.pixelsWide {
        guard let color = image.colorAt(x: x, y: y)?.usingColorSpace(.sRGB) else {
            streak = 0
            continue
        }
        if color.redComponent > 0.75 && color.greenComponent < 0.35 &&
            color.blueComponent > 0.75 && color.alphaComponent > 0.8 {
            streak += 1
            if streak == 9 { count += 1 }
        } else {
            streak = 0
        }
    }
    markerCount = max(markerCount, count)
}
print(markerCount)
