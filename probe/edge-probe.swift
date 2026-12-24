// Measures what a zoomed window (a double click on its title bar) leaves at the edges of the screen, from outside the app.
//
//   edge-probe screen <name>                     the screen's frame, visibleFrame and scale
//   edge-probe backdrop <name>                   a magenta window over the whole screen, behind every app's; stays up
//   edge-probe control <name>                    a plain titled AppKit window, zoomed by AppKit; stays up
//   edge-probe measure <name> <pid> <label> <png>
//
// `measure` prints the window's frame against the screen's visibleFrame, then, for each side, the first pixels inwards from
// the edge of visibleFrame. Magenta there is a gap: nothing covers it. A pixel lighter than the window's body further in is
// a line the window has at its edge.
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

/// The largest normal-level window of a process: its frame, y down.
func mainWindow(of pid: pid_t) -> (id: Int, frame: CGRect)? {
    let list = CGWindowListCopyWindowInfo([.optionOnScreenOnly, .excludeDesktopElements], kCGNullWindowID) as? [[String: Any]] ?? []
    return list.compactMap { w -> (id: Int, frame: CGRect)? in
        guard (w[kCGWindowOwnerPID as String] as? NSNumber)?.int32Value == pid, (w[kCGWindowLayer as String] as? NSNumber)?.intValue == 0,
              let id = (w[kCGWindowNumber as String] as? NSNumber)?.intValue, let dict = w[kCGWindowBounds as String] as? NSDictionary,
              let frame = CGRect(dictionaryRepresentation: dict) else { return nil }
        return (id, frame)
    }.max { $0.frame.width * $0.frame.height < $1.frame.width * $1.frame.height }
}

func isMagenta(_ p: [Int]) -> Bool { p[0] > 180 && p[2] > 180 && p[1] < 90 }

func measure(pid: pid_t, label: String, png: String) {
    guard let window = mainWindow(of: pid) else { fail("no window of process \(pid) on screen") }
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
    let left = Int(((visible.minX - whole.minX) * scale).rounded()), right = Int(((visible.maxX - whole.minX) * scale).rounded()) - 1
    let top = Int(((visible.minY - whole.minY) * scale).rounded()), bottom = Int(((visible.maxY - whole.minY) * scale).rounded()) - 1
    func along(_ from: Int, _ to: Int, _ t: Double) -> Int { from + Int(Double(to - from) * t) }
    // Off the corners, which are round, at three places a side.
    let sides: [(String, (Int, Double) -> [Int])] = [
        ("left", { d, t in pixel(left + d, along(top, bottom, t)) }),
        ("right", { d, t in pixel(right - d, along(top, bottom, t)) }),
        ("top", { d, t in pixel(along(left, right, t), top + d) }),
        ("bottom", { d, t in pixel(along(left, right, t), bottom - d) }),
    ]
    for (side, at) in sides {
        for t in [0.25, 0.5, 0.75] {
            let row = (0..<8).map { at($0, t) }
            // Within the margin round the page (10 pt) and clear of the line.
            let body = at(Int((4 * scale).rounded()), t)
            let gap = row.prefix { isMagenta($0) }.count
            let line = row.dropFirst(gap).prefix { p in zip(p, body).reduce(0) { $0 + $1.0 - $1.1 } >= 9 }.count
            print("[\(label)] \(side) at \(Int(t * 100)) %: uncovered \(gap) px, lighter line \(line) px, body \(body) edge "
                + row.map { "\($0[0]),\($0[1]),\($0[2])" }.joined(separator: " "))
        }
    }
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
    window.backgroundColor = NSColor(srgbRed: 40 / 255, green: 40 / 255, blue: 40 / 255, alpha: 1)
    window.setFrameOrigin(NSPoint(x: v.minX + 100, y: v.minY + 100))
    window.makeKeyAndOrderFront(nil)
    app.activate(ignoringOtherApps: true)
    DispatchQueue.main.asyncAfter(deadline: .now() + 1) {
        window.zoom(nil)
        DispatchQueue.main.asyncAfter(deadline: .now() + 1) { print("control ready zoomed=\(window.isZoomed) key=\(window.isKeyWindow)") }
    }
    app.run()
case "measure":
    guard args.count == 5, let pid = pid_t(args[2]) else { fail("measure <screen name> <pid> <label> <png>") }
    measure(pid: pid, label: args[3], png: args[4])
default:
    fail("unknown command \(args[0])")
}
