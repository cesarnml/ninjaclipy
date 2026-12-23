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

    var body: some View {
        let _ = model.tick
        GeometryReader { geo in ScrollView {
            VStack(spacing: 16) {
                if !PastePermission.any { permission }
                if geo.size.width >= 860 {
                    HStack(alignment: .top, spacing: 16) {
                        VStack(spacing: 16) { macKeys; shortcuts; if Raycast.installed { raycast } }
                        VStack(spacing: 16) { popups; general; offIn }
                    }
                } else {
                    VStack(spacing: 16) { macKeys; shortcuts; popups; general; offIn; if Raycast.installed { raycast } }
                }
            }
            .padding(24).frame(maxWidth: 1080).frame(maxWidth: .infinity)
        } }
        .toggleStyle(CoralSwitch())
        .onReceive(everySecond) { _ in model.refresh() }
    }

    private var permission: some View {
        HStack(spacing: 14) {
            Image(systemName: "exclamationmark.triangle.fill").font(.title2)
            Text("macOS needs your OK before NinjaClipy can paste").font(.headline)
            Spacer()
            Button("Set Up…") { app?.guide.start() }.controlSize(.large)
        }
        .foregroundStyle(.white).padding(18)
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

    /// The Mac's own app and its own shortcuts, so it wears its own icon.
    private var macKeys: some View {
        Card(title: "Screenshot", symbol: "camera.viewfinder", tint: Color(red: 0.13, green: 0.55, blue: 0.33), icon: MacKeys.icon) {
            let mac = MacKeys.current()
            macKey("Copy selection", mac.selection)
            macKey("Copy whole screen", mac.screen)
            Row(title: "", note: MacKeys.canChoose ? "Change these in System Settings." : "Change these in System Settings, under Screenshots.") {
                Button("Change…") { MacKeys.openSettings() }
            }
        }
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
        }
    }

    private var offIn: some View {
        Card(title: "Off in these apps", symbol: "moon.fill", tint: Color(red: 0.55, green: 0.32, blue: 0.7)) {
            ForEach(Prefs.ignored.sorted(), id: \.self) { bid in
                Row(title: appName(bid)) { Button("Remove") { Prefs.ignored.remove(bid); app?.refreshHotKeys(); model.refresh() } }
            }
            Menu("Add an app") {
                ForEach(NSWorkspace.shared.runningApplications.filter {
                    $0.activationPolicy == .regular && $0.bundleIdentifier != nil && $0.bundleIdentifier != Bundle.main.bundleIdentifier
                        && !Prefs.ignored.contains($0.bundleIdentifier!)
                }, id: \.processIdentifier) { a in
                    Button(a.localizedName ?? a.bundleIdentifier!) {
                        Prefs.ignored.insert(a.bundleIdentifier!); app?.refreshHotKeys(); model.refresh()
                    }
                }
            }.fixedSize()
        }
    }

    private var raycast: some View {
        let missing = Command.allCases.filter { Raycast.state($0) == .new }
        return Card(title: "Raycast", symbol: "magnifyingglass", tint: Color(red: 0.95, green: 0.42, blue: 0.3)) {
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
            Row(title: "", note: "Raycast doesn't tell us what it has, so a command gets its check the first time you run it there.") {
                Button(missing.count == Command.allCases.count ? "Add All" : "Add the Rest") { add(missing) }
                    .opacity(missing.count > 1 ? 1 : 0).disabled(missing.count < 2).accessibilityHidden(missing.count < 2)
            }
        }
    }

    private func add(_ c: [Command]) { Raycast.add(c); model.refresh() }

    private func again(_ c: Command) -> some View {
        Button { add([c]) } label: { Image(systemName: "arrow.clockwise").foregroundStyle(.secondary).frame(width: 20, height: 20).contentShape(Rectangle()) }
            .buttonStyle(.plain).help("Add it again").accessibilityLabel("Add \(c.name) again")
    }

    private func macKey(_ title: String, _ keys: String?) -> some View {
        Row(title: title) {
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

// MARK: - Welcome

struct WelcomeView: View {
    @ObservedObject var model: SettingsModel
    let allow: () -> Void
    let done: (_ login: Bool) -> Void
    @State var login: Bool

    var body: some View {
        let _ = model.tick
        let ok = PastePermission.any
        VStack(alignment: .leading, spacing: 20) {
            HStack(spacing: 14) {
                Image(nsImage: NSApp.applicationIconImage).resizable().frame(width: 56, height: 56)
                Text("Take a few screenshots,\npaste them all at once").font(.title2.bold())
            }
            VStack(alignment: .leading, spacing: 16) {
                step(1, "Copy screenshots") {
                    let mac = MacKeys.current()
                    HStack(spacing: 8) {
                        if let k = mac.selection { KeyCaps(keys: k, tint: keyGreen); Text("selection").foregroundStyle(.secondary) }
                        if let k = mac.screen { KeyCaps(keys: k, tint: keyGreen).padding(.leading, 8); Text("whole screen").foregroundStyle(.secondary) }
                        if mac.selection == nil && mac.screen == nil { Button("Turn on the shortcuts…") { MacKeys.openSettings() } }
                    }
                }
                step(2, "Paste them together") {
                    HStack(spacing: 8) {
                        KeyCaps(keys: Prefs.pasteKey.text)
                        Text("in Claude, Codex, a Finder folder…").foregroundStyle(.secondary)
                    }
                }
                step(3, "Let NinjaClipy press Paste for you") {
                    Text("macOS will warn that this lets an app control your Mac. NinjaClipy pastes when you press the keys, finds the text box you're in and which screenshots it already has, and opens the Screenshots page in System Settings. It doesn't record your screen, your sound or what you type, and never will.")
                        .foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
                    if ok { Label("Allowed", systemImage: "checkmark.circle.fill").foregroundStyle(.green) }
                    else { Button("Show Me Where", action: allow).buttonStyle(.borderedProminent).tint(Look.coral) }
                }
            }
            Text("Screenshots stay on this Mac and are deleted after 24 hours.").font(.callout).foregroundStyle(.secondary)
            HStack {
                Toggle("Open NinjaClipy at login", isOn: $login)
                Spacer()
                Button(ok ? "Done" : "Not Now") { done(login) }.keyboardShortcut(ok ? .defaultAction : .cancelAction)
            }
        }
        .padding(24)
        .frame(width: 480)
    }

    private func step<C: View>(_ n: Int, _ title: String, @ViewBuilder _ content: () -> C) -> some View {
        HStack(alignment: .top, spacing: 12) {
            Text("\(n)").font(.callout.bold()).foregroundStyle(.white).frame(width: 24, height: 24).background(Circle().fill(Look.coral))
            VStack(alignment: .leading, spacing: 7) {
                Text(title).font(.headline)
                content()
            }
        }
    }
}

/// Shown on first launch, and from the menu until pasting is allowed.
final class Welcome: NSObject, NSWindowDelegate {
    private var window: NSWindow?
    private var timer: Timer?
    private let model = SettingsModel()
    weak var app: AppDelegate?

    func view() -> WelcomeView {
        WelcomeView(model: model, allow: { [weak self] in self?.app?.guide.start() }, done: { [weak self] login in
            if login != (SMAppService.mainApp.status == .enabled) { self?.app?.setLogin(login) }
            self?.window?.close()
        }, login: !Prefs.onboarded || SMAppService.mainApp.status == .enabled)
    }

    func show() {
        if window == nil {
            let w = NSWindow(contentViewController: NSHostingController(rootView: view()))
            w.title = "Welcome to NinjaClipy"
            w.styleMask = [.titled, .closable]
            w.isReleasedWhenClosed = false
            w.delegate = self
            w.center()
            window = w
        }
        model.refresh()
        window.map(Stage.present)
        if timer == nil {
            let t = Timer(timeInterval: 1, repeats: true) { [weak self] _ in self?.model.refresh() }
            RunLoop.main.add(t, forMode: .common)
            timer = t
        }
    }

    func windowWillClose(_ notification: Notification) {
        timer?.invalidate()
        timer = nil
        // While you're being shown where to click, that card has to stay up.
        Stage.closed(window, hide: app?.guide.running != true)
        window = nil  // built afresh next time, so the login box shows how things are
        Prefs.onboarded = true
    }
}
