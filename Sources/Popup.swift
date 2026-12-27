import AppKit
import SwiftUI

// MARK: - Where a popup goes

/// What the popup is about, so it can show up where you're already looking.
enum Spot {
    case pointer                       // a shot was just taken: the pointer is where the selection ended
    case typing(NSRunningApplication)  // about a paste: by the text box, where the app says where that is
}

/// Pure: a frame for a popup of `size`, kept on screen. `box` is the text box, `point` the pointer;
/// with neither it goes in the bottom-right corner, or the bottom center. `v` leaves out the Dock.
func popupFrame(size: NSSize, box: NSRect? = nil, point: NSPoint? = nil, center: Bool = false, visible v: NSRect) -> NSRect {
    var o = NSPoint(x: center ? v.midX - size.width / 2 : v.maxX - size.width - 16, y: v.minY + (center ? 28 : 16))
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
    var shots: [URL] = []       // shown one at a time, with nothing under them; dragging takes them all
    var start = 0               // the one to show first
    var prunable = false        // shots can be left out of the paste
    var title = ""              // only without shots, like `detail`, `after` and `action`
    var detail: String?
    var note: String?           // one line under the shots
    var keys: String?           // drawn as keycaps
    var after: String?
    var action: String?         // a button
    var shake = false           // no, and why

    /// The shortcut was pressed with nothing new since the last paste.
    static func again(_ n: Int, keys: String) -> PopupContent {
        PopupContent(title: alreadyPasted(n),
                     keys: keys, after: "once more to paste \(n == 1 ? "it" : "them") again", shake: true)
    }
    static func alreadyPasted(_ n: Int) -> String { n == 1 ? "You already pasted this shot" : "You already pasted these \(n) shots" }
    static func dragHint(_ n: Int) -> String { n == 1 ? "Drag this shot into your chat" : "Drag these \(n) shots into your chat" }
}

/// A small panel by whatever you're doing. It never takes focus from the app you're typing in,
/// and stays out of your screenshots.
final class Popup {
    private var panel: NSPanel?
    private var hideWork: DispatchWorkItem?
    private var generation = 0  // a fade-out from an older popup must not hide a newer one
    private var dragging = false
    private var shots: [URL] = []
    /// Up until it's dragged from or closed.
    private(set) var staying = false
    /// The keys that show the bundle are still down.
    var held = false
    /// Esc and the arrows belong to the popup while your pointer is on it, and to the app you're in the rest of the time.
    var wantsKeys: ((_ esc: Bool, _ arrows: Bool) -> Void)?
    private var flip: Flipper?

    /// `seconds`: nil to stay until it's dragged from or closed.
    func show(_ c: PopupContent, at spot: Spot, seconds: Double?, action: (() -> Void)? = nil,
              onOpen: ((URL) -> Void)? = nil, onToggle: ((URL) -> Void)? = nil, onDragged: (() -> Void)? = nil) {
        hideWork?.cancel()
        wantsKeys?(false, false)
        let flip = Flipper(c.shots.map(\.path), at: c.shots.isEmpty ? nil : c.shots[max(0, min(c.start, c.shots.count - 1))].path)
        self.flip = flip
        let mine = generation + 1
        // The throw takes a moment, and another popup may be up by then.
        let view = PopupView(c: c, flip: flip, close: { [weak self] in if self?.generation == mine { self?.hideNow() } },
                             act: { [weak self] in self?.hideNow(); action?() },
                             open: { [weak self] u in self?.hideNow(); onOpen?(u) },
                             toggle: { onToggle?($0) },
                             drag: { [weak self] on, taken in
                                 self?.dragging = on
                                 if taken { self?.hideNow(); onDragged?() }
                             })
        let host = FirstClickHost(rootView: view)
        host.pointer = { [weak self, weak host] on in
            guard let self, let host, host.superview != nil, host === self.panel?.contentView?.subviews.last else { return }
            let up = on && self.panel?.isVisible == true
            self.wantsKeys?(up, up && c.shots.count > 1)
        }
        let size = host.fittingSize
        let p = panel ?? makePanel()
        panel = p
        generation += 1
        dragging = false
        staying = seconds == nil
        shots = c.shots
        p.ignoresMouseEvents = false
        place(host, size, at: frame(size, spot), in: p)
        if let seconds { scheduleHide(after: seconds) }
    }

    func shows(gone: (URL) -> Bool) -> Bool { shots.contains(where: gone) }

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
        if Prefs.popupPlace != .near { return popupFrame(size: size, center: Prefs.popupPlace == .center, visible: screen(mouse)) }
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
        // The next screenshot shouldn't have this one's popup in it. With a test shelf it may: that's how it gets checked.
        if ProcessInfo.processInfo.environment["NINJACLIPY_SHELF"] == nil { p.sharingType = .none }
        p.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary, .ignoresCycle]
        return p
    }

    private func scheduleHide(after seconds: Double) {
        hideWork?.cancel()
        let work = DispatchWorkItem { [weak self] in
            guard let self, let p = self.panel else { return }
            // Stay put while the pointer is on it, its keys are held, or its shots are being dragged.
            if self.dragging || self.held || NSMouseInRect(NSEvent.mouseLocation, p.frame, false) { self.scheduleHide(after: 0.8); return }
            self.fade()
        }
        hideWork = work
        DispatchQueue.main.asyncAfter(deadline: .now() + seconds, execute: work)
    }

    /// An arrow key.
    func go(_ n: Int) { if panel?.isVisible == true { flip?.go(n) } }

    private func fade() {
        guard let p = panel else { return }
        wantsKeys?(false, false)
        p.ignoresMouseEvents = true  // or a pointer arriving now would take Esc for a popup that's gone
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
        wantsKeys?(false, false)
        staying = false
        generation += 1
        panel?.orderOut(nil)
    }
}

/// Buttons work on the first click, though the panel is never the active window.
final class FirstClickHost<V: View>: NSHostingView<V> {
    /// The pointer moved on it, or left. A popup that appears under a resting pointer hears nothing until it moves.
    var pointer: ((Bool) -> Void)?
    private var area: NSTrackingArea?
    private var on = false

    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        area.map(removeTrackingArea)
        let a = NSTrackingArea(rect: .zero, options: [.mouseEnteredAndExited, .mouseMoved, .activeAlways, .inVisibleRect], owner: self)
        addTrackingArea(a)
        area = a
    }
    override func mouseMoved(with e: NSEvent) { super.mouseMoved(with: e); if !on { on = true; pointer?(true) } }
    override func mouseExited(with e: NSEvent) {
        super.mouseExited(with: e)
        if e.trackingArea === area { on = false; pointer?(false) }
    }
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
    var solid = false   // smaller, and drawn as real keys: they sit on an edge, over whatever is behind
    /// One cap per modifier, then the key itself, which can be a word ("Space").
    static func caps(_ s: String) -> [String] {
        let mods = s.prefix { "⌃⌥⇧⌘".contains($0) }
        let rest = String(s.dropFirst(mods.count))
        return mods.map(String.init) + (rest.isEmpty ? [] : [rest])
    }
    var body: some View {
        HStack(spacing: 4) {
            ForEach(Array(Self.caps(keys).enumerated()), id: \.offset) { _, k in
                Text(k).font(.system(size: solid ? 11 : 12, weight: .semibold, design: .rounded))
                    .foregroundStyle(tint ?? .primary)
                    .padding(.horizontal, 5).frame(minWidth: solid ? 21 : 24, minHeight: solid ? 20 : 22)
                    .background {
                        if solid {
                            RoundedRectangle(cornerRadius: 5).fill(Look.keySide).offset(y: 2)
                            RoundedRectangle(cornerRadius: 5).fill(Look.key).overlay(RoundedRectangle(cornerRadius: 5).strokeBorder(Look.keySide))
                        } else {
                            RoundedRectangle(cornerRadius: 5).fill((tint ?? .primary).opacity(0.14))
                                .overlay(RoundedRectangle(cornerRadius: 5).strokeBorder((tint ?? .primary).opacity(0.4)))
                        }
                    }
            }
        }
        .accessibilityElement(children: .ignore).accessibilityLabel(keys)
    }
}

/// A round button over a picture.
struct RoundButton: View {
    let symbol: String
    let help: String
    var size: CGFloat = 28
    var lit = false
    let act: () -> Void
    @State private var over = false
    var body: some View {
        Button(action: act) {
            Image(systemName: symbol).font(.system(size: size * 0.44, weight: .bold)).foregroundStyle(.white)
                .frame(width: size, height: size).background(Circle().fill(over || lit ? Look.coral : .black.opacity(0.7)))
                .overlay(Circle().strokeBorder(.white.opacity(0.25)))
                .contentShape(Circle())
        }
        .buttonStyle(.plain).onHover { over = $0 }.help(help).accessibilityLabel(help)
    }
}

struct PopupView: View {
    let c: PopupContent
    @ObservedObject var flip: Flipper
    let close: () -> Void
    let act: () -> Void
    let open: (URL) -> Void
    let toggle: (URL) -> Void
    let drag: (_ on: Bool, _ taken: Bool) -> Void
    private let room = Prefs.popupSize.picture
    @State private var image: NSImage?
    @State private var out: Set<URL> = []
    @State private var overClose = false
    @State private var thrown = false
    @State private var shakes = 0

    init(c: PopupContent, flip: Flipper, close: @escaping () -> Void, act: @escaping () -> Void, open: @escaping (URL) -> Void,
         toggle: @escaping (URL) -> Void, drag: @escaping (_ on: Bool, _ taken: Bool) -> Void) {
        self.c = c; self.flip = flip; self.close = close; self.act = act; self.open = open; self.toggle = toggle; self.drag = drag
        _image = State(initialValue: flip.at.flatMap(NSImage.init(contentsOfFile:)))
    }

    private var index: Int { c.shots.firstIndex { $0.path == flip.at } ?? 0 }
    private var width: CGFloat { c.shots.isEmpty ? 340 : room.width + 16 }
    /// Where the card starts: the ninja is above it.
    private let top: CGFloat = 44

    /// The ninja looks over the top edge, so you know whose popup it is. What he holds out and the ✕ straddle that edge.
    var body: some View {
        card.padding(.top, top).padding(.trailing, 9)
            .overlay(alignment: .topLeading) {
                if let ninja = NSImage(named: "NinjaPeek") {
                    Image(nsImage: ninja).padding(.leading, 12).accessibilityLabel("NinjaClipy").allowsHitTesting(false)
                }
            }
            .overlay(alignment: .topLeading) {
                if !c.shots.isEmpty, let k = c.keys {
                    KeyCaps(keys: k, solid: true).fixedSize().offset(x: 98, y: top - 10).allowsHitTesting(false)
                }
            }
            .overlay(alignment: .topTrailing) { closeButton.offset(y: top - 9) }
            .overlay(alignment: .topLeading) { missile }
            .shake(shakes)
            .onChange(of: flip.at) { p in image = p.flatMap(NSImage.init(contentsOfFile:)) }
            .onAppear { if c.shake { DispatchQueue.main.asyncAfter(deadline: .now() + 0.12) { shakes += 1 } } }
    }

    private var closeButton: some View {
        Button(action: throwAndClose) {
            Image(systemName: "xmark").font(.system(size: 10, weight: .heavy)).foregroundStyle(overClose || thrown ? .white : .primary)
                .frame(width: 24, height: 24)
                .background(Circle().fill(overClose || thrown ? Look.coral : Look.key)).overlay(Circle().strokeBorder(Look.keySide))
                .contentShape(Circle())
        }
        .buttonStyle(.plain).onHover { overClose = $0 }.help("Close (Esc)").accessibilityLabel("Close")
    }

    /// A little screenshot, from the ninja's hand to the ✕.
    @ViewBuilder private var missile: some View {
        if thrown {
            Flying(to: CGSize(width: width - 3 - 88, height: top + 3 - 22)) {
                RoundedRectangle(cornerRadius: 3).fill(.white)
                    .overlay {
                        if let image { Image(nsImage: image).resizable().scaledToFill().frame(width: 27, height: 18).clipped() }
                        else { Image(systemName: "photo.fill").font(.system(size: 11)).foregroundStyle(Look.coral) }
                    }
                    .frame(width: 31, height: 22).clipShape(RoundedRectangle(cornerRadius: 3)).shadow(radius: 2)
            }
            .position(x: 88, y: 22).allowsHitTesting(false).accessibilityHidden(true)
        }
    }

    private func throwAndClose() {
        guard !thrown else { return }
        guard !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion else { close(); return }
        thrown = true
        DispatchQueue.main.asyncAfter(deadline: .now() + Flying<EmptyView>.seconds, execute: close)
    }

    private var card: some View {
        Group { if c.shots.isEmpty { words.padding(12).padding(.top, 2) } else { VStack(spacing: 6) {
                picture
                if let n = c.note { Text(n).font(.system(size: 12, weight: .semibold)).lineLimit(1).minimumScaleFactor(0.8) }
            }.padding([.horizontal, .bottom], 8).padding(.top, 14) } }
            .frame(width: width)
            .background(RoundedRectangle(cornerRadius: 14).fill(Look.card))
            .overlay(RoundedRectangle(cornerRadius: 14).strokeBorder(ninjaRed, lineWidth: 2))
    }

    private var words: some View {
        VStack(alignment: .leading, spacing: 5) {
            Text(c.title).font(.system(size: 14, weight: .semibold))
            if let d = c.detail { Text(d).font(.system(size: 12)).foregroundStyle(.secondary) }
            if let k = c.keys {
                HStack(spacing: 7) {
                    KeyCaps(keys: k)
                    if let after = c.after { Text(after).font(.system(size: 12)).foregroundStyle(.secondary).lineLimit(1) }
                }
            }
            if let a = c.action { Button(a, action: act).controlSize(.small) }
        }
        .fixedSize(horizontal: false, vertical: true)
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var picture: some View {
        let u = c.shots[index], isOut = out.contains(u), n = c.shots.count
        let taking = c.shots.filter { !out.contains($0) }
        return ZStack {
            RoundedRectangle(cornerRadius: 8).fill(Color.primary.opacity(0.06))
            Image(nsImage: image ?? NSImage()).resizable().scaledToFit().clipShape(RoundedRectangle(cornerRadius: 5)).opacity(isOut ? 0.3 : 1)
            DragShots(urls: taking.isEmpty ? [u] : taking, clicked: { open(u) }, changed: drag)
                .accessibilityAddTraits(.isButton).accessibilityLabel("Make it bigger").accessibilityAction { open(u) }
                .help(taking.count > 1 ? "Click to see it bigger, or drag all \(taking.count) somewhere" : "Click to see it bigger, or drag it somewhere")
            if n > 1 { Arrows(flip: flip).padding(6) }
        }
        .frame(width: room.width, height: room.height)
        .overlay(alignment: .bottom) {
            if n > 1 {
                Text("\(index + 1) of \(n)").font(.system(size: 13, weight: .semibold)).monospacedDigit().foregroundStyle(.white)
                    .padding(.horizontal, 10).padding(.vertical, 4).background(Capsule().fill(.black.opacity(0.7)))
                    .padding(7).allowsHitTesting(false)
            }
        }
        .overlay(alignment: .topLeading) {
            if c.prunable {
                Button { flick(u) } label: { Check(on: !isOut).padding(7).contentShape(Rectangle()) }
                    .buttonStyle(.plain).help(isOut ? "Left out. Click to put it back in" : "In the next paste. Click to leave it out")
                    .accessibilityLabel("In the next paste").accessibilityAddTraits(isOut ? [] : .isSelected)
            }
        }
    }

    private func flick(_ u: URL) {
        if out.remove(u) == nil { out.insert(u) }
        toggle(u)
    }
}

/// Spins across, shrinking a little, and is gone on arrival.
private struct Flying<C: View>: View {
    static var seconds: Double { 0.2 }
    let to: CGSize
    @ViewBuilder let content: C
    @State private var there = false
    var body: some View {
        content.rotationEffect(.degrees(there ? 400 : -20)).scaleEffect(there ? 0.6 : 1).offset(there ? to : .zero)
            .onAppear { withAnimation(.easeIn(duration: Self.seconds)) { there = true } }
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
    private var taking: (() -> [URL])?

    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
    override func mouseDown(with event: NSEvent) {
        down = event.locationInWindow
        taking = Lean.start(urls)
    }
    override func mouseUp(with event: NSEvent) {
        if down != nil { clicked?() }  // a drag would have cleared it
        down = nil
        taking = nil
    }

    override func mouseDragged(with event: NSEvent) {
        guard let d = down, hypot(event.locationInWindow.x - d.x, event.locationInWindow.y - d.y) > 4 else { return }
        down = nil
        startDrag(taking?() ?? urls, event)
        taking = nil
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
