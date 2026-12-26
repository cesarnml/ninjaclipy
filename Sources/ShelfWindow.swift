import AppKit
import SwiftUI

// MARK: - Shelf

/// Small versions of the shots, made once: a full-screen shot is far bigger than its spot in the grid.
enum Thumbs {
    private static let cache = NSCache<NSString, NSImage>()
    static func load(_ url: URL, stamp: Int = 0, size: CGFloat = 640) async -> NSImage? {
        let key = "\(url.path)#\(Int(size))#\(stamp)" as NSString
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
    @Published var tab = Tab.shelf
    @Published var confirming = false    // asking whether to delete everything
    var enterDeletes = false             // Return says yes: only when you asked for it yourself, not a web page
    @Published var band: Set<String>?    // what a rectangle being drawn would pick
    var hovered: String?
    var anchor: String?                  // the last shot clicked: ⇧-click picks from here
    var frames: [String: CGRect] = [:]
    // Set by the shelf, which knows what's showing.
    var enlarge: ((String) -> Void)?
    var pickAll: (() -> Void)?
    var pickNone: (() -> Void)?
    var delete: ((String) -> Void)?
    var undelete: (() -> Bool)?          // false: there was nothing to bring back
    func confirm(enter: Bool) { enterDeletes = enter; confirming = true }
    func refresh() { tick += 1 }
}

/// Pure: what the arrows go through from `id`: the picked shots if it's one of them, otherwise everything showing.
func flipThrough(_ id: String, showing: [String], picked: Set<String>) -> [String] {
    picked.contains(id) ? showing.filter(picked.contains) : showing
}

/// Pure: everything from one shot to another, both included.
func range(_ ids: [String], from a: String?, to b: String) -> [String] {
    guard let j = ids.firstIndex(of: b) else { return [] }
    guard let a, let i = ids.firstIndex(of: a) else { return [b] }
    return Array(ids[min(i, j)...max(i, j)])
}

private struct Frames: PreferenceKey {
    static let defaultValue: [String: CGRect] = [:]
    static func reduce(value: inout [String: CGRect], nextValue: () -> [String: CGRect]) { value.merge(nextValue()) { $1 } }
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
    /// The large view: what the arrows go through, and where to start.
    let zoom: (_ ids: [String], _ at: String) -> Void
    /// The picked shots were dropped somewhere.
    let dragged: () -> Void
    @State private var bandRect: CGRect?
    @State private var bandAdds = false

    private var shots: [Shot] { shelf.shots.reversed().filter(model.filter.keeps) }
    private var picked: Set<String> { model.band ?? Set(shelf.bundle) }

    var body: some View {
        let _ = model.tick
        VStack(spacing: 0) {
            if !shelf.shots.isEmpty { filters }
            if shots.isEmpty { empty } else { grid }
            Divider()
            footer
        }
        .onAppear {
            model.hovered = nil
            model.enlarge = enlarge
            model.pickAll = { shelf.pick(Array(Set(shelf.bundle).union(shots.map(\.id)))); changed() }
            model.pickNone = { shelf.pick([]); changed() }
            model.delete = { id in if shots.contains(where: { $0.id == id }) { delete([id]) } }
            model.undelete = {
                guard shelf.canUndrop else { return false }
                shelf.undrop(); changed()
                return true
            }
        }
        .sheet(isPresented: $model.confirming) {
            DeleteAll(count: shelf.shots.count, enter: model.enterDeletes, cancel: { model.confirming = false }) {
                model.confirming = false
                shelf.clear(); model.filter = .all; changed()
            }
        }
    }

    private func delete(_ ids: [String]) { model.hovered = nil; shelf.drop(ids); changed() }

    private var filters: some View {
        let taken = apps(shelf.shots.compactMap(\.app)), used = apps(shelf.shots.flatMap { $0.usedIn ?? [] })
        return ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                chip("All", .all)
                chip("Not used yet", .unused)
                if !taken.isEmpty {
                    Text("Copied from").foregroundStyle(.secondary).padding(.leading, 12)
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
            .foregroundStyle(on ? Look.ink : .primary)
            .background(RoundedRectangle(cornerRadius: 13).fill(on ? Look.coral : Look.card)).overlay(RoundedRectangle(cornerRadius: 13).strokeBorder(on ? .clear : Look.edge))
            .contentShape(RoundedRectangle(cornerRadius: 13))
        }
        .buttonStyle(.plain).accessibilityAddTraits(on ? .isSelected : [])
    }

    private func enlarge(_ id: String) {
        zoom(flipThrough(id, showing: shots.map(\.id), picked: Set(shelf.bundle)), id)
    }

    /// ⇧ picks everything from the last shot clicked to this one.
    private func click(_ s: Shot) {
        if NSEvent.modifierFlags.contains(.shift), model.anchor != nil {
            shelf.pick(Array(Set(shelf.bundle).union(range(shots.map(\.id), from: model.anchor, to: s.id))))
        } else { shelf.toggle(s.id) }
        model.anchor = s.id
        changed()
    }

    /// A rectangle drawn from the empty space picks what it touches. With ⇧ or ⌘ it adds to what's picked, as in Finder.
    private var banding: some Gesture {
        DragGesture(minimumDistance: 4, coordinateSpace: .named("grid"))
            .onChanged { g in
                // From a picture it's a drag of the shot itself. Below it is a shot's name.
                if bandRect == nil, model.frames.values.contains(where: { $0.contains(g.startLocation) && g.startLocation.y < $0.maxY - 24 }) { return }
                if bandRect == nil { bandAdds = !NSEvent.modifierFlags.isDisjoint(with: [.shift, .command]) }
                let r = CGRect(x: min(g.startLocation.x, g.location.x), y: min(g.startLocation.y, g.location.y),
                               width: abs(g.translation.width), height: abs(g.translation.height))
                bandRect = r
                let hit = Set(model.frames.filter { $0.value.intersects(r) }.keys)
                // Touching nothing changes nothing, so a stray drag can't lose what you picked.
                let now = hit.isEmpty ? nil : bandAdds ? hit.union(shelf.bundle) : hit
                if model.band != now { model.band = now }
            }
            .onEnded { _ in
                if let b = model.band { shelf.pick(Array(b)) }
                bandRect = nil
                model.band = nil
                changed()
            }
    }

    private var grid: some View {
        GeometryReader { geo in ScrollView {
            LazyVGrid(columns: [GridItem(.adaptive(minimum: 230, maximum: 380), spacing: 18)], spacing: 18) {
                ForEach(shots, id: \.id) { s in
                    ShotCell(shot: s, url: shelf.url(s), on: picked.contains(s.id),
                             dragging: picked.contains(s.id) ? shelf.next.shots.map(shelf.url) : [shelf.url(s)],
                             click: { click(s) },
                             zoom: { enlarge(s.id) },
                             dropped: { if picked.contains(s.id) { dragged() } },
                             remove: { delete([s.id]) },
                             hover: { model.hovered = $0 ? s.id : model.hovered == s.id ? nil : model.hovered })
                        .background(GeometryReader { g in Color.clear.preference(key: Frames.self, value: [s.id: g.frame(in: .named("grid"))]) })
                }
            }
            .padding(20)
            .frame(minHeight: geo.size.height, alignment: .top)
            .contentShape(Rectangle())
            .overlay(alignment: .topLeading) {
                if let r = bandRect {
                    Rectangle().fill(Look.coral.opacity(0.16)).overlay(Rectangle().strokeBorder(Look.coral))
                        .frame(width: r.width, height: r.height).offset(x: r.minX, y: r.minY).allowsHitTesting(false)
                }
            }
            .gesture(banding)
            .coordinateSpace(name: "grid")
            // Rows scrolled away while drawing still count.
            .onPreferenceChange(Frames.self) { f in if bandRect == nil { model.frames = f } else { model.frames.merge(f) { $1 } } }
        } }
    }

    private var empty: some View {
        VStack(spacing: 10) {
            if shelf.shots.isEmpty, let n = NSImage(named: "NinjaPockets") { Image(nsImage: n).resizable().scaledToFit().frame(height: 190).accessibilityHidden(true) }
            Text(shelf.shots.isEmpty ? "No shots yet" : "None here").font(.system(size: 20, weight: .bold, design: .rounded))
            if shelf.shots.isEmpty {
                let mac = MacKeys.current()
                VStack(alignment: .leading, spacing: 8) {
                    if let k = mac.screen { HStack { KeyCaps(keys: k, tint: keyGreen); Text("copies the whole screen").foregroundStyle(.secondary) } }
                    if let k = mac.selection { HStack { KeyCaps(keys: k, tint: keyGreen); Text("copies part of the screen").foregroundStyle(.secondary) } }
                    if mac.selection == nil, mac.screen == nil { Button("Turn on the shortcuts…") { MacKeys.openSettings() } }
                }
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private var footer: some View {
        let n = picked.count
        return HStack(spacing: 10) {
            if n == 0 { if !shots.isEmpty { Text("Click the shots you want to paste").foregroundStyle(.secondary) } } else {
                HStack(spacing: 6) { Image(systemName: "checkmark.circle.fill").foregroundStyle(Look.coral); Text("\(n) picked") }.font(.headline)
                KeyCaps(keys: Prefs.pasteKey.text)
                Text("pastes \(n == 1 ? "it" : "them") wherever you're typing").foregroundStyle(.secondary).lineLimit(1)
            }
            Spacer()
            if shelf.canUndrop {
                HStack(spacing: 6) { KeyCaps(keys: "⌘Z"); Text("brings back what you deleted").foregroundStyle(.secondary) }.lineLimit(1)
            } else if !shots.isEmpty {
                ViewThatFits(in: .horizontal) {
                    HStack(spacing: 6) { KeyCaps(keys: "Space"); Text("enlarges the one you point at").foregroundStyle(.secondary) }
                    HStack(spacing: 6) { KeyCaps(keys: "Space"); Text("enlarges").foregroundStyle(.secondary) }
                    Color.clear.frame(width: 0, height: 0)
                }
                .lineLimit(1)
            }
            if n > 0 { Button { shelf.pick([]); changed() } label: { HStack(spacing: 6) { Text("Deselect All"); Text("⇧⌘A").foregroundStyle(.secondary) } } }
            Menu("Delete") {
                if n > 0 { Button("Delete \(n) Picked") { delete(shelf.bundle) } }
                Button("Delete All…") { model.confirm(enter: true) }
            }
            .fixedSize().disabled(shelf.shots.isEmpty)
        }
        .padding(.horizontal, 20).padding(.vertical, 12)
        .background(Look.card)
    }
}

/// Asks before deleting everything: the one delete that can't be undone.
struct DeleteAll: View {
    let count: Int
    let enter: Bool   // Return deletes
    let cancel: () -> Void
    let delete: () -> Void

    var body: some View {
        VStack(spacing: 8) {
            Text(count == 1 ? "Delete your only shot?" : "Delete all \(count) shots?").font(.system(size: 17, weight: .bold, design: .rounded))
            Text("You can't get \(count == 1 ? "it" : "them") back.").foregroundStyle(.secondary)
            HStack(spacing: 10) {
                key("Cancel", "esc", Color.primary, Color.primary.opacity(0.12), cancel).keyboardShortcut(.cancelAction)
                key("Delete All", enter ? "↩" : nil, .white, Look.header, delete).keyboardShortcut(enter ? .defaultAction : nil)
            }
            .padding(.top, 12)
        }
        .padding(22).frame(width: 340).background(Look.card)
    }

    private func key(_ title: String, _ hint: String?, _ ink: Color, _ fill: Color, _ act: @escaping () -> Void) -> some View {
        Button(action: act) {
            HStack(spacing: 7) { Text(title).fontWeight(.semibold); if let hint { Text(hint).opacity(0.75) } }
                .foregroundStyle(ink).frame(maxWidth: .infinity).frame(height: 34)
                .background(RoundedRectangle(cornerRadius: 9).fill(fill)).contentShape(Rectangle())
        }
        .buttonStyle(.plain).accessibilityLabel(title)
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
                RoundedRectangle(cornerRadius: 10).fill(Look.card)
                if let image {
                    Image(nsImage: image).resizable().scaledToFit().clipShape(RoundedRectangle(cornerRadius: 5)).padding(8)
                        .opacity(on || over || shot.pastedAt == nil ? 1 : 0.55)
                }
                DragShots(urls: dragging, clicked: click, changed: { _, taken in if taken { dropped() } })
            }
            .aspectRatio(1.6, contentMode: .fit)
            .overlay(RoundedRectangle(cornerRadius: 10).strokeBorder(on ? Look.coral : over ? Look.coral.opacity(0.5) : Look.edge, lineWidth: on ? 3 : 1))
            .overlay(alignment: .topLeading) {
                if on { Check(on: true).padding(8).allowsHitTesting(false) }
            }
            .overlay(alignment: .bottomLeading) {
                Text(shot.date, style: .time).font(.system(size: 11, weight: .semibold)).monospacedDigit().foregroundStyle(.white)
                    .padding(.horizontal, 7).padding(.vertical, 3).background(Capsule().fill(.black.opacity(0.7))).padding(8).allowsHitTesting(false)
            }
            .overlay(alignment: .bottomTrailing) {
                if shot.hasDrawing {
                    Image(systemName: "pencil").font(.system(size: 11, weight: .bold)).foregroundStyle(.white)
                        .frame(width: 22, height: 22).background(Circle().fill(Look.coral)).padding(8).allowsHitTesting(false)
                        .help("Drawn on").accessibilityLabel("Drawn on")
                }
            }
            .overlay(alignment: .topTrailing) {
                if over {
                    HStack(spacing: 6) {
                        tool("arrow.up.left.and.arrow.down.right", "Make it bigger (Space)", zoom)
                        tool("trash", "Delete (D)", remove)
                    }.padding(8)
                }
            }
            HStack(spacing: 5) {
                if let a = shot.app { Image(nsImage: appIcon(a)).resizable().frame(width: 16, height: 16); Text(appName(a)).lineLimit(1) }
                Spacer(minLength: 0)
                if let used = shot.usedIn, !used.isEmpty {
                    Image(systemName: "arrow.right").font(.caption).foregroundStyle(.secondary)
                    ForEach(used, id: \.self) { Image(nsImage: appIcon($0)).resizable().frame(width: 16, height: 16).help("Pasted into \(appName($0))") }
                }
            }
            .font(.callout)
        }
        .onHover { over = $0; hover($0) }
        .task(id: "\(url.path)\(shot.stamp)") { image = await Thumbs.load(url, stamp: shot.stamp) }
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
