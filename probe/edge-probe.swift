// Measures what a zoomed window (a double click on its title bar) leaves at the edges of the screen, from outside the app.
//
//   edge-probe screen <name>                     the screen's frame, visibleFrame and scale
//   edge-probe backdrop <name>                   a magenta window over the whole screen, behind every app's; stays up
//   edge-probe control <name> <Dark|Light>       a plain titled AppKit window, zoomed by AppKit; stays up
//   edge-probe measure <name> <pid> <label> <png> [<window number>]
//
// `measure` prints the window's frame against the screen's visibleFrame, then, for each side, the first pixels inwards from
// the edge of visibleFrame (of the screen where they are within 12 pt, as beside a hidden Dock), averaged along the middle half of the side (a theme's grain would drown a faint line in single
// pixels). Magenta there is a gap: nothing covers it. Pixels lighter than the window 4 pt further in are a line at its edge.
// Last, a PNG in base64, 8 times enlarged: the middle of the left, right, top and bottom side, then the bottom right corner.
import AppKit

setvbuf(stdout, nil, _IOLBF, 0)

func fail(_ message: String) -> Never {
    FileHandle.standardError.write(Data(("edge-probe: " + message + "\n").utf8))
    exit(1)
}

let args = Array(CommandLine.arguments.dropFirst())
guard args.count >= 2 else { fail("usage: screen|backdrop|control|measure <screen name> …") }
let app = NSApplication.shared
app.setActivationPolicy(args[0] == "control" ? .regular : .accessory)
// "main" is the menu bar's screen, as in CRA_TEST_SCREEN.
guard let screen = args[1] == "main" ? NSScreen.screens.first : NSScreen.screens.first(where: { $0.localizedName == args[1] }) else {
    fail("no screen named \(args[1]); there are \(NSScreen.screens.map(\.localizedName))")
}
guard let primaryTop = NSScreen.screens.first?.frame.maxY else { fail("no primary screen") }

/// A rect in AppKit's coordinates (y up) as the window server has it: y down from the primary screen's top.
func topLeft(_ r: NSRect) -> CGRect { CGRect(x: r.minX, y: primaryTop - r.maxY, width: r.width, height: r.height) }

func describe(_ r: CGRect) -> String { "\(r.minX),\(r.minY) \(r.width)x\(r.height)" }

/// The window with this number, or the largest normal-level one of a process: its frame, y down. Cra's drawn shadow is a
/// window of its own, larger than the window it belongs to, so Cra's go by number.
func mainWindow(of pid: pid_t, number: Int?) -> (id: Int, frame: CGRect)? {
    let list = CGWindowListCopyWindowInfo([.optionOnScreenOnly, .excludeDesktopElements], kCGNullWindowID) as? [[String: Any]] ?? []
    return list.compactMap { w -> (id: Int, frame: CGRect)? in
        guard (w[kCGWindowOwnerPID as String] as? NSNumber)?.int32Value == pid, (w[kCGWindowLayer as String] as? NSNumber)?.intValue == 0,
              let id = (w[kCGWindowNumber as String] as? NSNumber)?.intValue, let dict = w[kCGWindowBounds as String] as? NSDictionary,
              let frame = CGRect(dictionaryRepresentation: dict) else { return nil }
        return number == nil || number == id ? (id, frame) : nil
    }.max { $0.frame.width * $0.frame.height < $1.frame.width * $1.frame.height }
}

func isMagenta(_ p: [Int]) -> Bool { p[0] > 180 && p[2] > 180 && p[1] < 90 }

func measure(pid: pid_t, label: String, png: String, number: Int?) {
    guard let window = mainWindow(of: pid, number: number) else { fail("no window of process \(pid) on screen") }
    let whole = topLeft(screen.frame), visible = topLeft(screen.visibleFrame), w = window.frame
    print("[\(label)] window \(describe(w)) visible \(describe(visible)) screen \(describe(whole)) scale \(screen.backingScaleFactor)")
    print("[\(label)] frame gap in points: left \(w.minX - visible.minX) right \(visible.maxX - w.maxX) "
        + "top \(w.minY - visible.minY) bottom \(visible.maxY - w.maxY)")

    let shot = Process()
    shot.executableURL = URL(fileURLWithPath: "/usr/sbin/screencapture")
    shot.arguments = ["-x", "-R", "\(Int(whole.minX)),\(Int(whole.minY)),\(Int(whole.width)),\(Int(whole.height))", png]
    do { try shot.run() } catch { fail("screencapture: \(error)") }
    shot.waitUntilExit()
    guard let data = FileManager.default.contents(atPath: png), let rep = NSBitmapImageRep(data: data) else { fail("no picture of the screen") }
    let scale = CGFloat(rep.pixelsWide) / whole.width
    print("[\(label)] picture \(rep.pixelsWide)x\(rep.pixelsHigh), \(scale) pixels a point")

    func pixel(_ x: Int, _ y: Int) -> [Int] {
        var p = [Int](repeating: 0, count: 5)
        guard (0..<rep.pixelsWide).contains(x), (0..<rep.pixelsHigh).contains(y) else { return [-1, -1, -1] }
        rep.getPixel(&p, atX: x, y: y)
        return Array(p[0..<3])
    }
    func side(_ visible: CGFloat, _ whole: CGFloat) -> CGFloat { abs(visible - whole) <= 12 ? whole : visible }
    let left = Int(((side(visible.minX, whole.minX) - whole.minX) * scale).rounded())
    let right = Int(((side(visible.maxX, whole.maxX) - whole.minX) * scale).rounded()) - 1
    let top = Int(((side(visible.minY, whole.minY) - whole.minY) * scale).rounded())
    let bottom = Int(((side(visible.maxY, whole.maxY) - whole.minY) * scale).rounded()) - 1
    func along(_ from: Int, _ to: Int, _ t: Double) -> Int { from + Int(Double(to - from) * t) }
    // The middle half, off the corners, which are round.
    let places = (0..<400).map { 0.25 + 0.5 * Double($0) / 399 }
    let sides: [(String, (Int, Double) -> [Int])] = [
        ("left", { d, t in pixel(left + d, along(top, bottom, t)) }),
        ("right", { d, t in pixel(right - d, along(top, bottom, t)) }),
        ("top", { d, t in pixel(along(left, right, t), top + d) }),
        ("bottom", { d, t in pixel(along(left, right, t), bottom - d) }),
    ]
    for (side, at) in sides {
        func mean(_ d: Int) -> [Double] {
            let all = places.map { at(d, $0) }
            return (0..<3).map { c in Double(all.reduce(0) { $0 + $1[c] }) / Double(all.count) }
        }
        let body = mean(Int((4 * scale).rounded()))
        let rows = (0..<6).map(mean)
        let uncovered = (0..<24).prefix { d in places.contains { isMagenta(at(d, $0)) } }.count
        let lifts = rows.map { row in zip(row, body).reduce(0) { $0 + $1.0 - $1.1 } / 3 }
        let line = lifts.prefix { $0 >= 1.5 }.count
        func list(_ v: [Double]) -> String { v.map { String(format: "%.0f", $0) }.joined(separator: ",") }
        print("[\(label)] \(side): uncovered=\(uncovered)px line=\(line)px body=\(list(body)) edge=\(list(rows[0])) lift="
            + lifts.map { String(format: "%.1f", $0) }.joined(separator: "/"))
    }

    let size = 24, zoom = 8, gap = 8
    let midX = (left + right) / 2, midY = (top + bottom) / 2, half = size / 2
    let crops = [(left, midY - half), (right - size + 1, midY - half), (midX - half, top), (midX - half, bottom - size + 1),
                 (right - size + 1, bottom - size + 1)]
    let width = crops.count * (size * zoom + gap) - gap, height = size * zoom
    var bytes = [UInt8](repeating: 255, count: width * height * 4)
    for (n, crop) in crops.enumerated() {
        for y in 0..<height {
            for x in 0..<(size * zoom) {
                let p = pixel(crop.0 + x / zoom, crop.1 + y / zoom), at = (y * width + n * (size * zoom + gap) + x) * 4
                for c in 0..<3 { bytes[at + c] = UInt8(max(0, min(255, p[c]))) }
            }
        }
    }
    let picture = bytes.withUnsafeMutableBytes { raw in
        CGContext(data: raw.baseAddress, width: width, height: height, bitsPerComponent: 8, bytesPerRow: width * 4,
                  space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue)?.makeImage()
    }
    guard let picture, let out = NSBitmapImageRep(cgImage: picture).representation(using: .png, properties: [:]) else { fail("no crops") }
    print("[\(label)] png \(out.base64EncodedString())")
}

switch args[0] {
case "screen":
    print("\(screen.localizedName): frame \(describe(topLeft(screen.frame))) visible \(describe(topLeft(screen.visibleFrame))) scale \(screen.backingScaleFactor)")
case "backdrop":
    let window = NSWindow(contentRect: screen.frame, styleMask: .borderless, backing: .buffered, defer: false)
    window.level = NSWindow.Level(rawValue: Int(CGWindowLevelForKey(.normalWindow)) - 1)
    window.backgroundColor = NSColor(srgbRed: 1, green: 0, blue: 1, alpha: 1)
    window.hasShadow = false
    window.ignoresMouseEvents = true
    window.collectionBehavior = [.stationary, .ignoresCycle]
    window.setFrame(screen.frame, display: true)
    window.orderFrontRegardless()
    print("backdrop ready")
    app.run()
case "control":
    let v = screen.visibleFrame
    let window = NSWindow(contentRect: NSRect(x: v.minX + 100, y: v.minY + 100, width: 900, height: 600),
                          styleMask: [.titled, .closable, .miniaturizable, .resizable, .fullSizeContentView], backing: .buffered, defer: false)
    window.titlebarAppearsTransparent = true
    let dark = args.count > 2 && args[2] == "Dark", grey: CGFloat = dark ? 40 / 255 : 225 / 255
    window.appearance = NSAppearance(named: dark ? .darkAqua : .aqua)
    window.backgroundColor = NSColor(srgbRed: grey, green: grey, blue: grey, alpha: 1)
    window.setFrameOrigin(NSPoint(x: v.minX + 100, y: v.minY + 100))
    window.makeKeyAndOrderFront(nil)
    app.activate(ignoringOtherApps: true)
    DispatchQueue.main.asyncAfter(deadline: .now() + 1) {
        window.zoom(nil)
        DispatchQueue.main.asyncAfter(deadline: .now() + 1) { print("control ready zoomed=\(window.isZoomed) key=\(window.isKeyWindow)") }
    }
    app.run()
case "measure":
    guard args.count == 5 || args.count == 6, let pid = pid_t(args[2]) else { fail("measure <screen name> <pid> <label> <png> [<window>]") }
    measure(pid: pid, label: args[3], png: args[4], number: args.count == 6 ? Int(args[5]) : nil)
default:
    fail("unknown command \(args[0])")
}
