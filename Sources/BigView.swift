import AppKit
import SwiftUI

// MARK: - One shot, as large as it goes

/// Shots seen large, one at a time. The list stays put while shots are left out, so they can be put back.
struct BigView: View {
    let shots: [Shot]
    @ObservedObject var flip: Flipper
    let url: (Shot) -> URL
    let picked: (Shot) -> Bool
    let toggle: (Shot) -> Void
    let close: () -> Void
    @State private var image: NSImage?

    var body: some View {
        if let s = shots.first(where: { $0.id == flip.at }) {
            VStack(spacing: 0) {
                ZStack {
                    Look.stage
                    if let image {
                        // Small selections grow too, up to twice their size: past that they only get blurry.
                        Image(nsImage: image).resizable().scaledToFit().frame(maxWidth: image.size.width * 2, maxHeight: image.size.height * 2)
                    }
                }
                .contentShape(Rectangle()).onTapGesture(perform: close)
                .accessibilityAddTraits(.isButton).accessibilityLabel("Close")
                .overlay { if shots.count > 1 { Arrows(flip: flip, size: 40).padding(14) } }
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

    private func load(_ s: Shot) { image = NSImage(contentsOf: url(s)) }

    private func bar(_ s: Shot) -> some View {
        let on = picked(s)
        return HStack(spacing: 20) {
            HStack(spacing: 10) {
                Button { toggle(s) } label: {
                    HStack(spacing: 7) {
                        Image(systemName: on ? "checkmark.circle.fill" : "circle").foregroundStyle(on ? Look.coral : .secondary)
                        Text(on ? "In the next paste" : "Left out").foregroundStyle(on ? .primary : .secondary)
                    }
                    .font(.headline).contentShape(Rectangle())
                }
                .buttonStyle(.plain).help(on ? "Click to leave it out" : "Click to put it in")
                KeyCaps(keys: "↩")
            }
            .frame(width: 210, alignment: .leading)  // the strip doesn't move when the words change
            if shots.count > 1 { Strip(shots: shots, flip: flip, url: url, picked: picked) } else { Spacer() }
            Button(action: close) { HStack(spacing: 7) { Text("Close"); KeyCaps(keys: "Esc") }.contentShape(Rectangle()) }.buttonStyle(.plain)
                .frame(width: shots.count > 1 ? 210 : nil, alignment: .trailing)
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
                            StripShot(url: url(s), here: s.id == flip.at, out: !picked(s)) { flip.at = s.id }.id(s.id)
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
        .task(id: url) { image = await Thumbs.load(url, size: 160) }
        .accessibilityLabel(out ? "Shot, left out" : "Shot").accessibilityAddTraits(here ? .isSelected : [])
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
}

struct ViewerView: View {
    @ObservedObject var model: ViewerModel
    let flip: Flipper
    let shelf: Shelf
    let toggle: (String) -> Void
    let close: () -> Void
    var body: some View {
        let _ = model.tick
        BigView(shots: flip.ids.compactMap { id in shelf.shots.first { $0.id == id } }, flip: flip, url: shelf.url,
                picked: { shelf.bundle.contains($0.id) }, toggle: { toggle($0.id) }, close: close)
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
        p.contentView = FirstClickHost(rootView: ViewerView(model: model, flip: flip, shelf: app.shelf, toggle: toggle, close: { [weak self] in self?.close() }))
        p.onKey = { [weak self] e in
            guard let self else { return false }
            guard e.modifierFlags.isDisjoint(with: [.command, .option, .control]) else { return false }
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
        let b = back
        back = nil
        p.orderOut(nil)
        if NSApp.isActive, let b, b.isVisible { b.makeKeyAndOrderFront(nil) }
    }

    /// You clicked somewhere else.
    func windowDidResignKey(_ n: Notification) { close() }
}
