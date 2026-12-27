import AppKit
import SwiftUI

// MARK: - Windows that come to you

/// Our windows open on the desktop and screen you're on, and NinjaClipy is in ⌘Tab and the Dock while one is open.
enum Stage {
    /// Pure: the same window, centered on another screen and no larger than it.
    static func moved(_ f: NSRect, to v: NSRect) -> NSRect {
        let s = NSSize(width: min(f.width, v.width), height: min(f.height, v.height))
        return NSRect(x: v.midX - s.width / 2, y: v.midY - s.height / 2, width: s.width, height: s.height)
    }

    /// Pure: a remembered frame, no smaller than it may be and inside the screen.
    static func fitted(_ f: NSRect, atLeast m: NSSize, in v: NSRect) -> NSRect {
        let s = NSSize(width: max(m.width, min(f.width, v.width)), height: max(m.height, min(f.height, v.height)))
        return NSRect(x: max(v.minX, min(f.minX, v.maxX - s.width)), y: max(v.minY, min(f.minY, v.maxY - s.height)), width: s.width, height: s.height)
    }

    /// The one you're on.
    static var screen: NSScreen {
        NSScreen.screens.first { NSMouseInRect(NSEvent.mouseLocation, $0.frame, false) } ?? NSScreen.main ?? NSScreen.screens[0]
    }

    private static func open(_ w: NSWindow) -> Bool { (w.isVisible || w.isMiniaturized) && w.styleMask.contains(.titled) }

    static func present(_ w: NSWindow) {
        w.collectionBehavior = [.moveToActiveSpace, .fullScreenAuxiliary]
        // Left open on another desktop: without this, macOS would take you to it.
        if w.isVisible, !w.isOnActiveSpace { w.orderOut(nil) }
        let mouse = NSEvent.mouseLocation
        if let here = NSScreen.screens.first(where: { NSMouseInRect(mouse, $0.frame, false) }), !here.frame.intersects(w.frame) || w.screen.map({ $0 != here }) == true {
            w.setFrame(moved(w.frame, to: here.visibleFrame), display: false)
        }
        NSApp.setActivationPolicy(.regular)
        w.orderFrontRegardless()
        NSApp.activate(ignoringOtherApps: true)
        w.makeKeyAndOrderFront(nil)
    }

    /// The last one closing gives the keyboard back to the app you came from.
    static func closed(_ w: NSWindow?, hide: Bool = true) {
        guard !NSApp.windows.contains(where: { $0 !== w && open($0) }) else { return }
        if hide { NSApp.hide(nil) }
        settle()
    }

    /// Out of ⌘Tab and the Dock once no window is left, the updater's included. A minimized one still counts.
    static func settle() {
        // Once it's gone: changing this while the window is closing can bring NinjaClipy back to the front.
        DispatchQueue.main.async {
            if !NSApp.windows.contains(where: { open($0) }) { NSApp.setActivationPolicy(.accessory) }
        }
    }
}

// MARK: - The window

enum Tab: Int, CaseIterable {
    case shelf, settings, about
    var title: String { ["Shelf", "Settings", "About"][rawValue] }
    var symbol: String { ["square.stack.fill", "gearshape.fill", "info.circle.fill"][rawValue] }
}

struct MainView: View {
    @ObservedObject var model: ShelfModel
    let shelf: Shelf
    weak var app: AppDelegate?

    var body: some View {
        VStack(spacing: 0) {
            header
            switch model.tab {
            case .shelf:
                ShelfView(model: model, shelf: shelf, changed: { [weak app] in app?.showCount() },
                          zoom: { [weak app] ids, id in if let app { app.viewer.show(ids, at: id, app: app) } }, dragged: { [weak app] in app?.bundleDragged() })
            case .settings:
                SettingsView(app: app).frame(maxWidth: .infinity, maxHeight: .infinity)
            case .about:
                AboutView(update: { [weak app] in app?.updates.check() }).frame(maxWidth: .infinity, maxHeight: .infinity)
            }
        }
        .background(Look.ground)
        .ignoresSafeArea()
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    /// Runs up under the window's own buttons.
    private var header: some View {
        HStack(alignment: .bottom, spacing: 10) {
            ForEach(Tab.allCases.filter { Prefs.setupDone || $0 != .settings }, id: \.self) { t in
                KeyTab(title: t.title, symbol: t.symbol, on: model.tab == t) { model.tab = t }
                    .help("\(t.title) (⌘\(t.rawValue + 1))").accessibilityAddTraits(model.tab == t ? .isSelected : [])
            }
        }
        .padding(.bottom, 18)
        .frame(maxWidth: .infinity).frame(height: 84, alignment: .bottom)
        .overlay(alignment: .bottomTrailing) {
            if model.tab != .about, let n = NSImage(named: "NinjaPeek") { Image(nsImage: n).padding(.trailing, 28).allowsHitTesting(false).accessibilityHidden(true) }
        }
        .background(Look.header)
    }
}

/// One window for everything, so there's one icon in the Dock and in ⌘Tab.
final class MainWindow: NSObject, NSWindowDelegate {
    /// The best size for Settings is also the smallest there is, so nothing can be cut off. It fits a 13-inch Air with the Dock showing.
    static let size = NSSize(width: 1040, height: 700)
    /// On a screen smaller than that, all of the screen.
    private static var least: NSSize { let v = Stage.screen.visibleFrame.size; return NSSize(width: min(size.width, v.width), height: min(size.height, v.height)) }
    private var window: NSWindow?
    private var monitor: Any?
    private weak var app: AppDelegate?
    let model = ShelfModel()

    private static func frameName(_ s: NSScreen) -> String { "Main \(Int(s.frame.width))x\(Int(s.frame.height))" }

    /// The shelf is what you're looking at.
    var showsShelf: Bool { NSApp.isActive && window?.isKeyWindow == true && window?.isOnActiveSpace == true && model.tab == .shelf }

    func show(_ tab: Tab, _ app: AppDelegate) {
        self.app = app
        if tab == .shelf { model.filter = .all }
        model.tab = tab
        model.refresh()
        if window == nil {
            let host = NSHostingController(rootView: MainView(model: model, shelf: app.shelf, app: app))
            host.sizingOptions = []  // the size is ours to say, below
            let w = NSWindow(contentViewController: host)
            w.title = "NinjaClipy"
            w.styleMask = [.titled, .closable, .miniaturizable, .resizable, .fullSizeContentView]
            w.titlebarAppearsTransparent = true
            w.titleVisibility = .hidden
            w.isReleasedWhenClosed = false
            w.delegate = self
            w.setContentSize(Self.least)
            w.minSize = Self.least  // the title bar is part of it
            w.center()
            // As you left it on this screen. A big monitor and the laptop each have their own.
            if w.setFrameUsingName(Self.frameName(Stage.screen)) {
                w.setFrame(Stage.fitted(w.frame, atLeast: Self.least, in: Stage.screen.visibleFrame), display: false)
            } else { w.setFrame(Stage.moved(w.frame, to: Stage.screen.visibleFrame), display: false) }
            window = w
        }
        guard let window else { return }
        if window.isMiniaturized { window.deminiaturize(nil) }
        Stage.present(window)
        if monitor == nil {
            monitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak self] e in self?.key(e) == true ? nil : e }
        }
    }

    /// Esc closes. On the shelf, Space enlarges the shot under the pointer and D deletes it, ⌘Z brings it back,
    /// ⌘A picks everything and ⇧⌘A nothing.
    private func key(_ e: NSEvent) -> Bool {
        // Return still held down from picking the command in Raycast isn't a yes.
        if model.confirming, e.isARepeat, [36, 76].contains(e.keyCode) { return true }
        guard let w = window, w.isKeyWindow, w.attachedSheet == nil, !KeyRecorder.recording else { return false }
        let flags = e.modifierFlags.intersection([.command, .option, .control, .shift])
        if e.keyCode == 53, flags.isEmpty {
            w.close()
            return true
        }
        guard model.tab == .shelf else { return false }
        switch (e.keyCode, flags) {
        case (49, []):
            guard let id = model.hovered else { return false }  // Space also presses buttons
            if !e.isARepeat { model.enlarge?(id) }
        default:
            // By letter, since A moves on French keyboards; by place where the layout has no A.
            var c = e.charactersIgnoringModifiers?.lowercased() ?? ""
            if c.unicodeScalars.first?.isASCII != true { c = [0: "a", 2: "d", 6: "z"][e.keyCode] ?? "" }
            switch (c, flags) {
            case ("a", .command): model.pickAll?()
            case ("a", [.command, .shift]): model.pickNone?()
            case ("z", .command): return model.undelete?() == true
            case ("d", []), ("\u{7F}", []):  // ⌫ too
                guard let id = model.hovered else { return false }
                if !e.isARepeat { model.delete?(id) }
            default: return false
            }
        }
        return true
    }

    func close() { window?.close() }

    /// Out of the Dock again, as it was.
    func unminimize() -> Bool {
        guard let w = window, w.isMiniaturized else { return false }
        w.deminiaturize(nil)
        return true
    }

    /// Its own minimum isn't always asked, by window managers for one.
    func windowWillResize(_ w: NSWindow, to s: NSSize) -> NSSize { NSSize(width: max(s.width, Self.least.width), height: max(s.height, Self.least.height)) }

    /// The keys are the shelf's again once Delete All has been answered.
    func windowDidEndSheet(_ n: Notification) { if NSApp.isActive { window?.makeKeyAndOrderFront(nil) } }

    func windowWillClose(_ n: Notification) {
        monitor.map(NSEvent.removeMonitor)
        monitor = nil
        if let w = window, !w.styleMask.contains(.fullScreen), let s = w.screen { w.saveFrame(usingName: Self.frameName(s)) }
        let w = window
        window = nil  // built afresh next time, so nothing in it runs while it's closed
        model.confirming = false
        model.hovered = nil
        app?.shelf.forgetDropped()
        // While you're being shown where to click, that card has to stay up.
        Stage.closed(w, hide: app?.guide.running != true)
    }
}

// MARK: - About

struct AboutView: View {
    let update: () -> Void
    private let info = Bundle.main.infoDictionary
    private var version: String { info?["CFBundleShortVersionString"] as? String ?? "" }

    var body: some View {
        HStack(spacing: 56) { ninja(300); words }.padding(32)
    }

    private func ninja(_ h: CGFloat) -> some View {
        ZStack(alignment: .bottom) {
            RoundedRectangle(cornerRadius: 28).fill(LinearGradient(colors: [ninjaRed, ninjaRed.opacity(0.78)], startPoint: .top, endPoint: .bottom))
                .frame(width: h * 0.95, height: h * 0.8)
            if let n = NSImage(named: "Ninja") { Image(nsImage: n).resizable().scaledToFit().frame(height: h).padding(.bottom, 14) }
        }
        .accessibilityHidden(true)
    }

    private var words: some View {
        VStack(alignment: .leading, spacing: 18) {
            VStack(alignment: .leading, spacing: 6) {
                Text("NinjaClipy").font(.system(size: 38, weight: .heavy, design: .rounded))
                Text("Copy a few screenshots, paste them all at once.").font(.title3).foregroundStyle(.secondary)
            }
            HStack(spacing: 10) {
                Text("Version \(version)").monospacedDigit()
                Button("Check for Updates…", action: update).controlSize(.small)
            }
            VStack(alignment: .leading, spacing: 4) {
                link("Website", "globe", "https://ninjaclipy.vercel.app")
                link("Source code on GitHub", "chevron.left.forwardslash.chevron.right", "https://github.com/cesarnml/ninjaclipy")
                link("What's new", "sparkles", "https://github.com/cesarnml/ninjaclipy/releases")
                link("Report a problem or an idea", "bubble.left.fill", "https://github.com/cesarnml/ninjaclipy/issues")
            }
            VStack(alignment: .leading, spacing: 4) {
                Text("Your screenshots stay on this Mac until you paste them somewhere, and delete themselves after 24 hours.")
                HStack(spacing: 4) {
                    Text("Free and open source. Made by")
                    Link("Cesar", destination: URL(string: "https://codewithcesar.blog")!).foregroundStyle(Look.coral)
                }
            }
            .font(.callout).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: 400, alignment: .leading)
    }

    private func link(_ title: String, _ symbol: String, _ to: String) -> some View {
        Link(destination: URL(string: to)!) {
            HStack(spacing: 10) {
                Image(systemName: symbol).font(.system(size: 13, weight: .semibold)).foregroundStyle(Look.coral).frame(width: 22)
                Text(title).foregroundStyle(Color.primary)
                Image(systemName: "arrow.up.right").font(.system(size: 9, weight: .bold)).foregroundStyle(Color.secondary)
            }
            .frame(height: 26).contentShape(Rectangle())
        }
        .help(to)
    }
}

// MARK: - Raycast

/// `ninjaclipy://shelf` and friends, for Raycast and other launchers. Any app or web page can open one, so deleting
/// asks first, and pasting is only for launchers you run yourself.
enum Command: String, CaseIterable {
    case paste, zoom, shelf, settings, clearBundle = "clear-bundle", clear
    var name: String {
        switch self {
        case .paste: return "NinjaClipy Paste"
        case .zoom: return "NinjaClipy Zoom"
        case .shelf: return "NinjaClipy Shelf"
        case .settings: return "NinjaClipy Settings"
        case .clearBundle: return "Clear NinjaClipy Bundle"
        case .clear: return "Clear NinjaClipy Shelf"
        }
    }
    var link: String { "ninjaclipy://\(rawValue)" }
    /// One of Raycast's own icons: it takes no others from an import.
    var icon: String {
        switch self {
        case .paste: return "image"
        case .zoom: return "magnifying-glass"
        case .shelf: return "layers"
        case .settings: return "cog"
        case .clearBundle: return "eraser"
        case .clear: return "trash"
        }
    }

    init?(_ u: URL) {
        guard u.scheme?.lowercased() == "ninjaclipy", let h = u.host?.lowercased() else { return nil }
        self.init(rawValue: h)
    }
}

/// Apps that open links because you picked a command in them, never because a web page asked.
enum Launcher {
    static let raycast = "com.raycast.macos"
    static let known: Set<String> = [raycast, "com.runningwithcrayons.Alfred", "at.obdev.LaunchBar"]

    /// The launcher that sent the link being opened right now, if one did.
    static func sender() -> String? {
        guard let pid = NSAppleEventManager.shared().currentAppleEvent?.attributeDescriptor(forKeyword: keySenderPIDAttr)?.int32Value else { return nil }
        return launcher(behind: pid) { b in !NSRunningApplication.runningApplications(withBundleIdentifier: b).isEmpty }
    }

    /// Raycast's helpers count as Raycast. It sends a link through one that quits right away, often before we can look:
    /// a sender that's already gone is taken for a launcher that's running. A browser is still there after opening a link.
    static func launcher(behind sender: pid_t, isRunning: (String) -> Bool) -> String? {
        var pid = sender
        for _ in 0..<4 where pid > 1 {
            if let b = NSRunningApplication(processIdentifier: pid)?.bundleIdentifier, known.contains(b) { return b }
            var info = proc_bsdinfo()
            guard proc_pidinfo(pid, PROC_PIDTBSDINFO, 0, &info, Int32(MemoryLayout<proc_bsdinfo>.size)) > 0 else {
                guard pid == sender, errno == ESRCH else { return nil }
                return isRunning(raycast) ? raycast : known.first(where: isRunning)
            }
            pid = Int32(info.pbi_ppid)
        }
        return nil
    }
}

enum Raycast {
    private static var app: URL? { NSWorkspace.shared.urlForApplication(withBundleIdentifier: Launcher.raycast) }
    static var installed: Bool { app != nil }

    /// Raycast doesn't say which commands it has. One that ran from there is certainly in it.
    enum State { case new, sent, added }
    static func state(_ c: Command) -> State {
        Prefs.raycastSeen.contains(c.rawValue) ? .added : Prefs.raycastSent.contains(c.rawValue) ? .sent : .new
    }

    /// Raycast's own import page, with our commands filled in. Raycast 2 moved it.
    static func importURL(_ commands: [Command] = Command.allCases, v2: Bool) -> URL? {
        func json(_ o: Any) -> String {
            let d = (try? JSONSerialization.data(withJSONObject: o, options: [.sortedKeys, .withoutEscapingSlashes])) ?? Data()
            return String(decoding: d, as: UTF8.self).addingPercentEncoding(withAllowedCharacters: .alphanumerics) ?? ""
        }
        let all = commands.map { v2 ? ["name": $0.name, "link": $0.link, "iconName": $0.icon] : ["name": $0.name, "link": $0.link] }
        return URL(string: v2 ? "raycast://extensions/raycast/quicklinks/import-quicklinks?context=\(json(all))"
                              : "raycast://quicklinks/import?" + all.map { "quicklinks=\(json($0))" }.joined(separator: "&"))
    }

    static func add(_ commands: [Command]) {
        let v = app.flatMap { Bundle(url: $0)?.infoDictionary?["CFBundleShortVersionString"] as? String } ?? ""
        guard let u = importURL(commands, v2: (Int(v.prefix { $0 != "." }) ?? 0) >= 2), NSWorkspace.shared.open(u) else { return }
        Prefs.raycastSent.formUnion(commands.map(\.rawValue))
    }
}
