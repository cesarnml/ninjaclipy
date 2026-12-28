import AppKit
import SwiftUI

// MARK: - Guide

/// Walks you through a macOS permission: opens the exact page and keeps a card beside System Settings with a picture
/// of the button to press. It follows the window and its dialogs by their size alone, which needs no permission.
final class Guide {
    private var card: NSPanel?
    private var timer: Timer?
    private var missing = 0
    private var started = Date()
    private var forAll = false   // allowed for some apps already; this is about the rest
    private var leaving: Date?   // when the dialog on the card went away
    private var refused: Bool?   // on the list with nothing allowed; nil until macOS has answered
    private var asked: Date?     // when that was last asked
    private var asking = false
    private var password = false // its password box is up
    private var picked = false   // macOS took a password over the list of apps, so there's something on it
    let model = GuideModel()
    var onDone: (() -> Void)?

    /// 27.3 replaced the switches on this page with a list and a + button.
    static var hasPlusList: Bool { if #available(macOS 27.3, *) { return true }; return false }

    var running: Bool { timer != nil }

    func start() {
        stop()
        missing = 0
        started = Date()
        forAll = PastePermission.ready
        picked = false; password = false; model.always = []
        model.forSome = forAll
        leaving = nil; refused = nil; asked = nil
        model.page = !Self.hasPlusList ? .flip : forAll ? .remove : .plus
        PastePermission.ask()
        NSWorkspace.shared.open(URL(string: "x-apple.systempreferences:com.apple.settings.PrivacySecurity.extension?Privacy_Accessibility")!)
        let t = Timer(timeInterval: 0.25, repeats: true) { [weak self] _ in self?.tick() }
        RunLoop.main.add(t, forMode: .common)
        timer = t
    }

    func stop() {
        if running, chose { Prefs.choseApps = true }
        timer?.invalidate(); timer = nil
        card?.orderOut(nil)
        card = nil
    }

    private func tick() {
        // With Choose Apps there may be more to add: that's over when its dialog closes.
        if forAll || model.page == .apps ? PastePermission.forEverything : PastePermission.ready { finish(); return }
        if Date().timeIntervalSince(started) > 600 { stop(); return }
        guard Guide.settingsInFront, let f = Guide.settingsFrame() else {
            card?.orderOut(nil)
            missing += 1
            if missing > 4, NSRunningApplication.runningApplications(withBundleIdentifier: "com.apple.systempreferences").isEmpty, chose { finish(); return }  // System Settings was closed after picking
            if missing > 240 { stop() }  // a minute without System Settings: they moved on
            return
        }
        missing = 0
        let sheets = Guide.sheets(over: f)
        if model.page == .apps {
            let locked = sheets.contains { $0.width < 340 }
            if locked { password = true } else if password, !sheets.isEmpty { picked = true; password = false }
            let on = Set(AgentApp.here.map(\.id).filter(PastePermission.covers))
            if on != model.always { model.always = on }
        }
        turn(to: SetupPage.now(sheets: sheets, was: model.page, partly: PastePermission.any, refused: refused ?? false))
        guard running else { return }
        // Taken off some other way: don't keep asking for it.
        if model.page == .remove, !forAll, leaving == nil, Date().timeIntervalSince(asked ?? .distantPast) > 3 { askIfRefused() }
        let size = GuideCard.size
        let vis = (NSScreen.screens.first { $0.frame.intersects(f) } ?? NSScreen.main)?.visibleFrame ?? f
        // Beside the window where there's room; otherwise over its sidebar, which isn't needed here.
        var x = f.minX - size.width - 12
        if x < vis.minX { x = f.maxX + 12 }
        if x + size.width > vis.maxX { x = max(vis.minX, f.minX + min(232, f.width * 0.35) - size.width + 8) }
        let y = min(max(f.midY - size.height / 2, vis.minY), vis.maxY - size.height)
        place(&card, NSRect(origin: NSPoint(x: x, y: y), size: size)) {
            let v = FirstClickHost(rootView: GuideCard(model: model, close: { [weak self] in self?.stop() }))
            return v
        }
    }

    /// They went through Choose Apps and left something on the list, on Ask First too.
    private var chose: Bool { model.page == .apps && PastePermission.any && (picked || AgentApp.all.contains { PastePermission.covers($0.id) } || PastePermission.ready) }

    private func finish() {
        stop()
        onDone?()
    }

    /// After Done or a password, macOS takes a moment to open the next box or change its answer. Wait for it, or the card flickers.
    private func turn(to page: SetupPage) {
        guard page != model.page else { leaving = nil; return }
        if model.page == .apps || model.page.asksPassword, !page.asksPassword {
            guard let l = leaving else { leaving = Date(); refused = nil; return }
            let waited = Date().timeIntervalSince(l)
            if refused == nil, waited > 0.5 { askIfRefused() }
            if waited < 1 || (refused == nil && waited < 3) { return }
        }
        if [.plus, .again, .remove].contains(page), chose { finish(); return }
        leaving = nil
        model.page = page
    }

    private func askIfRefused() {
        guard !asking else { return }
        asking = true
        asked = Date()
        PastePermission.refused { [weak self] r in self?.asking = false; self?.refused = r }
    }

    private func place(_ panel: inout NSPanel?, _ frame: NSRect, _ content: () -> NSView) {
        if panel == nil {
            let p = NSPanel(contentRect: frame, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
            p.level = .floating
            p.isOpaque = false
            p.backgroundColor = .clear
            p.hasShadow = false
            p.hidesOnDeactivate = false
            p.isReleasedWhenClosed = false
            p.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
            p.contentView = content()
            panel = p
        }
        if panel?.frame != frame { panel?.setFrame(frame, display: true) }
        if panel?.isVisible == false { panel?.orderFrontRegardless() }
    }

    /// False once you've gone to another app: the guide waits out of the way. macOS's own password
    /// and permission boxes aren't regular apps, so it stays put for those.
    private static var settingsInFront: Bool {
        guard let a = NSWorkspace.shared.frontmostApplication, a.activationPolicy == .regular else { return true }
        return a.bundleIdentifier == "com.apple.systempreferences"
    }

    /// Its windows, biggest first, in screen coordinates from the top. Bounds are readable without Screen Recording.
    private static func windows() -> [CGRect] {
        guard let app = NSRunningApplication.runningApplications(withBundleIdentifier: "com.apple.systempreferences").first, !app.isHidden,
              let list = CGWindowListCopyWindowInfo([.optionOnScreenOnly, .excludeDesktopElements], kCGNullWindowID) as? [[String: Any]]
        else { return [] }
        return list.compactMap { w in
            guard w[kCGWindowOwnerPID as String] as? pid_t == app.processIdentifier, w[kCGWindowLayer as String] as? Int == 0,
                  let b = w[kCGWindowBounds as String] as? NSDictionary else { return nil }
            return CGRect(dictionaryRepresentation: b)
        }.sorted { $0.width * $0.height > $1.width * $1.height }
    }

    /// The System Settings window, in AppKit's coordinates.
    static func settingsFrame() -> NSRect? {
        // A file picker on top is wider than tall; the settings window is the tallest.
        guard let r = windows().filter({ $0.width > 600 && $0.height > 400 }).max(by: { $0.height < $1.height }), let main = NSScreen.screens.first else { return nil }
        return NSRect(x: r.minX, y: main.frame.maxY - r.maxY, width: r.width, height: r.height)
    }

    /// The dialogs in the middle of it: its own, and macOS's password box (260 wide), which also counts as its window.
    private static func sheets(over f: NSRect) -> [CGSize] {
        windows().filter { (240...600).contains($0.width) && $0.height > 200 && abs($0.midX - f.midX) < 40 }.map(\.size)
    }
}
