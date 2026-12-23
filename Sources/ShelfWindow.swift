import AppKit
import SwiftUI

// MARK: - Shelf window

/// Small versions of the shots, made once: a full-screen shot is far bigger than its spot in the grid.
enum Thumbs {
    private static let cache = NSCache<NSString, NSImage>()
    static func load(_ url: URL, size: CGFloat = 640) async -> NSImage? {
        let key = "\(url.path)#\(Int(size))" as NSString
        if let hit = cache.object(forKey: key) { return hit }
        let cg = await Task.detached(priority: .userInitiated) { () -> CGImage? in
            guard let src = CGImageSourceCreateWithURL(url as CFURL, nil),
                  let small = CGImageSourceCreateThumbnailAtIndex(src, 0, [
                      kCGImageSourceCreateThumbnailFromImageAlways: true, kCGImageSourceThumbnailMaxPixelSize: size,
                  ] as CFDictionary) else { return nil }
            return small
        }.value
        guard let cg else { return nil }
        let image = NSImage(cgImage: cg, size: .zero)
        cache.setObject(image, forKey: key)
        return image
    }
}

/// Which shots the shelf shows.
enum ShelfFilter: Equatable {
    case all, unused, takenIn(String), pastedInto(String)
    func keeps(_ s: Shot) -> Bool {
        switch self {
        case .all: return true
        case .unused: return s.pastedAt == nil
        case .takenIn(let a): return s.app == a
        case .pastedInto(let a): return s.usedIn?.contains(a) == true
        }
    }
}

final class ShelfModel: ObservableObject {
    @Published var tick = 0
    @Published var filter = ShelfFilter.all
    @Published var zoomed: String?
    var hovered: String?
    func refresh() { tick += 1 }
}

func appName(_ bid: String) -> String {
    guard let u = NSWorkspace.shared.urlForApplication(withBundleIdentifier: bid) else { return bid.components(separatedBy: ".").last ?? bid }
    return FileManager.default.displayName(atPath: u.path).replacingOccurrences(of: ".app", with: "")
}

func appIcon(_ bid: String) -> NSImage {
    NSWorkspace.shared.urlForApplication(withBundleIdentifier: bid).map { NSWorkspace.shared.icon(forFile: $0.path) }
        ?? NSImage(systemSymbolName: "app.dashed", accessibilityDescription: nil) ?? NSImage()
}

/// Every shot of the last 24 hours, newest first. Clicking picks what the paste shortcut pastes next.
struct ShelfView: View {
    @ObservedObject var model: ShelfModel
    let shelf: Shelf
    /// Something was picked or removed.
    let changed: () -> Void
    /// The picked shots were dropped somewhere.
    let dragged: () -> Void
    @State private var confirming = false

    private var shots: [Shot] { shelf.shots.reversed().filter(model.filter.keeps) }
    private var picked: Set<String> { Set(shelf.bundle) }

    var body: some View {
        let _ = model.tick
        VStack(spacing: 0) {
            if !shelf.shots.isEmpty { filters; Divider() }
            if shots.isEmpty { empty } else { grid }
            Divider()
            footer
        }
        .overlay { if let id = model.zoomed, let s = shelf.shots.first(where: { $0.id == id }) { zoom(s) } }
        .frame(minWidth: 560, minHeight: 420)
        .confirmationDialog("Delete all \(shelf.shots.count) shots?", isPresented: $confirming) {
            Button("Delete All", role: .destructive) { shelf.clear(); model.filter = .all; changed() }
        } message: { Text("You can't get them back.") }
    }

    private var filters: some View {
        let taken = apps(shelf.shots.compactMap(\.app)), used = apps(shelf.shots.flatMap { $0.usedIn ?? [] })
        return ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                chip("All", .all)
                chip("Not used yet", .unused)
                if !taken.isEmpty {
                    Text("Taken in").foregroundStyle(.secondary).padding(.leading, 12)
                    ForEach(taken, id: \.self) { chip(appName($0), .takenIn($0), icon: appIcon($0)) }
                }
                if !used.isEmpty {
                    Text("Pasted into").foregroundStyle(.secondary).padding(.leading, 12)
                    ForEach(used, id: \.self) { chip(appName($0), .pastedInto($0), icon: appIcon($0)) }
                }
            }
            .padding(.horizontal, 20).padding(.vertical, 12)
        }
    }

    private func apps(_ all: [String]) -> [String] { Set(all).sorted { appName($0).localizedCompare(appName($1)) == .orderedAscending } }

    private func chip(_ title: String, _ f: ShelfFilter, icon: NSImage? = nil) -> some View {
        let on = model.filter == f
        return Button { model.filter = f } label: {
            HStack(spacing: 5) {
                if let icon { Image(nsImage: icon).resizable().frame(width: 16, height: 16) }
                Text(title)
            }
            .padding(.horizontal, 10).frame(height: 26)
            .foregroundStyle(on ? .white : .primary)
            .background(Capsule().fill(on ? ninjaRed : Color.primary.opacity(0.08)))
            .contentShape(Capsule())
        }
        .buttonStyle(.plain).accessibilityAddTraits(on ? .isSelected : [])
    }

    private var grid: some View {
        ScrollView {
            LazyVGrid(columns: [GridItem(.adaptive(minimum: 230, maximum: 380), spacing: 18)], spacing: 18) {
                ForEach(shots, id: \.id) { s in
                    ShotCell(shot: s, url: shelf.url(s), on: picked.contains(s.id),
                             dragging: picked.contains(s.id) ? shelf.next.shots.map(shelf.url) : [shelf.url(s)],
                             click: { shelf.toggle(s.id); changed() },
                             zoom: { model.zoomed = s.id },
                             dropped: { if picked.contains(s.id) { dragged() } },
                             remove: { model.hovered = nil; shelf.drop([s.id]); changed() },
                             hover: { model.hovered = $0 ? s.id : model.hovered == s.id ? nil : model.hovered })
                }
            }
            .padding(20)
        }
    }

    private var empty: some View {
        VStack(spacing: 10) {
            Text(shelf.shots.isEmpty ? "No shots yet" : "None here").font(.title3.bold())
            if shelf.shots.isEmpty {
                if let k = MacKeys.current().selection { HStack { KeyCaps(keys: k, tint: keyGreen); Text("copies a selection").foregroundStyle(.secondary) } }
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private var footer: some View {
        let n = shelf.bundle.count
        return HStack(spacing: 10) {
            if n == 0 { Text("Click the shots you want to paste").foregroundStyle(.secondary) } else {
                Text("\(n) picked").font(.headline).foregroundStyle(ninjaRed)
                KeyCaps(keys: Prefs.pasteKey.text)
                Text("pastes \(n == 1 ? "it" : "them") wherever you're typing").foregroundStyle(.secondary).lineLimit(1)
            }
            Spacer()
            if n > 0 { Button("Pick None") { shelf.pick([]); changed() } }
            Menu("Delete") {
                if n > 0 { Button("Delete \(n) Picked") { shelf.drop(shelf.bundle); changed() } }
                Button("Delete All…") { confirming = true }
            }
            .fixedSize().disabled(shelf.shots.isEmpty)
        }
        .padding(.horizontal, 20).padding(.vertical, 12)
    }

    private func zoom(_ s: Shot) -> some View {
        ZStack {
            Color.black.opacity(0.82)
            if let i = NSImage(contentsOf: shelf.url(s)) {
                Image(nsImage: i).resizable().scaledToFit().frame(maxWidth: i.size.width, maxHeight: i.size.height).padding(24)
            }
        }
        .contentShape(Rectangle())
        .onTapGesture { model.zoomed = nil }
        .accessibilityAddTraits(.isButton).accessibilityLabel("Close")
    }
}

struct ShotCell: View {
    let shot: Shot
    let url: URL
    let on: Bool
    let dragging: [URL]
    let click: () -> Void
    let zoom: () -> Void
    let dropped: () -> Void
    let remove: () -> Void
    let hover: (Bool) -> Void
    @State private var image: NSImage?
    @State private var over = false

    var body: some View {
        VStack(alignment: .leading, spacing: 7) {
            ZStack {
                RoundedRectangle(cornerRadius: 10).fill(Color.primary.opacity(0.06))
                if let image {
                    Image(nsImage: image).resizable().scaledToFit().clipShape(RoundedRectangle(cornerRadius: 5)).padding(8)
                        .opacity(on || over || shot.pastedAt == nil ? 1 : 0.55)
                }
                DragShots(urls: dragging, clicked: click, changed: { _, taken in if taken { dropped() } })
            }
            .aspectRatio(1.6, contentMode: .fit)
            .overlay(RoundedRectangle(cornerRadius: 10).strokeBorder(on ? ninjaRed : .clear, lineWidth: 3))
            .overlay(alignment: .topLeading) {
                if on { Image(systemName: "checkmark.circle.fill").font(.system(size: 22)).foregroundStyle(.white, ninjaRed).padding(8).allowsHitTesting(false) }
            }
            .overlay(alignment: .topTrailing) {
                if over {
                    HStack(spacing: 6) {
                        tool("arrow.up.left.and.arrow.down.right", "Make it bigger (Space)", zoom)
                        tool("trash", "Delete", remove)
                    }.padding(8)
                }
            }
            HStack(spacing: 5) {
                if let a = shot.app { Image(nsImage: appIcon(a)).resizable().frame(width: 16, height: 16); Text(appName(a)).lineLimit(1) }
                Text(shot.date, style: .time).foregroundStyle(.secondary)
                Spacer(minLength: 0)
                if let used = shot.usedIn, !used.isEmpty {
                    Image(systemName: "arrow.right").font(.caption).foregroundStyle(.secondary)
                    ForEach(used, id: \.self) { Image(nsImage: appIcon($0)).resizable().frame(width: 16, height: 16).help("Pasted into \(appName($0))") }
                }
            }
            .font(.callout)
        }
        .onHover { over = $0; hover($0) }
        .task(id: url) { image = await Thumbs.load(url) }
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(on ? [.isButton, .isSelected] : .isButton)
        .accessibilityAction { click() }
    }

    private func tool(_ symbol: String, _ help: String, _ act: @escaping () -> Void) -> some View {
        Button(action: act) {
            Image(systemName: symbol).font(.system(size: 12, weight: .semibold)).foregroundStyle(.white)
                .frame(width: 26, height: 26).background(Circle().fill(.black.opacity(0.7)))
        }
        .buttonStyle(.plain).help(help).accessibilityLabel(help)
    }
}

final class ShelfWindow: NSObject, NSWindowDelegate {
    private var window: NSWindow?
    private var monitor: Any?
    let model = ShelfModel()

    var isOpen: Bool { window?.isVisible == true }

    /// `zoom`: a shot to show large straight away, for a click on a popup's picture.
    func show(_ app: AppDelegate, zoom: String? = nil) {
        if window == nil {
            let view = ShelfView(model: model, shelf: app.shelf, changed: { [weak app] in app?.showCount() },
                                 dragged: { [weak app] in app?.bundleDragged() })
            let w = NSWindow(contentViewController: NSHostingController(rootView: view))
            w.title = "NinjaClipy Shelf"
            w.styleMask = [.titled, .closable, .resizable]
            w.isReleasedWhenClosed = false
            w.delegate = self
            w.setContentSize(NSSize(width: 1040, height: 700))
            w.center()
            w.setFrameAutosaveName("Shelf")
            window = w
        }
        model.filter = .all
        model.zoomed = zoom
        model.refresh()
        NSApp.activate(ignoringOtherApps: true)
        window?.makeKeyAndOrderFront(nil)
        if monitor == nil {
            monitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak self] e in self?.key(e) == true ? nil : e }
        }
    }

    /// Space enlarges the shot under the pointer, Esc steps back, ⌘W closes (there's no menu bar to do it).
    private func key(_ e: NSEvent) -> Bool {
        guard let w = window, w.isKeyWindow, w.attachedSheet == nil else { return false }
        let flags = e.modifierFlags.intersection([.command, .option, .control, .shift])
        switch (e.keyCode, flags) {
        case (49, []):
            guard model.zoomed != nil || model.hovered != nil else { return false }  // Space also presses buttons
            model.zoomed = model.zoomed == nil ? model.hovered : nil
        case (53, []): if model.zoomed != nil { model.zoomed = nil } else { w.close() }
        case (13, .command): w.close()
        default: return false
        }
        return true
    }

    func close() { window?.close() }

    func windowWillClose(_ n: Notification) {
        monitor.map(NSEvent.removeMonitor)
        monitor = nil
        model.zoomed = nil
        // Hand the keyboard back to the app you came from.
        if !NSApp.windows.contains(where: { $0 !== window && $0.isVisible && $0.styleMask.contains(.titled) }) { NSApp.hide(nil) }
    }
}
