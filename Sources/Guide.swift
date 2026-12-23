import AppKit
import SwiftUI

// MARK: - Guide

/// Walks you through a macOS permission: opens the exact page, outlines the part of the System
/// Settings window to use, and keeps a card beside it saying what to click. Goes when it's done.
/// It follows the window by its frame alone, which needs no permission.
final class Guide {
    private var card: NSPanel?
    private var ring: NSPanel?
    private var timer: Timer?
    private var missing = 0
    private var started = Date()
    var onDone: (() -> Void)?

    /// 27.3 replaced the switches on this page with a list and a + button.
    static var hasPlusList: Bool { if #available(macOS 27.3, *) { return true }; return false }

    static var steps: [String] {
        if hasPlusList {
            return ["Click the small + under the list. Scroll down if you can't see it.",
                    "Choose NinjaClipy. If it isn't offered, click Choose App… and pick it from Applications.",
                    "Allow it, then confirm with Touch ID or your password."]
        }
        return ["Find NinjaClipy in the list.", "Turn on the switch beside it.", "Confirm with Touch ID or your password."]
    }

    var running: Bool { timer != nil }

    func start() {
        stop()
        missing = 0
        started = Date()
        PastePermission.ask()
        NSWorkspace.shared.open(URL(string: "x-apple.systempreferences:com.apple.settings.PrivacySecurity.extension?Privacy_Accessibility")!)
        let t = Timer(timeInterval: 0.25, repeats: true) { [weak self] _ in self?.tick() }
        RunLoop.main.add(t, forMode: .common)
        timer = t
    }

    func stop() {
        timer?.invalidate(); timer = nil
        card?.orderOut(nil); ring?.orderOut(nil)
        card = nil; ring = nil
    }

    private func tick() {
        if PastePermission.any { stop(); onDone?(); return }
        if Date().timeIntervalSince(started) > 600 { stop(); return }
        guard Guide.settingsInFront, let f = Guide.settingsFrame() else {
            card?.orderOut(nil); ring?.orderOut(nil)
            missing += 1
            if missing > 240 { stop() }  // a minute without System Settings: they moved on
            return
        }
        missing = 0
        // The page is everything right of the sidebar, below the title bar.
        let side: CGFloat = min(232, f.width * 0.35)
        let page = NSRect(x: f.minX + side + 8, y: f.minY + 8, width: f.width - side - 16, height: f.height - 62)
        place(&ring, page.insetBy(dx: -3, dy: -3)) { NSHostingView(rootView: RingView()) }
        ring?.ignoresMouseEvents = true
        let size = GuideCard.size
        let vis = (NSScreen.screens.first { $0.frame.intersects(f) } ?? NSScreen.main)?.visibleFrame ?? f
        // Beside the window where there's room; otherwise over its sidebar, which isn't needed here.
        var x = f.minX - size.width - 12
        if x < vis.minX { x = f.maxX + 12 }
        if x + size.width > vis.maxX { x = max(vis.minX, f.minX + side - size.width + 8) }
        let y = min(max(f.midY - size.height / 2, vis.minY), vis.maxY - size.height)
        place(&card, NSRect(origin: NSPoint(x: x, y: y), size: size)) {
            NSHostingView(rootView: GuideCard(close: { [weak self] in self?.stop() }))
        }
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

    /// The System Settings window, in AppKit's coordinates. Bounds are readable without Screen Recording.
    static func settingsFrame() -> NSRect? {
        guard let app = NSRunningApplication.runningApplications(withBundleIdentifier: "com.apple.systempreferences").first,
              !app.isHidden,
              let list = CGWindowListCopyWindowInfo([.optionOnScreenOnly, .excludeDesktopElements], kCGNullWindowID) as? [[String: Any]]
        else { return nil }
        let frames = list.compactMap { w -> CGRect? in
            guard w[kCGWindowOwnerPID as String] as? pid_t == app.processIdentifier, w[kCGWindowLayer as String] as? Int == 0,
                  let b = w[kCGWindowBounds as String] as? NSDictionary, let r = CGRect(dictionaryRepresentation: b),
                  r.width > 600, r.height > 400 else { return nil }
            return r
        }
        // A file picker on top is wider than tall; the settings window is the tallest.
        guard let r = frames.max(by: { $0.height < $1.height }), let main = NSScreen.screens.first else { return nil }
        return NSRect(x: r.minX, y: main.frame.maxY - r.maxY, width: r.width, height: r.height)
    }
}

struct RingView: View {
    @State private var on = false
    @Environment(\.accessibilityReduceMotion) private var still
    var body: some View {
        RoundedRectangle(cornerRadius: 14).strokeBorder(Color.orange, lineWidth: 3)
            .opacity(on || still ? 1 : 0.35)
            .onAppear { if !still { withAnimation(.easeInOut(duration: 0.8).repeatForever()) { on = true } } }
    }
}

struct GuideCard: View {
    let close: () -> Void
    static let size = NSSize(width: 300, height: 400)
    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 10) {
                Image(nsImage: NSApp.applicationIconImage).resizable().frame(width: 40, height: 40)
                Text("Let NinjaClipy paste").font(.headline)
                Spacer(minLength: 0)
                Button(action: close) { Image(systemName: "xmark.circle.fill").foregroundStyle(.secondary) }
                    .buttonStyle(.plain).help("Close this guide")
            }
            ForEach(Array(Guide.steps.enumerated()), id: \.offset) { i, step in
                HStack(alignment: .top, spacing: 8) {
                    Text("\(i + 1)").font(.caption.bold()).foregroundStyle(.white)
                        .frame(width: 20, height: 20).background(Circle().fill(.orange))
                    Text(step).font(.callout).fixedSize(horizontal: false, vertical: true)
                }
            }
            if Guide.hasPlusList {
                HStack(spacing: 9) {  // what to look for
                    Image(systemName: "plus").padding(5).overlay(Circle().strokeBorder(.orange, lineWidth: 2))
                    Image(systemName: "minus").foregroundStyle(.tertiary)
                    Spacer()
                }
                .font(.caption.bold()).padding(4)
                .background(RoundedRectangle(cornerRadius: 6).fill(.quaternary))
            }
            Divider()
            VStack(alignment: .leading, spacing: 5) {
                Text("About that warning").font(.callout.bold())
                Text("macOS shows it for every app here. It lists what an app could do, not what NinjaClipy does: paste when you press \(Prefs.pasteKey.text), see where you're typing and which screenshots are already there, and open the Screenshots page in System Settings.")
                Text("It doesn't record your screen, your sound or what you type, and never will. Your screenshots stay on this Mac until you paste them somewhere.").fontWeight(.semibold).foregroundStyle(.primary)
                Link("Check the code yourself", destination: URL(string: "https://github.com/cesarnml/ninjaclipy")!)
            }
            .font(.caption).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
        }
        .padding(16)
        .frame(width: 300, height: Self.size.height, alignment: .topLeading)
        .background(RoundedRectangle(cornerRadius: 16).fill(.regularMaterial))
        .overlay(RoundedRectangle(cornerRadius: 16).strokeBorder(.orange.opacity(0.6)))
    }
}

