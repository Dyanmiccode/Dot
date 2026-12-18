// Test tool only. Detect the magenta test square in a menu bar strip from a
// GitHub-hosted desktop. Nothing from the desktop is included in the release.
import AppKit
import Foundation

guard CommandLine.arguments.count == 2,
      let data = try? Data(contentsOf: URL(fileURLWithPath: CommandLine.arguments[1])),
      let image = NSBitmapImageRep(data: data)
else { exit(2) }

var markerFound = false
for y in 0..<image.pixelsHigh {
    var streak = 0
    for x in 0..<image.pixelsWide {
        guard let color = image.colorAt(x: x, y: y)?.usingColorSpace(.sRGB) else {
            streak = 0
            continue
        }
        if color.redComponent > 0.75 && color.greenComponent < 0.35 &&
            color.blueComponent > 0.75 && color.alphaComponent > 0.8 {
            streak += 1
            if streak >= 9 { markerFound = true; break }
        } else {
            streak = 0
        }
    }
    if markerFound { break }
}
print(markerFound ? "present" : "absent")
