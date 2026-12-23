import AppKit
import SwiftUI

// MARK: - Where a popup goes

/// What the popup is about, so it can show up where you're already looking.
enum Spot {
    case pointer                       // a shot was just taken: the pointer is where the selection ended
    case typing(NSRunningApplication)  // about a paste: by the text box, where the app says where that is
}

/// Pure: a frame for a popup of `size`, kept on screen. `box` is the text box, `point` the pointer;
/// with neither it goes in the bottom-right corner.
func popupFrame(size: NSSize, box: NSRect? = nil, point: NSPoint? = nil, visible v: NSRect) -> NSRect {
    var o = NSPoint(x: v.maxX - size.width - 16, y: v.minY + 16)
    if let box {
        o = NSPoint(x: box.midX - size.width / 2, y: box.maxY + 24)
        if o.y + size.height > v.maxY { o.y = box.minY - size.height - 24 }
    } else if let p = point {
        o = NSPoint(x: p.x + 20, y: p.y - size.height - 20)
        if o.x + size.width > v.maxX { o.x = p.x - size.width - 20 }
        if o.y < v.minY { o.y = p.y + 20 }
    }
    o.x = max(v.minX + 8, min(o.x, v.maxX - size.width - 8))
    o.y = max(v.minY + 8, min(o.y, v.maxY - size.height - 8))
    return NSRect(origin: o, size: size)
}

// MARK: - Popup

struct PopupContent {
    var shots: [URL] = []       // drawn in a row, or one large
    var title: String
    var detail: String?
    var keys: String?           // drawn as keycaps, with `after` beside them
    var after: String?
    var action: String?         // a button
    var bundle: [URL] = []      // what dragging the pictures takes along
}

/// A small panel by whatever you're doing. It never takes focus from the app you're typing in,
/// and stays out of your screenshots.
final class Popup {
    private var panel: NSPanel?
    private var hideWork: DispatchWorkItem?
    private var generation = 0  // a fade-out from an older popup must not hide a newer one
    private var dragging = false

    func show(_ c: PopupContent, at spot: Spot, seconds: Double, action: (() -> Void)? = nil,
              onOpen: ((URL) -> Void)? = nil, onDragged: (() -> Void)? = nil) {
        hideWork?.cancel()
        let view = PopupView(c: c, close: { [weak self] in self?.hideNow() },
                             act: { [weak self] in self?.hideNow(); action?() },
                             open: { [weak self] u in self?.hideNow(); onOpen?(u) },
                             drag: { [weak self] on, taken in
                                 self?.dragging = on
                                 if taken { self?.hideNow(); onDragged?() }
                             })
        let host = FirstClickHost(rootView: view)
        let size = host.fittingSize
        let p = panel ?? makePanel()
        panel = p
        generation += 1
        dragging = false
        place(host, size, at: frame(size, spot), in: p)
        scheduleHide(after: seconds)
    }

    /// One popup moving, not two flickering: it glides over from where the last one was while the contents cross over.
    /// Quick enough never to wait for.
    private func place(_ host: NSView, _ size: NSSize, at to: NSRect, in p: NSPanel) {
        let calm = NSWorkspace.shared.accessibilityDisplayShouldReduceMotion
        let glide = p.isVisible && !calm && NSScreen.screens.contains { $0.frame.intersects(p.frame) && $0.frame.intersects(to) }
        let box = p.contentView ?? NSView()
        let old = box.subviews
        if !glide {
            old.forEach { $0.removeFromSuperview() }
            p.alphaValue = calm ? 1 : 0
            p.setFrame(to, display: false)
        }
        // Held to the top-left corner, so the ninja leads and nothing stretches on the way.
        host.frame = NSRect(x: 0, y: box.bounds.height - size.height, width: size.width, height: size.height)
        host.autoresizingMask = [.maxXMargin, .minYMargin]
        host.alphaValue = glide ? 0 : 1
        box.addSubview(host)
        p.orderFrontRegardless()
        let gen = generation
        NSAnimationContext.runAnimationGroup({ ctx in
            ctx.duration = glide ? 0.15 : calm ? 0 : 0.08
            ctx.timingFunction = CAMediaTimingFunction(name: .easeOut)
            p.animator().alphaValue = 1
            guard glide else { return }
            p.animator().setFrame(to, display: true)
            host.animator().alphaValue = 1
            old.forEach { $0.animator().alphaValue = 0 }
        }, completionHandler: {
            old.forEach { $0.removeFromSuperview() }
            if self.generation == gen { p.invalidateShadow() }  // it follows the ninja's outline
        })
    }

    private func frame(_ size: NSSize, _ spot: Spot) -> NSRect {
        let mouse = NSEvent.mouseLocation
        func screen(_ p: NSPoint) -> NSRect {
            (NSScreen.screens.first { NSMouseInRect(p, $0.frame, false) } ?? NSScreen.main)?.visibleFrame
                ?? NSRect(x: 0, y: 0, width: 800, height: 600)
        }
        if Prefs.popupsInCorner { return popupFrame(size: size, visible: screen(mouse)) }
        guard case .typing(let app) = spot else { return popupFrame(size: size, point: mouse, visible: screen(mouse)) }
        if let box = TypingSpot.box(in: app) {
            return popupFrame(size: size, box: box, visible: screen(NSPoint(x: box.midX, y: box.midY)))
        }
        // The app doesn't say. The pointer is a fair guess while it's in that window; if not, the window's middle.
        guard let w = TypingSpot.window(of: app), !w.contains(mouse) else {
            return popupFrame(size: size, point: mouse, visible: screen(mouse))
        }
        let mid = NSPoint(x: w.midX, y: w.midY)
        return popupFrame(size: size, box: NSRect(origin: mid, size: .zero), visible: screen(mid))
    }

    private func makePanel() -> NSPanel {
        let p = NSPanel(contentRect: .zero, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: true)
        p.isFloatingPanel = true
        p.level = .statusBar
        p.hasShadow = true
        p.isOpaque = false
        p.backgroundColor = .clear
        p.hidesOnDeactivate = false
        p.becomesKeyOnlyIfNeeded = true
        p.isReleasedWhenClosed = false
        p.sharingType = .none  // the next screenshot shouldn't have this one's popup in it
        p.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary, .ignoresCycle]
        return p
    }

    private func scheduleHide(after seconds: Double) {
        hideWork?.cancel()
        let work = DispatchWorkItem { [weak self] in
            guard let self, let p = self.panel else { return }
            // Stay put while the pointer is on it, or its shots are being dragged.
            if self.dragging || NSMouseInRect(NSEvent.mouseLocation, p.frame, false) { self.scheduleHide(after: 1); return }
            self.fade()
        }
        hideWork = work
        DispatchQueue.main.asyncAfter(deadline: .now() + seconds, execute: work)
    }

    private func fade() {
        guard let p = panel else { return }
        let gen = generation
        NSAnimationContext.runAnimationGroup({ ctx in
            ctx.duration = 0.12
            p.animator().alphaValue = 0
        }, completionHandler: { [weak self] in
            if self?.generation == gen { p.orderOut(nil) }
        })
    }

    func hideNow() {
        hideWork?.cancel()
        generation += 1
        panel?.orderOut(nil)
    }
}

/// Buttons work on the first click, though the panel is never the active window.
final class FirstClickHost<V: View>: NSHostingView<V> {
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
}

/// Green that reads on white as well as on black.
let keyGreen = Color(nsColor: NSColor(name: nil) {
    $0.bestMatch(from: [.aqua, .darkAqua]) == .darkAqua ? .systemGreen : NSColor(srgbRed: 0.05, green: 0.47, blue: 0.18, alpha: 1)
})
let ninjaRed = Color(red: 0.85, green: 0.23, blue: 0.18)

/// A shortcut drawn as keys: ⌥ ⌘ V.
struct KeyCaps: View {
    let keys: String
    var tint: Color?
    /// One cap per modifier, then the key itself, which can be a word ("Space").
    static func caps(_ s: String) -> [String] {
        let mods = s.prefix { "⌃⌥⇧⌘".contains($0) }
        let rest = String(s.dropFirst(mods.count))
        return mods.map(String.init) + (rest.isEmpty ? [] : [rest])
    }
    var body: some View {
        HStack(spacing: 4) {
            ForEach(Array(Self.caps(keys).enumerated()), id: \.offset) { _, k in
                Text(k).font(.system(size: 12, weight: .semibold, design: .rounded))
                    .foregroundStyle(tint ?? .primary)
                    .padding(.horizontal, 5).frame(minWidth: 24, minHeight: 22)
                    .background(RoundedRectangle(cornerRadius: 5).fill((tint ?? .primary).opacity(0.14)))
                    .overlay(RoundedRectangle(cornerRadius: 5).strokeBorder((tint ?? .primary).opacity(0.4)))
            }
        }
        .accessibilityElement(children: .ignore).accessibilityLabel(keys)
    }
}

struct PopupView: View {
    let c: PopupContent
    let close: () -> Void
    let act: () -> Void
    let open: (URL) -> Void
    let drag: (_ on: Bool, _ taken: Bool) -> Void

    private var width: CGFloat { c.shots.count == 1 ? 260 : 340 }

    /// The ninja looks over the top edge, so you know whose popup it is.
    var body: some View {
        VStack(alignment: .leading, spacing: -4) {
            if let ninja = NSImage(named: "NinjaPeek") {
                Image(nsImage: ninja).padding(.leading, 12).accessibilityLabel("NinjaClipy")
            }
            card
        }
    }

    private var card: some View {
        VStack(alignment: .leading, spacing: 10) {
            if !c.shots.isEmpty { pictures }
            HStack(alignment: .top, spacing: 10) {
                VStack(alignment: .leading, spacing: 5) {
                    Text(c.title).font(.system(size: 14, weight: .semibold))
                    if let d = c.detail { Text(d).font(.system(size: 12)).foregroundStyle(.secondary) }
                    if let k = c.keys {
                        HStack(spacing: 7) {
                            KeyCaps(keys: k)
                            if let a = c.after { Text(a).font(.system(size: 12)).foregroundStyle(.secondary) }
                        }
                    }
                    if let a = c.action { Button(a, action: act).controlSize(.small) }
                }
                .fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: 0)
                Button(action: close) { Image(systemName: "xmark").font(.system(size: 10, weight: .bold)).foregroundStyle(.secondary).padding(4) }
                    .buttonStyle(.plain).help("Close").accessibilityLabel("Close")
            }
        }
        .padding(12)
        .frame(width: width)
        .background(RoundedRectangle(cornerRadius: 14).fill(Color(nsColor: .windowBackgroundColor)))
        .overlay(RoundedRectangle(cornerRadius: 14).strokeBorder(ninjaRed, lineWidth: 2))
    }

    private var pictures: some View {
        let shown = c.shots.count > 5 ? Array(c.shots.prefix(4)) : c.shots
        return HStack(spacing: 6) {
            ForEach(shown, id: \.self) { u in
                Image(nsImage: NSImage(contentsOf: u) ?? NSImage()).resizable().scaledToFit()
                    .clipShape(RoundedRectangle(cornerRadius: 5))
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .overlay(DragShots(urls: c.bundle, clicked: { open(u) }, changed: drag))
                    .accessibilityAddTraits(.isButton).accessibilityLabel("Open on the shelf").accessibilityAction { open(u) }
            }
            if c.shots.count > shown.count {
                Text("+\(c.shots.count - shown.count)").font(.headline).foregroundStyle(.secondary).frame(maxWidth: .infinity)
            }
        }
        .frame(height: c.shots.count == 1 ? 140 : 64)
        .frame(maxWidth: .infinity)
        .help(c.bundle.count > 1 ? "Click to see it bigger, or drag all \(c.bundle.count) somewhere" : "Click to see it bigger, or drag it somewhere")
    }
}

// MARK: - Dragging shots out

/// Drags image files out like Finder does, several at once.
struct DragShots: NSViewRepresentable {
    let urls: [URL]
    let clicked: () -> Void
    let changed: (_ on: Bool, _ taken: Bool) -> Void
    func makeNSView(context: Context) -> DragShotsView { DragShotsView() }
    func updateNSView(_ v: DragShotsView, context: Context) { v.urls = urls; v.clicked = clicked; v.changed = changed }
}

final class DragShotsView: NSView, NSDraggingSource {
    var urls: [URL] = []
    var clicked: (() -> Void)?
    var changed: ((Bool, Bool) -> Void)?
    private var down: NSPoint?

    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
    override func mouseDown(with event: NSEvent) { down = event.locationInWindow }
    override func mouseUp(with event: NSEvent) {
        if down != nil { clicked?() }  // a drag would have cleared it
        down = nil
    }

    override func mouseDragged(with event: NSEvent) {
        guard let d = down, hypot(event.locationInWindow.x - d.x, event.locationInWindow.y - d.y) > 4 else { return }
        down = nil
        startDrag(urls, event)
    }

    func startDrag(_ urls: [URL], _ event: NSEvent) {
        let at = convert(event.locationInWindow, from: nil)
        let items = urls.enumerated().map { i, u -> NSDraggingItem in
            let item = NSDraggingItem(pasteboardWriter: u as NSURL)
            let image = NSImage(contentsOf: u) ?? NSImage()
            let s = image.size, k = min(1, 120 / max(s.width, s.height, 1)), off = CGFloat(min(i, 4)) * 6
            item.setDraggingFrame(NSRect(x: at.x - s.width * k / 2 + off, y: at.y - s.height * k / 2 - off,
                                         width: s.width * k, height: s.height * k), contents: image)
            return item
        }
        guard !items.isEmpty else { return }
        changed?(true, false)
        beginDraggingSession(with: items, event: event, source: self)
    }

    // Copy only: the shelf keeps its files.
    func draggingSession(_ s: NSDraggingSession, sourceOperationMaskFor c: NSDraggingContext) -> NSDragOperation { .copy }
    func draggingSession(_ s: NSDraggingSession, endedAt p: NSPoint, operation: NSDragOperation) {
        changed?(false, !operation.isEmpty)
    }
}
