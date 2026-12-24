import AppKit
import SwiftUI

// MARK: - One shot, as large as it goes

/// Shots seen large, one at a time. The list stays put while shots are left out, so they can be put back.
struct BigView: View {
    let shots: [Shot]
    @ObservedObject var flip: Flipper
    let url: (Shot) -> URL        // untouched
    let small: (Shot) -> URL      // with what's drawn on it
    let picked: (Shot) -> Bool
    let toggle: (Shot) -> Void
    let draw: (Shot, [Stroke]) -> Void
    @Binding var pen: Bool
    let close: () -> Void
    @State private var image: NSImage?

    var body: some View {
        if let s = shots.first(where: { $0.id == flip.at }) {
            VStack(spacing: 0) {
                ZStack {
                    Look.stage
                    if let image {
                        // Small selections grow too, up to twice their size: past that they only get blurry.
                        Image(nsImage: image).resizable().scaledToFit()
                            .overlay { PenLayer(strokes: s.drawing ?? [], on: pen) { draw(s, (s.drawing ?? []) + [$0]) }.id(s.id) }
                            .frame(maxWidth: image.size.width * 2, maxHeight: image.size.height * 2)
                    }
                }
                .contentShape(Rectangle()).onTapGesture { if !pen { close() } }
                .accessibilityAddTraits(.isButton).accessibilityLabel("Close")
                .overlay { if shots.count > 1, !pen { Arrows(flip: flip, size: 40).padding(14) } }
                Divider()
                bar(s)
            }
            .background(Look.card)
            .onAppear { load(s) }
            .onChange(of: flip.at) { id in if let s = shots.first(where: { $0.id == id }) { load(s) } }
        } else {
            Color.clear.onAppear(perform: close)  // it expired or was deleted
        }
    }

    private func load(_ s: Shot) { image = NSImage(contentsOf: url(s)) }  // the untouched one: the lines are drawn over it

    private func bar(_ s: Shot) -> some View {
        let on = picked(s)
        return HStack(spacing: 20) {
            HStack(spacing: 10) {
                Button { toggle(s) } label: {
                    HStack(spacing: 7) {
                        Image(systemName: on ? "checkmark.circle.fill" : "circle").foregroundStyle(on ? Look.coral : .secondary)
                        Text(on ? "Included" : "Not included").foregroundStyle(on ? .primary : .secondary)
                    }
                    .font(.headline).contentShape(Rectangle())
                }
                .buttonStyle(.plain).help(on ? "Click to exclude it from the next paste" : "Click to include it in the next paste")
                // The key that would change something, and what it does.
                Button { toggle(s) } label: { HStack(spacing: 7) { KeyCaps(keys: on ? "X" : "A"); Text(on ? "Exclude" : "Include") }.contentShape(Rectangle()) }
                    .buttonStyle(.plain)
            }
            .frame(width: 300, alignment: .leading)  // the strip doesn't move when the words change
            if shots.count > 1 { Strip(shots: shots, flip: flip, url: small, picked: picked) } else { Spacer() }
            HStack(spacing: 14) {
                // Off the picture, so all of it can be drawn on. Its place is kept while there's nothing to clear.
                Button("Clear drawing") { draw(s, []) }
                    .opacity(s.hasDrawing ? 1 : 0).disabled(!s.hasDrawing).accessibilityHidden(!s.hasDrawing).help("⌘Z takes back one line")
                RoundButton(symbol: "pencil", help: pen ? "Put the pen away (P)" : "Draw on it (P)", size: 34, lit: pen) { pen.toggle() }
                    .accessibilityAddTraits(pen ? .isSelected : [])
                Button(action: close) { HStack(spacing: 7) { Text("Close"); KeyCaps(keys: "Esc") }.contentShape(Rectangle()) }.buttonStyle(.plain)
            }
            .fixedSize().frame(width: 300, alignment: .trailing)
        }
        .padding(.horizontal, 20).frame(height: 68)
    }
}

/// All of them, small: where you are, what's left out, and a click to jump. The one you're on stays in the middle when they don't fit.
private struct Strip: View {
    let shots: [Shot]
    @ObservedObject var flip: Flipper
    let url: (Shot) -> URL
    let picked: (Shot) -> Bool

    var body: some View {
        GeometryReader { geo in
            ScrollViewReader { to in
                ScrollView(.horizontal, showsIndicators: false) {
                    LazyHStack(spacing: 8) {
                        ForEach(shots, id: \.id) { s in
                            StripShot(url: url(s), stamp: s.stamp, here: s.id == flip.at, out: !picked(s)) { flip.at = s.id }.id(s.id)
                        }
                    }
                    .padding(.horizontal, 4).frame(minWidth: geo.size.width, minHeight: geo.size.height)
                }
                .onAppear { if let id = flip.at { to.scrollTo(id, anchor: .center) } }
                .onChange(of: flip.at) { id in if let id { withAnimation(.easeOut(duration: 0.15)) { to.scrollTo(id, anchor: .center) } } }
            }
        }
    }
}

private struct StripShot: View {
    let url: URL
    let stamp: Int
    let here: Bool
    let out: Bool
    let jump: () -> Void
    @State private var image: NSImage?
    var body: some View {
        Button(action: jump) {
            ZStack {
                Look.stage
                if let image { Image(nsImage: image).resizable().scaledToFill().opacity(out ? 0.3 : 1) }
            }
            .frame(width: here ? 72 : 60, height: here ? 48 : 40)
            .clipShape(RoundedRectangle(cornerRadius: 5))
            .overlay(RoundedRectangle(cornerRadius: 5).strokeBorder(here ? Look.coral : Look.edge, lineWidth: here ? 3 : 1))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain).animation(.easeOut(duration: 0.12), value: here)
        .task(id: "\(url.path)\(stamp)") { image = await Thumbs.load(url, stamp: stamp, size: 160) }
        .accessibilityLabel(out ? "Shot, not included" : "Shot").accessibilityAddTraits(here ? .isSelected : [])
    }
}

/// Pure: the id `n` steps along, going round at the ends.
func step(_ ids: [String], from: String?, by n: Int) -> String? {
    guard !ids.isEmpty else { return nil }
    guard let from, let i = ids.firstIndex(of: from) else { return ids[0] }
    return ids[((i + n) % ids.count + ids.count) % ids.count]
}

// MARK: - Large, over whatever you're doing

final class ViewerModel: ObservableObject {
    @Published var tick = 0
    @Published var pen = false
    /// What each shot looked like before each change, so ⌘Z brings back a cleared drawing too.
    var before: [String: [Shelf.Before]] = [:]
}

struct ViewerView: View {
    @ObservedObject var model: ViewerModel
    let flip: Flipper
    let shelf: Shelf
    let toggle: (String) -> Void
    let draw: (String, [Stroke]) -> Void
    let close: () -> Void
    var body: some View {
        let _ = model.tick
        BigView(shots: flip.ids.compactMap { id in shelf.shots.first { $0.id == id } }, flip: flip, url: shelf.originalURL, small: shelf.url,
                picked: { shelf.bundle.contains($0.id) }, toggle: { toggle($0.id) }, draw: { draw($0.id, $1) }, pen: $model.pen, close: close)
            .clipShape(RoundedRectangle(cornerRadius: 14))
            .overlay(RoundedRectangle(cornerRadius: 14).strokeBorder(ninjaRed, lineWidth: 2))
    }
}

/// Takes the keyboard without making NinjaClipy the active app, so closing it leaves you where you were typing.
private final class KeyPanel: NSPanel {
    var onKey: ((NSEvent) -> Bool)?
    override var canBecomeKey: Bool { true }
    override func sendEvent(_ e: NSEvent) { if e.type == .keyDown, onKey?(e) == true { return }; super.sendEvent(e) }
}

/// The one large view, from a popup or from the shelf. Closing it puts you back where you were.
final class Viewer: NSObject, NSWindowDelegate {
    private var panel: KeyPanel?
    private var back: NSWindow?   // the shelf, when it came from there
    private let model = ViewerModel()
    private weak var shelf: Shelf?

    var isOpen: Bool { panel != nil }

    func show(_ ids: [String], at id: String, app: AppDelegate) {
        close()
        let flip = Flipper(ids, at: id)
        let from = NSApp.isActive ? NSApp.keyWindow : nil
        let mouse = NSEvent.mouseLocation
        let v = (from?.screen ?? NSScreen.screens.first { NSMouseInRect(mouse, $0.frame, false) } ?? NSScreen.main)?.visibleFrame ?? NSRect(x: 0, y: 0, width: 1000, height: 700)
        let p = KeyPanel(contentRect: v.insetBy(dx: v.width * 0.06, dy: v.height * 0.05), styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        p.level = .floating
        p.isOpaque = false
        p.backgroundColor = .clear
        p.hasShadow = true
        p.hidesOnDeactivate = false
        p.isReleasedWhenClosed = false
        p.collectionBehavior = [.moveToActiveSpace, .fullScreenAuxiliary]
        let toggle: (String) -> Void = { [weak self, weak app] id in
            app?.shelf.toggle(id); app?.showCount(); self?.model.tick += 1
        }
        model.pen = false
        model.before = [:]
        let draw: (String, [Stroke]) -> Void = { [weak self, weak app] id, strokes in
            guard let self, let app, var was = app.shelf.before(id) else { return }
            app.shelf.draw(strokes, on: id)
            app.shelf.settle(&was)
            self.model.before[id, default: []].append(was)
            app.showCount()
            self.model.tick += 1
        }
        let undo: () -> Void = { [weak self, weak app] in
            guard let self, let app, let id = flip.at, let s = app.shelf.shots.first(where: { $0.id == id }) else { return }
            // Past what was drawn since this opened, it takes back older lines one by one.
            if let was = self.model.before[id]?.popLast() { app.shelf.undo(was) }
            else if let d = s.drawing { app.shelf.draw(Array(d.dropLast()), on: id) } else { return }
            app.showCount()
            self.model.tick += 1
        }
        shelf = app.shelf
        app.shelf.onDrawn = { [weak self, weak app] in self?.model.tick += 1; app?.main.model.refresh() }
        p.contentView = FirstClickHost(rootView: ViewerView(model: model, flip: flip, shelf: app.shelf, toggle: toggle, draw: draw, close: { [weak self] in self?.close() }))
        p.onKey = { [weak self] e in
            guard let self else { return false }
            var letter = e.charactersIgnoringModifiers?.lowercased() ?? ""
            if letter.unicodeScalars.first?.isASCII != true { letter = [0: "a", 6: "z", 7: "x", 35: "p"][e.keyCode] ?? "" }  // Thai and others: by the key's place
            if e.modifierFlags.intersection([.command, .option, .control, .shift]) == .command, letter == "z" { undo(); return true }
            guard e.modifierFlags.isDisjoint(with: [.command, .option, .control]) else { return false }
            if letter == "p" { if !e.isARepeat { self.model.pen.toggle() }; return true }
            if letter == "x" || letter == "a" {  // out, or in: pressing again changes nothing
                if let id = flip.at, self.shelf?.bundle.contains(id) == (letter == "x") { toggle(id) }
                return true
            }
            switch e.keyCode {
            case 53, 49: if !e.isARepeat { self.close() }                                        // Esc, Space
            case 123: flip.go(-1)                                                                // ←
            case 124: flip.go(1)                                                                 // →
            case 36, 76: if !e.isARepeat, let id = flip.at { toggle(id) }                        // Return
            default: break
            }
            return true
        }
        p.delegate = self
        panel = p
        back = from
        p.makeKeyAndOrderFront(nil)
        p.orderFrontRegardless()
    }

    func close() {
        guard let p = panel else { return }
        panel = nil
        shelf?.finishDrawings()  // whatever is dragged or pasted next has them on it
        let b = back
        back = nil
        p.orderOut(nil)
        if NSApp.isActive, let b, b.isVisible { b.makeKeyAndOrderFront(nil) }
    }

    /// You clicked somewhere else.
    func windowDidResignKey(_ n: Notification) { close() }
}
