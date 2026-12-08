import AppKit
import ApplicationServices

let args = CommandLine.arguments
let fixtureTitle = "Traverse Test Window"
let geometry = NSRect(x: 104, y: 170, width: 540, height: 390)

if args.dropFirst().first == "fixture" {
    let app = NSApplication.shared
    app.setActivationPolicy(.regular)
    let window = NSWindow(contentRect: geometry,
        styleMask: [.titled, .closable, .miniaturizable, .resizable],
        backing: .buffered, defer: false)
    window.title = fixtureTitle
    window.minSize = NSSize(width: 120, height: 120)
    window.isReleasedWhenClosed = false
    window.makeKeyAndOrderFront(nil)
    window.orderFrontRegardless()
    app.activate(ignoringOtherApps: true)
    app.run()
    exit(0)
}

func require(_ check: @autoclosure () -> Bool, _ label: String) {
    if !check() {
        FileHandle.standardError.write(Data(("Échec : " + label + "\n").utf8))
        exit(1)
    }
}

func read(_ element: AXUIElement, _ key: String) -> CFTypeRef? {
    var value: CFTypeRef?
    guard AXUIElementCopyAttributeValue(element, key as CFString, &value) == .success else { return nil }
    return value
}

func frame(_ window: AXUIElement) -> CGRect {
    guard let position = read(window, kAXPositionAttribute), let size = read(window, kAXSizeAttribute) else {
        return .null
    }
    var origin = CGPoint.zero
    var dimensions = CGSize.zero
    AXValueGetValue(position as! AXValue, .cgPoint, &origin)
    AXValueGetValue(size as! AXValue, .cgSize, &dimensions)
    return CGRect(origin: origin, size: dimensions)
}

func close(_ a: CGRect, _ b: CGRect) -> Bool {
    abs(a.minX - b.minX) <= 2 && abs(a.minY - b.minY) <= 2 &&
        abs(a.width - b.width) <= 2 && abs(a.height - b.height) <= 2
}

func settle(_ duration: TimeInterval = 0.45) {
    RunLoop.current.run(until: Date(timeIntervalSinceNow: duration))
}

func key(_ code: CGKeyCode, flags: CGEventFlags = [.maskCommand, .maskAlternate]) {
    for down in [true, false] {
        let event = CGEvent(keyboardEventSource: nil, virtualKey: code, keyDown: down)!
        event.flags = flags
        event.post(tap: .cgSessionEventTap)
        settle(0.055)
    }
    settle()
}

func scroll(at point: CGPoint, phase: Int64, dx: Int32, dy: Int32, flags: CGEventFlags = []) {
    let event = CGEvent(scrollWheelEvent2Source: nil, units: .pixel, wheelCount: 2,
                        wheel1: dy, wheel2: dx, wheel3: 0)!
    event.location = point
    event.flags = flags
    event.setIntegerValueField(.scrollWheelEventScrollPhase, value: phase)
    event.setIntegerValueField(.scrollWheelEventIsContinuous, value: 1)
    event.post(tap: .cgSessionEventTap)
    settle(0.055)
}

func swipe(at point: CGPoint, dx: Int32, dy: Int32, phaseEnd: Int64 = 4, flags: CGEventFlags = []) {
    let before = CGEvent(source: nil)!.location
    CGWarpMouseCursorPosition(point)
    defer { CGWarpMouseCursorPosition(before) }
    for (phase, multiplier) in [(1, 0), (2, 1), (2, 1), (phaseEnd, 0)] {
        scroll(at: point, phase: phase, dx: dx * Int32(multiplier), dy: dy * Int32(multiplier), flags: flags)
    }
    settle()
}

guard args.count >= 3, let pid = Int32(args[2]),
      let fixture = NSRunningApplication(processIdentifier: pid) else {
    fatalError("Lancer d’abord le processus fixture et passer son PID.")
}
require(AXIsProcessTrusted(), "Accessibilité du processus de test")
require(CGPreflightPostEventAccess(), "autorisation de publier les événements du processus de test")
for _ in 0..<4 {
    if NSWorkspace.shared.frontmostApplication?.processIdentifier == pid { break }
    fixture.activate(options: [.activateAllWindows])
    settle(0.25)
}
print("Fenêtre de test PID \(pid) · application active PID \(NSWorkspace.shared.frontmostApplication?.processIdentifier ?? 0)")
require(NSWorkspace.shared.frontmostApplication?.processIdentifier == pid, "garder la fenêtre de test au premier plan")
let app = AXUIElementCreateApplication(pid)
let windows = read(app, kAXWindowsAttribute) as? [AXUIElement] ?? []
guard let window = windows.first(where: { read($0, kAXTitleAttribute) as? String == fixtureTitle }) else {
    fatalError("Fenêtre de test introuvable")
}
let original = frame(window)
require(!original.isNull, "géométrie initiale")
let point = CGPoint(x: original.midX, y: original.minY + 13)
let verticalSign: Int32 = args.contains("--reverse-vertical") ? -1 : 1

switch args[1] {
case "keyboard":
    key(123)
    let left = frame(window)
    print("Origine : \(original), gauche : \(left)")
    require(left.minX < original.minX && !close(left, original), "raccourci moitié gauche")
    key(124)
    let right = frame(window)
    require(right.minX > left.maxX - 2 && abs(left.width - right.width) <= 2, "raccourci moitié droite")
    key(6)
    require(close(frame(window), original), "raccourci restaurer")
    key(125)
    for _ in 0..<12 {
        if read(window, kAXMinimizedAttribute) as? Bool == true { break }
        settle(0.13)
    }
    require(read(window, kAXMinimizedAttribute) as? Bool == true, "raccourci minimiser")
    AXUIElementSetAttributeValue(window, kAXMinimizedAttribute as CFString, kCFBooleanFalse)
    settle()
case "swipe":
    let content = CGPoint(x: original.midX, y: original.midY)
    swipe(at: content, dx: -25, dy: 0)
    require(close(frame(window), original), "préserver la zone de contenu")
    swipe(at: point, dx: -25, dy: 0, phaseEnd: 8)
    require(close(frame(window), original), "glissé annulé")
    swipe(at: point, dx: -25, dy: 0)
    let moved = frame(window)
    print("Origine : \(original), après glissé synthétique : \(moved)")
    require(moved.minX < original.minX && !close(moved, original), "glissé horizontal sur la barre de titre")
    key(6)
    require(close(frame(window), original), "restauration après le glissé")
    swipe(at: point, dx: -25, dy: 25)
    let corner = frame(window)
    require(corner.minX == moved.minX && corner.minY == moved.minY && corner.height < moved.height,
            "glissé diagonal vers le coin en haut à gauche")
    key(6)
    require(close(frame(window), original), "restauration après la diagonale")
case "grid":
    swipe(at: point, dx: -25, dy: 25, flags: .maskAlternate)
    let corner = frame(window)
    let available = NSScreen.screens.first!.visibleFrame
    require(abs(corner.width - available.width / 3) < 10 && abs(corner.height - available.height / 3) < 10,
            "coin haut gauche de la grille 3 × 3")
    key(6)
    require(close(frame(window), original), "restauration après placement dans la grille")
case "split":
    swipe(at: point, dx: 25, dy: 0)
    let left = frame(window)
    require(left.minX < original.minX && !close(left, original), "sens horizontal configuré")
    key(6)
    require(close(frame(window), original), "restauration après la moitié gauche")
    swipe(at: point, dx: 0, dy: 25 * verticalSign)
    let filled = frame(window)
    require(filled.width > left.width && filled.height >= left.height, "vers le haut, remplir l’écran")
    key(6)
    require(close(frame(window), original), "restauration après remplissage")
    swipe(at: point, dx: 0, dy: -25 * verticalSign)
    for _ in 0..<12 {
        if read(window, kAXMinimizedAttribute) as? Bool == true { break }
        settle(0.13)
    }
    require(read(window, kAXMinimizedAttribute) as? Bool == true, "vers le bas, minimiser")
case "turn":
    let before = CGEvent(source: nil)!.location
    CGWarpMouseCursorPosition(point)
    scroll(at: point, phase: 1, dx: 0, dy: 0)
    scroll(at: point, phase: 2, dx: 26, dy: 0)
    settle(0.7)
    require(close(frame(window), original), "attendre le relâchement malgré une pause")
    scroll(at: point, phase: 2, dx: 0, dy: 77 * verticalSign)
    require(close(frame(window), original), "garder la fenêtre en place pendant le virage")
    scroll(at: point, phase: 4, dx: 0, dy: 0)
    settle()
    CGWarpMouseCursorPosition(before)
    let corner = frame(window)
    require(corner.minX < original.minX && corner.minY < original.minY, "coin supérieur gauche")
    key(6)
    require(close(frame(window), original), "restauration après le mouvement continu")

    CGWarpMouseCursorPosition(point)
    scroll(at: point, phase: 1, dx: 0, dy: 0)
    scroll(at: point, phase: 2, dx: 0, dy: 26 * verticalSign)
    scroll(at: point, phase: 2, dx: 77, dy: 0)
    require(close(frame(window), original), "attendre le relâchement pour haut puis gauche")
    scroll(at: point, phase: 4, dx: 0, dy: 0)
    settle()
    CGWarpMouseCursorPosition(before)
    require(close(frame(window), corner), "haut puis gauche donne le même coin")
    key(6)
    require(close(frame(window), original), "restauration après haut puis gauche")

    swipe(at: point, dx: 26, dy: 0)
    let left = frame(window)
    require(abs(left.minX - corner.minX) <= 2 && abs(left.width - corner.width) <= 2 &&
            left.height > corner.height, "même côté et largeur que le coin")
    let leftTitle = CGPoint(x: left.midX, y: left.minY + 13)
    swipe(at: leftTitle, dx: 0, dy: 40 * verticalSign)
    let filled = frame(window)
    require(filled.width > left.width && filled.height >= left.height, "deux glissés séparés restent indépendants")
    key(6)
    require(close(frame(window), original), "restauration finale")
case "screen":
    let source = NSScreen.screens.first!
    for code: CGKeyCode in [124, 123, 126, 125] {
        key(code, flags: [.maskCommand, .maskAlternate, .maskShift])
        let moved = frame(window)
        if close(moved, original) { continue }
        let sourceQuartz = CGRect(x: source.frame.minX, y: source.frame.maxY - source.frame.maxY,
                                  width: source.frame.width, height: source.frame.height)
        require(!sourceQuartz.contains(CGPoint(x: moved.midX, y: moved.midY)), "déplacement sur le second écran")
        key(6)
        require(close(frame(window), original), "restauration après changement d’écran")
        print("Écran secondaire : \(moved)")
        exit(0)
    }
    require(false, "un écran voisin")
default:
    fatalError("Modes de vérification : keyboard, swipe, grid, split, turn, screen")
}
print("OK \(args[1])")
