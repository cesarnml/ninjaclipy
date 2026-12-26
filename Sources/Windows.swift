import AppKit
import Combine
import SwiftUI
import ServiceManagement

// MARK: - Settings

final class SettingsModel: ObservableObject {
    @Published var tick = 0  // bumped each second while the window is open, so permissions and Mac shortcuts stay current
    func refresh() { tick += 1 }
}

struct SettingsView: View {
    @StateObject private var model = SettingsModel()
    @State private var note: String?   // what happened to the last shortcut you tried
    weak var app: AppDelegate?
    private let everySecond = Timer.publish(every: 1, tolerance: 0.3, on: .main, in: .common).autoconnect()

    private func bind<T>(_ get: @escaping () -> T, _ set: @escaping (T) -> Void) -> Binding<T> {
        Binding(get: get, set: { set($0); model.refresh() })
    }

    /// Popup settings show what they do.
    private func popup<T>(_ get: @escaping () -> T, _ set: @escaping (T) -> Void) -> Binding<T> {
        bind(get) { set($0); app?.showSample() }
    }

    /// Laid out for the window at its smallest, which shows all of it. In a larger one it stays this size, in the middle.
    static let width: CGFloat = 992

    var body: some View {
        let _ = model.tick
        ViewThatFits(in: .vertical) {
            cards
            ScrollView { cards.padding(.vertical, 16) }  // only on a screen too small for the window
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .toggleStyle(CoralSwitch())
        .onReceive(everySecond) { _ in model.refresh() }
    }

    private var cards: some View {
        VStack(spacing: 16) {
            Grid(horizontalSpacing: 16, verticalSpacing: 16) {  // cards beside each other are as tall as each other
                GridRow { shortcuts; popups }
                GridRow { if Raycast.installed { raycast } else { Color.clear.gridCellUnsizedAxes(.vertical) }; general }
            }
            .fixedSize(horizontal: false, vertical: true)
            if PastePermission.ready { macKeys } else { permission }
        }
        .frame(width: Self.width)
    }

    private var permission: some View {
        HStack(spacing: 14) {
            Text("NinjaClipy needs your permission to paste.").font(.system(size: 15, weight: .bold, design: .rounded))
            Spacer()
            Button("Fix Permission") { app?.welcome.show() }.controlSize(.large)
        }
        .foregroundStyle(.white).padding(.horizontal, 18).frame(height: 60)
        .background(RoundedRectangle(cornerRadius: 14).fill(Look.header))
    }

    private var shortcuts: some View {
        Card(title: "NinjaClipy shortcuts", symbol: "command", tint: ninjaRed) {
            KeyRecorder(title: "Paste bundle", combo: bind({ Prefs.pasteKey }, { if let k = $0 { Prefs.pasteKey = k } }), note: $note, app: app)
            KeyRecorder(title: "Open shelf", combo: bind({ Prefs.shelfKey }, { Prefs.shelfKey = $0 }), note: $note, clearable: true, app: app)
            Row(title: "Hold to see bundle") {
                HStack(spacing: 6) { ForEach(KeyCombo.signs, id: \.sign, content: peekKey) }
            }
            // Always here and always one line, so nothing moves when it has something to say.
            Text(KeyCombo.text(Prefs.peekKeys).count == 1 ? "Pick at least two keys to hold, or none." : note ?? "Click a shortcut to change it.")
                .font(.callout).foregroundStyle(.secondary).lineLimit(1).minimumScaleFactor(0.8)
        }
    }

    private func peekKey(_ s: (flag: NSEvent.ModifierFlags, carbon: Int, sign: String)) -> some View {
        let on = Prefs.peekKeys.contains(s.flag)
        return Button {
            if on { Prefs.peekKeys.remove(s.flag) } else { Prefs.peekKeys.insert(s.flag) }
            model.refresh()
        } label: { KeyCaps(keys: s.sign).opacity(on ? 1 : 0.35) }
            .buttonStyle(.plain).help(on ? "Click to leave it out" : "Click to use it").accessibilityAddTraits(on ? .isSelected : [])
    }

    /// The Mac's own app and its own shortcuts, so it wears its own icon. Nothing here is ours to change, so it's small and last.
    private var macKeys: some View {
        let mac = MacKeys.current()
        return HStack(spacing: 12) {
            if let i = MacKeys.icon { Image(nsImage: i).resizable().frame(width: 32, height: 32).padding(-2) }
            Text("Screenshot").font(.system(size: 15, weight: .bold, design: .rounded))
            Spacer(minLength: 12)
            macKey("Copy whole screen", mac.screen)
            macKey("Copy selection", mac.selection).padding(.leading, 18)
            Button("Change…") { MacKeys.openSettings() }.padding(.leading, 18)
                .help(MacKeys.canChoose ? "Opens System Settings" : "Opens System Settings. Choose Screenshots in the list.")
        }
        .padding(.horizontal, 18).frame(height: 60)
        .background(RoundedRectangle(cornerRadius: 14).fill(Look.card))
        .overlay(RoundedRectangle(cornerRadius: 14).strokeBorder(Look.edge))
    }

    private var popups: some View {
        Card(title: "Popups", symbol: "text.bubble.fill", tint: Color(red: 0.27, green: 0.33, blue: 0.78)) {
            Row(title: "Show popups", note: "When off, you only see one when you ask for it or a paste needs you.") {
                Toggle("Show popups", isOn: bind({ Prefs.popups }, { Prefs.popups = $0 }))
            }
            Row(title: "Position") {
                Picker("Position", selection: popup({ Prefs.popupPlace }, { Prefs.popupPlace = $0 })) {
                    Text("Near my cursor").tag(PopupPlace.near)
                    Text("Bottom center").tag(PopupPlace.center)
                    Text("Bottom right").tag(PopupPlace.corner)
                }.fixedSize()
            }
            Row(title: "Size") {
                Picker("Size", selection: popup({ Prefs.popupSize }, { Prefs.popupSize = $0 })) {
                    Text("Small").tag(PopupSize.small)
                    Text("Medium").tag(PopupSize.medium)
                    Text("Large").tag(PopupSize.large)
                }.pickerStyle(.segmented).fixedSize().tint(Look.coral)
            }
        }
    }

    private var general: some View {
        Card(title: "General", symbol: "gearshape.fill", tint: Color(red: 0.42, green: 0.42, blue: 0.5)) {
            Row(title: "Appearance") {
                Picker("Appearance", selection: bind({ Prefs.look }, { Prefs.look = $0; Prefs.applyLook() })) {
                    Text("Same as my Mac").tag("")
                    Text("Light").tag("light")
                    Text("Dark").tag("dark")
                }.fixedSize()
            }
            Row(title: "Open at login") {
                Toggle("Open at login", isOn: bind({ SMAppService.mainApp.status == .enabled }, { app?.setLogin($0) }))
            }
            Row(title: "Check for updates daily") {
                Toggle("Check for updates daily", isOn: bind({ app?.updates.automatic ?? false }, { app?.updates.automatic = $0 }))
            }
            Row(title: "Paste into agents", note: "Your shelf always keeps the full size.") {
                Picker("Paste into agents", selection: bind({ Prefs.fullSize }, { Prefs.fullSize = $0 })) {
                    Text("Half size, fewer tokens").tag(false)
                    Text("Full size").tag(true)
                }.fixedSize()
            }
            offIn
        }
    }

    /// One menu, whatever is in it, so the card never grows.
    private var offIn: some View {
        let running = NSWorkspace.shared.runningApplications.filter { $0.activationPolicy == .regular && $0.bundleIdentifier != Bundle.main.bundleIdentifier }.compactMap(\.bundleIdentifier)
        let all = Set(running).union(Prefs.ignored).sorted { appName($0).localizedCompare(appName($1)) == .orderedAscending }
        let off = Prefs.ignored.sorted()
        return Row(title: "Off in these apps") {
            Menu(off.isEmpty ? "None" : off.count == 1 ? appName(off[0]) : "\(off.count) apps") {
                ForEach(all, id: \.self) { bid in
                    Toggle(appName(bid), isOn: bind({ Prefs.ignored.contains(bid) }, { on in
                        if on { Prefs.ignored.insert(bid) } else { Prefs.ignored.remove(bid) }
                        app?.refreshHotKeys()
                    })).toggleStyle(.button)
                }
            }
            .fixedSize()
        }
    }

    private var raycast: some View {
        let missing = Command.allCases.filter { Raycast.state($0) == .new }
        return Card(title: "Raycast", symbol: "magnifyingglass", tint: Color(red: 0.95, green: 0.42, blue: 0.3)) {
            VStack(spacing: 4) {  // closer than other settings, so the whole tab fits the window
                ForEach(Command.allCases, id: \.self) { c in
                    Row(title: c.name) {
                        HStack(spacing: 10) {
                            switch Raycast.state(c) {
                            case .new: Button("Add") { add([c]) }
                            case .sent: Text("Sent to Raycast").foregroundStyle(.secondary); again(c)
                            case .added:
                                HStack(spacing: 5) { Image(systemName: "checkmark.circle.fill").foregroundStyle(Look.coral); Text("Added") }
                                again(c)
                            }
                        }
                    }
                }
            }
            Text("Each gets its check the first time you use it there.").font(.callout).foregroundStyle(.secondary)
        } trailing: {
            Button("Add All") { add(missing) }.buttonStyle(.borderedProminent).tint(Look.coral)
                .opacity(missing.count > 1 ? 1 : 0).disabled(missing.count < 2).accessibilityHidden(missing.count < 2)
        }
    }

    private func add(_ c: [Command]) { Raycast.add(c); model.refresh() }

    private func again(_ c: Command) -> some View {
        Button { add([c]) } label: { Image(systemName: "arrow.clockwise").foregroundStyle(.secondary).frame(width: 20, height: 20).contentShape(Rectangle()) }
            .buttonStyle(.plain).help("Add it again").accessibilityLabel("Add \(c.name) again")
    }

    private func macKey(_ title: String, _ keys: String?) -> some View {
        HStack(spacing: 8) {
            Text(title)
            if let keys { KeyCaps(keys: keys, tint: keyGreen) } else { Text("Off").foregroundStyle(.orange) }
        }
    }
}

/// Coral when it's on.
struct CoralSwitch: ToggleStyle {
    func makeBody(configuration c: Configuration) -> some View { Toggle(isOn: c.$isOn) { c.label }.toggleStyle(.switch).tint(Look.coral) }
}

/// Click, then press the new shortcut. Esc leaves it as it was. One that can't be had shakes, and the old one stays.
struct KeyRecorder: View {
    let title: String
    @Binding var combo: KeyCombo?
    @Binding var note: String?
    var clearable = false
    weak var app: AppDelegate?
    @State private var monitor: Any?
    @State private var shakes = 0
    @State private var down: NSEvent.ModifierFlags = []  // held so far
    /// A shortcut is being recorded, so keys mean nothing else.
    static var recording: Bool { cancel != nil }
    private static var cancel: (() -> Void)?
    private static let taken = "Not set. Another app may be using that. Try another."

    var body: some View {
        Row(title: title) {
            HStack(spacing: 8) {
                if clearable, combo != nil, monitor == nil {
                    Button { combo = nil; note = nil; app?.refreshHotKeys() } label: { Image(systemName: "xmark.circle.fill").foregroundStyle(.tertiary) }
                        .buttonStyle(.plain).help("No shortcut").accessibilityLabel("Remove shortcut")
                }
                Button(action: { if monitor == nil { start() } else { note = nil; stop() } }) {
                    Group { if monitor != nil {
                        if down.isEmpty { Text("Press new keys…").foregroundStyle(.secondary) } else {
                            HStack(spacing: 4) { KeyCaps(keys: KeyCombo.text(down)); Text("+ a key").foregroundStyle(.secondary) }
                        }
                    }
                    else if let combo { KeyCaps(keys: combo.text) } else {
                        Text("Set…").padding(.horizontal, 10).frame(height: 22).background(RoundedRectangle(cornerRadius: 6).fill(Color.primary.opacity(0.1)))
                    } }
                    .contentShape(Rectangle())  // the gaps between keys too
                }
                .buttonStyle(.plain).help("Click to change").shake(shakes)
            }
        }
        // Another app came to the front: likely the one that has those keys.
        .onReceive(NotificationCenter.default.publisher(for: NSWindow.didResignKeyNotification)) { _ in if monitor != nil { refuse(Self.taken) } }
        .onDisappear { stop() }
    }

    private func start() {
        Self.cancel?()  // the other one
        note = "Press the new keys, or Esc to keep the old ones."
        down = []
        Self.cancel = { stop() }
        app?.unregisterHotKeys()  // so the current shortcut can be pressed too
        monitor = NSEvent.addLocalMonitorForEvents(matching: [.keyDown, .flagsChanged]) { e in
            if e.type == .flagsChanged { hold(e) } else { take(e) }
            return nil
        }
    }

    /// Shows the modifiers as they go down. All let go with no key seen: another app most likely took it before it got here.
    private func hold(_ e: NSEvent) {
        let now = e.modifierFlags.intersection([.command, .option, .control, .shift])
        if now.isEmpty, KeyCombo.text(down).count > 1 { refuse(Self.taken); return }
        if now.isEmpty || !now.isSubset(of: down) { down = now }  // keep the most that were held: they're let go one by one
    }

    private func take(_ e: NSEvent) {
        let flags = e.modifierFlags.intersection([.command, .option, .control, .shift])
        if e.keyCode == 53, flags.isEmpty { note = nil; stop(); return }  // Esc
        guard let new = KeyCombo(code: e.keyCode, flags: flags) else { refuse("Not set. Use ⌘ or ⌃ plus one more, like ⌥ or ⇧."); return }
        if new.usedByMac { refuse("Not set. macOS uses \(new.text). Try another."); return }
        if new != combo, new == Prefs.pasteKey || new == Prefs.shelfKey { refuse("Not set. NinjaClipy already uses \(new.text)."); return }
        let old = combo
        combo = new
        note = nil
        stop()
        if app?.failedKeys.contains(new.text) == true {
            combo = old
            app?.refreshHotKeys()
            refuse(Self.taken)
        }
    }

    private func refuse(_ why: String) {
        stop()
        note = why
        DispatchQueue.main.async { shakes += 1 }  // on its own, or the keys coming back would fade in with it
    }

    private func stop() {
        guard let m = monitor else { return }
        NSEvent.removeMonitor(m)
        monitor = nil
        Self.cancel = nil
        app?.refreshHotKeys()
    }
}
