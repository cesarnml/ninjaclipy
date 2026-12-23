import AppKit
import Carbon.HIToolbox
import UniformTypeIdentifiers

// MARK: - Shortcuts

/// A shortcut: a physical key plus modifiers, so it works in Thai and other layouts.
struct KeyCombo: Codable, Equatable {
    let code: UInt32
    let mods: UInt32   // Carbon's flags
    let key: String    // as written on the key

    static let paste = KeyCombo(code: UInt32(kVK_ANSI_V), mods: UInt32(optionKey | cmdKey), key: "V")
    static let shelf = KeyCombo(code: UInt32(kVK_ANSI_V), mods: UInt32(controlKey | optionKey | cmdKey), key: "V")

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
    static var forEverything: Bool {
        if #available(macOS 27.3, *) { return check([kAXTrustedCheckTargetAllApplications as String], ask: false) }
        return AXIsProcessTrusted()
    }

    /// Allowed for the whole Mac or for at least one app: set up, as far as you're concerned.
    static var any: Bool { AXIsProcessTrusted() }

    static func covers(_ app: String) -> Bool {
        if #available(macOS 27.3, *) { return forEverything || check([app], ask: false) }
        return AXIsProcessTrusted()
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
        // Electron apps (Claude, Codex) answer only once asked to. Off again right after: it costs them work.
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
        CFPreferencesAppSynchronize("com.apple.symbolichotkeys" as CFString)
        let all = CFPreferencesCopyAppValue("AppleSymbolicHotKeys" as CFString, "com.apple.symbolichotkeys" as CFString) as? [String: Any]
        func keys(_ id: String, _ fallback: String) -> String? {
            let k = describe(all?[id] as? [String: Any]) ?? fallback
            return k == "Off" ? nil : k
        }
        return (keys("31", "⌃⇧⌘4"), keys("29", "⌃⇧⌘3"))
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

    static func openSettings() {
        NSWorkspace.shared.open(URL(string: "x-apple.systempreferences:com.apple.Keyboard-Settings.extension?Shortcuts")!)
    }
}

