// Uses a Mac the way a person does: looks, clicks, types, drags. Built and run by on_mac.sh on GitHub's Macs.
//   hand can                         may it click and take pictures here?
//   hand tree APP                    everything on screen in APP, with names and positions
//   hand find APP NAME               the middle of the thing called NAME, as "x y"
//   hand press APP NAME              clicks it with the real pointer. NAME can also be how its name begins
//   hand menu APP                    clicks the app's menu bar item
//   hand wait APP NAME [SECONDS]     until something with that name is there, 60 seconds at most unless told otherwise
//   hand click X Y [double|right]    hand move X Y    hand drag X1 Y1 X2 Y2    hand scroll X Y AMOUNT
//   hand type TEXT                   hand key cmd+shift+g
//   hand window APP                  the number of its front window, for screencapture -l
//   hand screens                     the sizes this screen can have    hand screen W H [2]   changes it, 2 for a sharp one
import AppKit
import ApplicationServices

let words = Array(CommandLine.arguments.dropFirst())
func stop(_ text: String) -> Never { FileHandle.standardError.write(Data((text + "\n").utf8)); exit(1) }
func word(_ i: Int) -> String { i < words.count ? words[i] : { stop("missing word \(i)") }() }
func number(_ i: Int) -> CGFloat { CGFloat(Double(word(i)) ?? 0) }
func pause(_ seconds: Double) { usleep(UInt32(seconds * 1_000_000)) }

func value(_ element: AXUIElement, _ name: String) -> CFTypeRef? {
    var result: CFTypeRef?
    return AXUIElementCopyAttributeValue(element, name as CFString, &result) == .success ? result : nil
}
func text(_ element: AXUIElement, _ name: String) -> String {
    guard let found = value(element, name) else { return "" }
    if let string = found as? String { return string }
    if let number = found as? NSNumber { return number.stringValue }
    return ""
}
func frame(_ element: AXUIElement) -> CGRect? {
    guard let p = value(element, "AXPosition"), let s = value(element, "AXSize") else { return nil }
    var point = CGPoint.zero, size = CGSize.zero
    AXValueGetValue(p as! AXValue, .cgPoint, &point)
    AXValueGetValue(s as! AXValue, .cgSize, &size)
    return CGRect(origin: point, size: size)
}
func app(_ name: String) -> NSRunningApplication {
    for _ in 0..<20 {
        if let found = NSWorkspace.shared.runningApplications.first(where: { $0.localizedName == name || $0.bundleIdentifier == name }) { return found }
        pause(0.5)
    }
    stop("\(name) isn't running")
}
/// Windows first, then the app's own menu bar items. The ordinary menu bar is left out because it is long.
func roots(_ name: String) -> [AXUIElement] {
    let element = AXUIElementCreateApplication(app(name).processIdentifier)
    AXUIElementSetMessagingTimeout(element, 5)
    var all = value(element, "AXWindows") as? [AXUIElement] ?? []
    if let extras = value(element, "AXExtrasMenuBar") { all.append(extras as! AXUIElement) }
    return all
}
func walk(_ element: AXUIElement, _ depth: Int, _ visit: (AXUIElement, Int) -> Bool) -> Bool {
    if visit(element, depth) { return true }
    guard depth < 40, let children = value(element, "AXChildren") as? [AXUIElement] else { return false }
    for child in children where walk(child, depth + 1, visit) { return true }
    return false
}
func names(_ element: AXUIElement) -> [String] {
    ["AXTitle", "AXDescription", "AXIdentifier", "AXValue", "AXHelp", "AXPlaceholderValue"].map { text(element, $0) }
}
func find(_ name: String, _ wanted: String, tries: Int = 10) -> CGPoint {
    for _ in 0..<tries {
        var controls: [CGRect] = [], others: [CGRect] = [], near: [CGRect] = []
        for root in roots(name) {
            _ = walk(root, 0) { element, _ in
                if names(element).contains(wanted), let box = frame(element), box.width > 0 {
                    let role = text(element, "AXRole")
                    if role.contains("Button") || role.contains("Field") || role.contains("MenuBarItem") || role.contains("CheckBox") { controls.append(box) } else { others.append(box) }
                } else if names(element).contains(where: { $0.hasPrefix(wanted) }), let box = frame(element), box.width > 0 { near.append(box) }
                return false
            }
        }
        if let box = controls.first ?? others.first ?? near.first { return CGPoint(x: box.midX, y: box.midY) }
        pause(0.5)
    }
    stop("nothing called \"\(wanted)\" in \(name)")
}

func mouse(_ type: CGEventType, _ point: CGPoint, _ button: CGMouseButton = .left, clicks: Int64 = 1) {
    let event = CGEvent(mouseEventSource: nil, mouseType: type, mouseCursorPosition: point, mouseButton: button)
    event?.setIntegerValueField(.mouseEventClickState, value: clicks)
    event?.post(tap: .cghidEventTap)
    pause(0.03)
}
func click(_ point: CGPoint, _ kind: String = "") {
    mouse(.mouseMoved, point); pause(0.15)
    if kind == "right" { mouse(.rightMouseDown, point, .right); mouse(.rightMouseUp, point, .right); return }
    mouse(.leftMouseDown, point); mouse(.leftMouseUp, point)
    if kind == "double" { mouse(.leftMouseDown, point, clicks: 2); mouse(.leftMouseUp, point, clicks: 2) }
}
let keys: [String: CGKeyCode] = ["return": 36, "tab": 48, "space": 49, "delete": 51, "escape": 53, "left": 123, "right": 124, "down": 125, "up": 126,
    "a": 0, "s": 1, "d": 2, "f": 3, "h": 4, "g": 5, "z": 6, "x": 7, "c": 8, "v": 9, "b": 11, "q": 12, "w": 13, "e": 14, "r": 15, "y": 16, "t": 17,
    "1": 18, "2": 19, "3": 20, "4": 21, "6": 22, "5": 23, "9": 25, "7": 26, "8": 28, "0": 29, "o": 31, "u": 32, "i": 34, "p": 35, "l": 37, "j": 38,
    "k": 40, ",": 43, "/": 44, "n": 45, "m": 46, ".": 47]

switch word(0) {
case "can":
    print("clicking \(AXIsProcessTrusted()), pictures \(CGPreflightScreenCaptureAccess())")
    for screen in NSScreen.screens { print("screen \(screen.frame.size) at \(screen.backingScaleFactor)x") }
case "tree":
    for root in roots(word(1)) {
        _ = walk(root, 0) { element, depth in
            let role = text(element, "AXRole").replacingOccurrences(of: "AX", with: "")
            let label = names(element).filter { !$0.isEmpty }.map { "\"\($0.prefix(80))\"" }.joined(separator: " ")
            let box = frame(element).map { "\(Int($0.minX)),\(Int($0.minY)) \(Int($0.width))x\(Int($0.height))" } ?? ""
            print(String(repeating: "  ", count: depth) + "\(role) \(label) \(box)")
            return false
        }
    }
case "find": let p = find(word(1), word(2)); print("\(Int(p.x)) \(Int(p.y))")
case "press":
    // An app that is only in the menu bar would close its panel on being activated.
    let target = app(word(1))
    if target.activationPolicy == .regular, !target.isActive { target.activate(); pause(0.3) }
    click(find(word(1), word(2)))
case "wait": _ = find(word(1), word(2), tries: 2 * (words.count > 3 ? Int(word(3)) ?? 60 : 60)); print("there: \(word(2))")
case "menu":
    let element = AXUIElementCreateApplication(app(word(1)).processIdentifier)
    guard let bar = value(element, "AXExtrasMenuBar"), let item = (value(bar as! AXUIElement, "AXChildren") as? [AXUIElement])?.first, let box = frame(item) else { stop("no menu bar item") }
    print("menu bar item: " + names(item).filter { !$0.isEmpty }.joined(separator: ", ")); click(CGPoint(x: box.midX, y: box.midY))
case "click": click(CGPoint(x: number(1), y: number(2)), words.count > 3 ? words[3] : "")
case "move": mouse(.mouseMoved, CGPoint(x: number(1), y: number(2)))
case "drag":
    let a = CGPoint(x: number(1), y: number(2)), b = CGPoint(x: number(3), y: number(4))
    mouse(.mouseMoved, a); pause(0.2); mouse(.leftMouseDown, a); pause(0.3)
    for step in 1...40 { let t = CGFloat(step) / 40; mouse(.leftMouseDragged, CGPoint(x: a.x + (b.x - a.x) * t, y: a.y + (b.y - a.y) * t)) }
    pause(0.5); mouse(.leftMouseUp, b)
case "scroll":
    mouse(.mouseMoved, CGPoint(x: number(1), y: number(2)))
    CGEvent(scrollWheelEvent2Source: nil, units: .pixel, wheelCount: 1, wheel1: Int32(number(3)), wheel2: 0, wheel3: 0)?.post(tap: .cghidEventTap)
case "type":
    for character in word(1) {
        let letters = Array(String(character).utf16)
        for down in [true, false] {
            let event = CGEvent(keyboardEventSource: nil, virtualKey: 0, keyDown: down)
            event?.flags = []        // or it's typed with the keys of an earlier shortcut still held
            event?.keyboardSetUnicodeString(stringLength: letters.count, unicodeString: letters)
            event?.post(tap: .cghidEventTap)
        }
        pause(0.02)
    }
case "key":
    var parts = word(1).split(separator: "+").map(String.init)
    let last = parts.removeLast()
    guard let code = keys[last] else { stop("no key called \(last)") }
    var flags: CGEventFlags = []
    for part in parts { flags.insert(["cmd": .maskCommand, "shift": .maskShift, "option": .maskAlternate, "ctrl": .maskControl][part] ?? []) }
    for down in [true, false] {
        let event = CGEvent(keyboardEventSource: nil, virtualKey: code, keyDown: down)
        event?.flags = flags
        event?.post(tap: .cghidEventTap)
        pause(0.05)
    }
    if !flags.isEmpty {
        let release = CGEvent(source: nil)
        release?.type = .flagsChanged; release?.flags = []
        release?.post(tap: .cghidEventTap)
    }
case "window":
    let id = app(word(1)).processIdentifier
    let list = CGWindowListCopyWindowInfo([.optionOnScreenOnly, .excludeDesktopElements], kCGNullWindowID) as? [[String: Any]] ?? []
    let mine = list.filter { ($0[kCGWindowOwnerPID as String] as? pid_t) == id && ($0[kCGWindowLayer as String] as? Int) == 0 }
    guard let first = mine.first?[kCGWindowNumber as String] as? Int else { stop("no window") }
    print(first)
case "screens", "screen":
    let display = CGMainDisplayID()
    let all = CGDisplayCopyAllDisplayModes(display, [kCGDisplayShowDuplicateLowResolutionModes: true] as CFDictionary) as? [CGDisplayMode] ?? []
    if word(0) == "screens" {
        print(Set(all.map { "\($0.width)x\($0.height)@\($0.pixelWidth / max($0.width, 1))" }).sorted().joined(separator: " "))
    } else {
        let sharp = words.count > 3 ? Int(word(3)) ?? 1 : 1
        guard let mode = all.first(where: { $0.width == Int(number(1)) && $0.height == Int(number(2)) && $0.pixelWidth / max($0.width, 1) == sharp }) else { stop("this screen can't be \(word(1)) x \(word(2)) at \(sharp)x") }
        var change: CGDisplayConfigRef?
        CGBeginDisplayConfiguration(&change)
        CGConfigureDisplayWithDisplayMode(change, display, mode, nil)
        print("screen: \(CGCompleteDisplayConfiguration(change, .forSession) == .success ? "changed" : "refused")")
    }
default: stop("don't know \(word(0))")
}
// Events are delivered after the process posts them, so don't leave too early.
pause(0.2)
