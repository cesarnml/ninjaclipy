import AppKit
import IOKit.hid
import Carbon.HIToolbox
import UniformTypeIdentifiers

// MARK: - Shortcuts

/// A shortcut: a physical key plus modifiers, so it works in Thai and other layouts.
struct KeyCombo: Codable, Equatable {
    let code: UInt32
    let mods: UInt32   // Carbon's flags
    let key: String    // as written on the key

    static let paste = KeyCombo(code: UInt32(kVK_ANSI_V), mods: UInt32(optionKey | cmdKey), key: "V")
    static let shelf = KeyCombo(code: UInt32(kVK_ANSI_S), mods: UInt32(controlKey | optionKey | cmdKey), key: "S")

    static let signs: [(flag: NSEvent.ModifierFlags, carbon: Int, sign: String)] = [
        (.control, controlKey, "⌃"), (.option, optionKey, "⌥"), (.shift, shiftKey, "⇧"), (.command, cmdKey, "⌘"),
    ]
    static func text(_ f: NSEvent.ModifierFlags) -> String { signs.filter { f.contains($0.flag) }.map(\.sign).joined() }

    var text: String { Self.signs.filter { mods & UInt32($0.carbon) != 0 }.map(\.sign).joined() + key }
    var flags: NSEvent.ModifierFlags { Self.signs.reduce(into: []) { if mods & UInt32($1.carbon) != 0 { $0.insert($1.flag) } } }

    /// nil unless it has two modifiers, ⌘ or ⌃ among them: ⌘V or ⌘C would be lost to every app, and ⌥V types a character.
    init?(code: UInt16, flags: NSEvent.ModifierFlags) {
        guard !flags.isDisjoint(with: [.command, .control]), Self.text(flags).count > 1, let key = Self.name(code) else { return nil }
        self.init(code: UInt32(code), mods: Self.signs.reduce(0) { flags.contains($1.flag) ? $0 | UInt32($1.carbon) : $0 }, key: key)
    }
    init(code: UInt32, mods: UInt32, key: String) { self.code = code; self.mods = mods; self.key = key }

    private static func name(_ code: UInt16) -> String? {
        let special: [Int: String] = [
            kVK_Space: "Space", kVK_Return: "↩", kVK_Tab: "⇥", kVK_Delete: "⌫", kVK_ForwardDelete: "⌦",
            kVK_LeftArrow: "←", kVK_RightArrow: "→", kVK_UpArrow: "↑", kVK_DownArrow: "↓",
            kVK_Home: "↖", kVK_End: "↘", kVK_PageUp: "⇞", kVK_PageDown: "⇟",
            kVK_F1: "F1", kVK_F2: "F2", kVK_F3: "F3", kVK_F4: "F4", kVK_F5: "F5", kVK_F6: "F6",
            kVK_F7: "F7", kVK_F8: "F8", kVK_F9: "F9", kVK_F10: "F10", kVK_F11: "F11", kVK_F12: "F12",
        ]
        if let s = special[Int(code)] { return s }
        guard let source = TISCopyCurrentASCIICapableKeyboardLayoutInputSource()?.takeRetainedValue(),
              let raw = TISGetInputSourceProperty(source, kTISPropertyUnicodeKeyLayoutData) else { return nil }
        let data = Unmanaged<CFData>.fromOpaque(raw).takeUnretainedValue() as Data
        var dead: UInt32 = 0, n = 0, chars = [UniChar](repeating: 0, count: 4)
        let ok = data.withUnsafeBytes { b in
            UCKeyTranslate(b.bindMemory(to: UCKeyboardLayout.self).baseAddress!, code, UInt16(kUCKeyActionDisplay), 0,
                           UInt32(LMGetKbdType()), OptionBits(kUCKeyTranslateNoDeadKeysBit), &dead, 4, &n, &chars)
        }
        guard ok == noErr, n > 0 else { return nil }
        let s = String(utf16CodeUnits: chars, count: n).trimmingCharacters(in: .whitespacesAndNewlines.union(.controlCharacters))
        return s.isEmpty ? nil : s.uppercased()
    }

    /// One of macOS's own shortcuts that's switched on, such as Spotlight's.
    var usedByMac: Bool {
        var out: Unmanaged<CFArray>?
        guard CopySymbolicHotKeys(&out) == noErr, let all = out?.takeRetainedValue() as? [[String: Any]] else { return false }
        return all.contains {
            ($0[kHISymbolicHotKeyEnabled as String] as? Bool) == true
                && ($0[kHISymbolicHotKeyCode as String] as? NSNumber)?.uint32Value == code
                && (($0[kHISymbolicHotKeyModifiers as String] as? NSNumber)?.uint32Value ?? 0) & 0x1F00 == mods
        }
    }
}

// MARK: - Pressing Paste

func postCmdV() {
    let src = CGEventSource(stateID: .privateState)
    let v = CGKeyCode(kVK_ANSI_V)
    for down in [true, false] {
        let e = CGEvent(keyboardEventSource: src, virtualKey: v, keyDown: down)
        e?.flags = .maskCommand
        e?.post(tap: .cghidEventTap)
    }
}

/// macOS's permission to press Paste. From 27.3 it can cover the whole Mac or chosen apps only.
enum PastePermission {
    /// Dev check: "none", "refused", "some" or "all" in a file stands in for macOS's answer, to try setup without touching the real one.
    private static var pretend: String? {
        ProcessInfo.processInfo.environment["NINJACLIPY_PERMISSION"].flatMap { try? String(contentsOfFile: $0, encoding: .utf8).trimmingCharacters(in: .whitespacesAndNewlines) }
    }

    static var forEverything: Bool {
        if let p = pretend { return p == "all" }
        if #available(macOS 27.3, *) { return check([kAXTrustedCheckTargetAllApplications as String], ask: false) }
        return AXIsProcessTrusted()
    }

    /// In the list at all. macOS can say so even when no app has been chosen yet.
    static var any: Bool { pretend.map { $0 == "some" || $0 == "all" } ?? AXIsProcessTrusted() }

    /// On the list with nothing allowed. macOS answers "denied" for that, and "unknown" for an app that isn't on it.
    /// A running app keeps the first answer it got, so a second copy of this one asks and quits (`--refused`).
    static func refused(_ answer: @escaping (Bool) -> Void) {
        if let p = pretend { return answer(p == "refused") }
        let p = Process()
        p.executableURL = Bundle.main.executableURL
        p.arguments = ["--refused"]
        p.terminationHandler = { p in DispatchQueue.main.async { answer(p.terminationStatus == 0) } }
        do { try p.run() } catch { answer(false) }
    }
    static var refusedNow: Bool { IOHIDCheckAccess(kIOHIDRequestTypePostEvent) == kIOHIDAccessTypeDenied }

    /// It can paste: everywhere, or in chosen apps, the ones macOS asks about first included.
    static var ready: Bool {
        if let p = pretend { return p == "some" || p == "all" }
        guard any else { return false }
        if forEverything || Prefs.choseApps { return true }
        // Apps it was let into before count while they're closed too.
        if Prompt.readable.union(Prefs.letIn).contains(where: covers) { return true }
        guard let one = NSWorkspace.shared.runningApplications.first(where: { $0.activationPolicy == .regular && $0.bundleIdentifier.map(covers) == true })?.bundleIdentifier else { return false }
        Prefs.letIn.insert(one)
        return true
    }

    /// It pastes there, though macOS may ask you first.
    static func reaches(_ app: String) -> Bool { covers(app) || (any && Prefs.asks.contains(app)) }

    static func covers(_ app: String) -> Bool {
        if let p = pretend { return p == "all" || (p == "some" && app == "com.anthropic.claudefordesktop") }
        if #available(macOS 27.3, *) { return forEverything || check([app], ask: false) }
        return AXIsProcessTrusted()
    }

    /// Asks an app for something for real, which is what makes macOS put its question to you if the app is on Ask First.
    /// For an app that isn't on the list nothing happens. Every call asks again, even right after Not Now: one per paste.
    static func knock(pid: pid_t) {
        guard pretend == nil, #available(macOS 27.3, *) else { return }
        let app = AXUIElementCreateApplication(pid)
        AXUIElementSetMessagingTimeout(app, 1)
        var v: AnyObject?
        AXUIElementCopyAttributeValue(app, kAXMenuBarAttribute as CFString, &v)
    }

    /// The part of macOS that asks.
    static let asker = "com.apple.accessibility.universalAccessAuthWarn"

    /// macOS's question ("Allow … to temporarily control …?") is on screen.
    static var questionUp: Bool {
        guard let pid = NSRunningApplication.runningApplications(withBundleIdentifier: asker).first?.processIdentifier else { return false }
        let list = CGWindowListCopyWindowInfo([.optionOnScreenOnly, .excludeDesktopElements], kCGNullWindowID) as? [[String: Any]] ?? []
        return list.contains { $0[kCGWindowOwnerPID as String] as? pid_t == pid }
    }

    /// Asks macOS, which also lists NinjaClipy in System Settings, ready to be allowed.
    static func ask() {
        let key = kAXTrustedCheckOptionPrompt.takeUnretainedValue() as String
        _ = AXIsProcessTrustedWithOptions([key: true] as CFDictionary)
    }

    @available(macOS 27.3, *)
    private static func check(_ apps: [String], ask: Bool) -> Bool {
        AXIsProcessTrustedWithOptions([
            kAXTrustedCheckOptionPrompt.takeUnretainedValue() as String: ask,
            kAXTrustedCheckOptionTargetBundleIdentifier as String: apps as CFArray,
        ] as CFDictionary)
    }
}

/// Chooses Paste (⌘V) in an app's own menu bar. Works where macOS allows that one app but not key presses.
func pressPasteMenu(pid: pid_t) -> Bool {
    func get(_ e: AXUIElement, _ k: String) -> AnyObject? {
        var v: AnyObject?
        return AXUIElementCopyAttributeValue(e, k as CFString, &v) == .success ? v : nil
    }
    func kids(_ e: AXUIElement) -> [AXUIElement] { get(e, kAXChildrenAttribute) as? [AXUIElement] ?? [] }
    let app = AXUIElementCreateApplication(pid)
    AXUIElementSetMessagingTimeout(app, 1)
    guard let bar = get(app, kAXMenuBarAttribute), CFGetTypeID(bar) == AXUIElementGetTypeID() else { return false }
    for top in kids(bar as! AXUIElement) {
        for item in kids(top).flatMap(kids) where get(item, kAXMenuItemCmdCharAttribute) as? String == "V"
            && (get(item, kAXMenuItemCmdModifiersAttribute) as? Int ?? 0) == 0 {
            return AXUIElementPerformAction(item, kAXPressAction as CFString) == .success
        }
    }
    return false
}

// MARK: - Where you're typing

/// Finds the text box in use, so a popup can sit beside it. Needs the paste permission; without it, nil.
enum TypingSpot {
    static func box(in app: NSRunningApplication) -> NSRect? {
        guard let bid = app.bundleIdentifier, PastePermission.covers(bid) else { return nil }
        let e = AXUIElementCreateApplication(app.processIdentifier)
        AXUIElementSetMessagingTimeout(e, 0.2)
        if let r = focused(e) { return r }
        // Electron apps (Claude, ChatGPT) answer only once asked to. Off again right after: it costs them work.
        let key = "AXManualAccessibility" as CFString
        var was: AnyObject?
        guard AXUIElementCopyAttributeValue(e, key, &was) == .success, (was as? Bool) != true,
              AXUIElementSetAttributeValue(e, key, kCFBooleanTrue) == .success else { return nil }
        defer { AXUIElementSetAttributeValue(e, key, kCFBooleanFalse) }
        return focused(e)
    }

    private static func focused(_ app: AXUIElement) -> NSRect? {
        func get(_ e: AXUIElement, _ k: String) -> AnyObject? {
            var v: AnyObject?
            return AXUIElementCopyAttributeValue(e, k as CFString, &v) == .success ? v : nil
        }
        guard let f = get(app, kAXFocusedUIElementAttribute), CFGetTypeID(f) == AXUIElementGetTypeID() else { return nil }
        let el = f as! AXUIElement
        guard let role = get(el, kAXRoleAttribute) as? String, [kAXTextAreaRole, kAXTextFieldRole, kAXComboBoxRole].contains(role),
              let p = get(el, kAXPositionAttribute), CFGetTypeID(p) == AXValueGetTypeID(),
              let s = get(el, kAXSizeAttribute), CFGetTypeID(s) == AXValueGetTypeID() else { return nil }
        var pos = CGPoint.zero, size = CGSize.zero
        guard AXValueGetValue(p as! AXValue, .cgPoint, &pos), AXValueGetValue(s as! AXValue, .cgSize, &size),
              size.width > 1, size.height > 1, let main = NSScreen.screens.first else { return nil }
        // A terminal or editor is one box the size of its window: no help in finding where you are.
        guard size.height < main.frame.height * 0.45 else { return nil }
        return NSRect(x: pos.x, y: main.frame.maxY - pos.y - size.height, width: size.width, height: size.height)
    }

    /// The app's front window, from its bounds alone, which needs no permission.
    static func window(of app: NSRunningApplication) -> NSRect? {
        guard let main = NSScreen.screens.first,
              let list = CGWindowListCopyWindowInfo([.optionOnScreenOnly, .excludeDesktopElements], kCGNullWindowID) as? [[String: Any]]
        else { return nil }
        for w in list where w[kCGWindowOwnerPID as String] as? pid_t == app.processIdentifier && w[kCGWindowLayer as String] as? Int == 0 {
            guard let b = w[kCGWindowBounds as String] as? NSDictionary, let r = CGRect(dictionaryRepresentation: b),
                  r.width > 200, r.height > 150 else { continue }
            return NSRect(x: r.minX, y: main.frame.maxY - r.maxY, width: r.width, height: r.height)
        }
        return nil
    }
}

// MARK: - Reading what's on screen

extension AXUIElement {
    func get(_ k: String) -> AnyObject? {
        var v: AnyObject?
        return AXUIElementCopyAttributeValue(self, k as CFString, &v) == .success ? v : nil
    }
    func element(_ k: String) -> AXUIElement? {
        guard let v = get(k), CFGetTypeID(v) == AXUIElementGetTypeID() else { return nil }
        return (v as! AXUIElement)
    }
    var role: String? { self.get(kAXRoleAttribute) as? String }
    /// What it's called.
    var words: [String] { [kAXTitleAttribute, kAXDescriptionAttribute, kAXValueAttribute].compactMap { self.get($0) as? String } }
    var height: CGFloat {
        guard let v = get(kAXSizeAttribute), CFGetTypeID(v) == AXValueGetTypeID() else { return 0 }
        var s = CGSize.zero
        AXValueGetValue(v as! AXValue, .cgSize, &s)
        return s.height
    }

    /// Everything inside that fits, looking at no more than `limit` things. Doesn't look inside one that fits.
    func all(where fits: (AXUIElement) -> Bool, limit: Int) -> [AXUIElement] {
        var out: [AXUIElement] = [], queue = [self], i = 0
        while i < queue.count, i < limit {
            let e = queue[i]
            i += 1
            if fits(e) { out.append(e) } else { queue += e.get(kAXChildrenAttribute) as? [AXUIElement] ?? [] }
        }
        return out
    }
}

// MARK: - What's in the prompt already

/// Reads the names of the pictures attached to the message being written, at the moment you paste. Nothing is kept.
enum Prompt {
    /// Apps known to name them, so finding none means there are none.
    static let readable = Set(AgentApp.all.map(\.id))

    /// nil when the app doesn't say.
    static func attached(pid: pid_t, bid: String) -> [String]? {
        guard PastePermission.covers(bid) else { return nil }
        let app = AXUIElementCreateApplication(pid)
        AXUIElementSetMessagingTimeout(app, 0.2)
        // Electron apps answer only once asked to. Off again right after: it costs them work.
        let key = "AXManualAccessibility"
        let was = app.get(key) as? Bool == true
        if !was { AXUIElementSetAttributeValue(app, key as CFString, kCFBooleanTrue) }  // ChatGPT reports an error, and does it
        defer { if !was { AXUIElementSetAttributeValue(app, key as CFString, kCFBooleanFalse) } }
        // The answer builds up over a moment, about 50 ms: good once it comes out the same twice. "None" waits a little longer.
        var last: [String]?
        let start = Date()
        while Date().timeIntervalSince(start) < (readable.contains(bid) ? 1 : 0.4) {
            let now = read(app)
            if let now, now == last, !now.isEmpty || Date().timeIntervalSince(start) > 0.25 { return now.isEmpty && !readable.contains(bid) ? nil : now }
            last = now
            usleep(60_000)
        }
        return nil
    }

    private static func read(_ app: AXUIElement) -> [String]? {
        guard let window = app.element(kAXFocusedWindowAttribute) ?? app.element(kAXMainWindowAttribute) else { return nil }
        let typing = [kAXTextAreaRole, kAXTextFieldRole]
        var box = app.element(kAXFocusedUIElementAttribute)
        if box?.role.map(typing.contains) != true {  // on a message or a button: the app sends pastes to its one text box
            let boxes = window.all(where: { $0.role == kAXTextAreaRole }, limit: 6000)
            box = boxes.count == 1 ? boxes[0] : nil
        }
        guard let box else { return nil }
        // Out from the text box to the whole composer, but not as far as the conversation.
        let most = box.height + 320
        var around = box
        for _ in 0..<12 {
            guard let up = around.element(kAXParentAttribute), up.role != "AXWebArea", up.role != kAXWindowRole, up.height <= most else { break }
            around = up
        }
        return around.all(where: { $0.role == kAXButtonRole }, limit: 1500).flatMap(\.words).filter(isPicture)
    }

    static func isPicture(_ s: String) -> Bool {
        let s = s.lowercased()
        return s.count < 300 && [".png", ".jpg", ".jpeg"].contains(where: s.hasSuffix)
    }

    /// Pure: which of `shots` (file names, oldest first) still have to go in. `twin`: the newest was left out because a
    /// picture pasted with ⌘V is there, and ⌘V would have pasted that very shot.
    static func missing(_ shots: [String], attached: [String], newestCopied: Bool) -> (paste: [Int], twin: Bool) {
        // Told as "x.png", "Remove x.png" or, in Claude's chat, "1798051260734_x.png".
        func has(_ file: String) -> Bool { attached.contains { $0 == file || $0.hasSuffix(" " + file) || $0.hasSuffix("_" + file) } }
        var out = shots.indices.filter { !has(shots[$0]) }
        let nameless = has("image.png")  // what the app calls a ⌘V picture
        guard nameless, newestCopied, let l = out.last, l == shots.count - 1 else { return (out, false) }
        out.removeLast()
        return (out, true)
    }
}

// MARK: - Clipboard

/// What was on the clipboard before a batch went through it, to put back afterwards.
struct ClipboardCopy {
    private var items: [[(NSPasteboard.PasteboardType, Data)]] = []

    /// nil when it can't be kept whole (too big): better the batch stays than half of what was there.
    init?(_ pb: NSPasteboard, limit: Int = 100 * 1024 * 1024) {
        var total = 0
        for item in pb.pasteboardItems ?? [] {
            var one: [(NSPasteboard.PasteboardType, Data)] = []
            let types = item.types
            for t in types {
                // A screenshot offers itself in a dozen formats, made on request: its PNG is enough.
                if types.contains(.png), t != .png, imageLike(t) { continue }
                guard let d = item.data(forType: t) else { continue }
                total += d.count
                if total > limit { return nil }
                one.append((t, d))
            }
            if !one.isEmpty { items.append(one) }
        }
    }

    private func imageLike(_ t: NSPasteboard.PasteboardType) -> Bool {
        UTType(t.rawValue)?.conforms(to: .image) ?? false
    }

    func restore(to pb: NSPasteboard) {
        pb.clearContents()
        pb.writeObjects(items.map { one in
            let i = NSPasteboardItem()
            for (t, d) in one { i.setData(d, forType: t) }
            return i
        })
    }
}

// MARK: - The Mac's own screenshot keys

/// The macOS shortcuts that copy a screenshot. Read only: macOS gives apps no way to change them.
enum MacKeys {
    /// nil where the shortcut is switched off.
    static func current() -> (selection: String?, screen: String?) {
        // For pictures in the docs: what a new Mac has, not this one.
        if ProcessInfo.processInfo.environment["NINJACLIPY_STOCK"] != nil { return ("⌃⇧⌘4", "⌃⇧⌘3") }
        return (keys("31", "⌃⇧⌘4"), keys("29", "⌃⇧⌘3"))
    }

    /// The ones that save a file. nil where it's switched off.
    static func saving() -> (selection: String?, screen: String?) {
        if ProcessInfo.processInfo.environment["NINJACLIPY_STOCK"] != nil { return ("⇧⌘4", "⇧⌘3") }
        return (keys("30", "⇧⌘4"), keys("28", "⇧⌘3"))
    }

    private static func keys(_ id: String, _ fallback: String) -> String? {
        CFPreferencesAppSynchronize("com.apple.symbolichotkeys" as CFString)
        let all = CFPreferencesCopyAppValue("AppleSymbolicHotKeys" as CFString, "com.apple.symbolichotkeys" as CFString) as? [String: Any]
        let k = describe(all?[id] as? [String: Any]) ?? fallback
        return k == "Off" ? nil : k
    }

    /// nil when the entry says nothing (never changed: the default stands).
    static func describe(_ e: [String: Any]?) -> String? {
        guard let e else { return nil }
        if (e["enabled"] as? NSNumber)?.boolValue == false { return "Off" }
        guard let p = (e["value"] as? [String: Any])?["parameters"] as? [NSNumber], p.count == 3 else { return nil }
        let m = p[2].intValue
        var out = ""
        for (bit, sign) in [(18, "⌃"), (19, "⌥"), (17, "⇧"), (20, "⌘")] where m & (1 << bit) != 0 { out += sign }
        let digits = [18: "1", 19: "2", 20: "3", 21: "4", 23: "5", 22: "6"]
        if let d = digits[p[1].intValue] { return out + d }
        guard let u = UnicodeScalar(p[0].intValue), p[0].intValue > 32, p[0].intValue < 127 else { return out + "key \(p[1])" }
        return out + String(Character(u)).uppercased()
    }

    private static let settings = "com.apple.systempreferences"
    /// Apple's Screenshot app's icon.
    static let icon: NSImage? = NSWorkspace.shared.urlForApplication(withBundleIdentifier: "com.apple.screenshot.launcher").map { NSWorkspace.shared.icon(forFile: $0.path) }
    /// macOS lets us pick Screenshots in the list. Without that it opens on whatever it likes.
    static var canChoose: Bool { PastePermission.covers(settings) }

    /// Always ends on Keyboard Shortcuts › Screenshots, whatever System Settings was showing.
    static func openSettings() {
        let page = URL(string: "x-apple.systempreferences:com.apple.Keyboard-Settings.extension?Shortcuts")!
        Task { @MainActor in
            let running = NSRunningApplication.runningApplications(withBundleIdentifier: settings).first
            guard canChoose else {
                // It opens the list only when starting out; already open, it can stay where it was.
                running?.terminate()
                for _ in 0..<30 where running?.isTerminated == false { try? await Task.sleep(nanoseconds: 100_000_000) }
                NSWorkspace.shared.open(page)
                return
            }
            NSWorkspace.shared.open(page)
            // The list slides in when it's ready, which takes a while the first time.
            let start = Date()
            var again = false
            while Date().timeIntervalSince(start) < 10 {
                try? await Task.sleep(nanoseconds: 120_000_000)
                guard let pid = NSRunningApplication.runningApplications(withBundleIdentifier: settings).first?.processIdentifier else { continue }
                if await Task.detached(operation: { chooseScreenshots(pid) }).value { return }
                // Showing the Keyboard page already, it can miss the first request. Ask once more, unless you've moved on.
                if !again, Date().timeIntervalSince(start) > 2.5, NSWorkspace.shared.frontmostApplication?.processIdentifier == pid {
                    again = true
                    NSWorkspace.shared.open(page)
                }
            }
        }
    }

    /// Selects Screenshots in the Keyboard Shortcuts list. False while it isn't there yet.
    private static func chooseScreenshots(_ pid: pid_t) -> Bool {
        let table = Bundle(path: "/System/Library/ExtensionKit/Extensions/KeyboardSettings.appex")
        let names = Set(["Screenshots shortcuts (AX_DESCRIPTION)", "Screenshots"].compactMap { table?.localizedString(forKey: $0, value: nil, table: "DefaultShortcutsTable") }
            + ["Screenshots shortcuts", "Screenshots"])
        let app = AXUIElementCreateApplication(pid)
        AXUIElementSetMessagingTimeout(app, 0.5)
        for sheet in app.all(where: { $0.role == kAXSheetRole }, limit: 1500) {
            for row in sheet.all(where: { $0.role == kAXRowRole }, limit: 1500) where !row.all(where: { !names.isDisjoint(with: $0.words) }, limit: 20).isEmpty {
                AXUIElementSetAttributeValue(row, kAXSelectedAttribute as CFString, kCFBooleanTrue)
                return row.get(kAXSelectedAttribute) as? Bool == true
            }
        }
        return false
    }
}
