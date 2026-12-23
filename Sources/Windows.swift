import AppKit
import SwiftUI
import ServiceManagement

// MARK: - Settings window

final class SettingsModel: ObservableObject {
    @Published var tick = 0  // bumped each second while the window is open, so permissions and Mac shortcuts stay current
    func refresh() { tick += 1 }
}

struct SettingsView: View {
    @ObservedObject var model: SettingsModel
    weak var app: AppDelegate?

    private func bind<T>(_ get: @escaping () -> T, _ set: @escaping (T) -> Void) -> Binding<T> {
        Binding(get: get, set: { set($0); model.refresh() })
    }

    private func name(_ bid: String) -> String {
        guard let u = NSWorkspace.shared.urlForApplication(withBundleIdentifier: bid) else { return bid }
        return FileManager.default.displayName(atPath: u.path).replacingOccurrences(of: ".app", with: "")
    }

    var body: some View {
        let _ = model.tick
        Form {
            if !PastePermission.any {
                Section {
                    LabeledContent {
                        Button("Set Up…") { app?.guide.start() }.buttonStyle(.borderedProminent).tint(ninjaRed)
                    } label: {
                        Label("macOS needs your OK before NinjaClipy can paste", systemImage: "exclamationmark.triangle.fill")
                    }
                }
            }
            Section {
                let mac = MacKeys.current()
                macKey("Copy selection", mac.selection)
                macKey("Copy whole screen", mac.screen)
            } header: {
                HStack {
                    Text("Screenshot shortcuts")
                    Spacer()
                    Button("Change…") { MacKeys.openSettings() }.controlSize(.small)
                        .help("Opens Keyboard Shortcuts in System Settings. Choose Screenshots there.")
                }
            }
            Section("NinjaClipy shortcuts") {
                KeyRecorder(title: "Paste bundle", combo: bind({ Prefs.pasteKey }, { if let k = $0 { Prefs.pasteKey = k } }), app: app)
                KeyRecorder(title: "Open shelf", combo: bind({ Prefs.shelfKey }, { Prefs.shelfKey = $0 }), clearable: true, app: app)
                LabeledContent {
                    HStack(spacing: 10) {
                        ForEach(KeyCombo.signs.reversed(), id: \.sign) { s in
                            Toggle(s.sign, isOn: bind({ Prefs.peekKeys.contains(s.flag) }, { on in
                                if on { Prefs.peekKeys.insert(s.flag) } else { Prefs.peekKeys.remove(s.flag) }
                            })).toggleStyle(.checkbox)
                        }
                    }
                } label: {
                    Text("Hold to see bundle")
                    if KeyCombo.text(Prefs.peekKeys).count == 1 { Text("Pick at least two, or none.").foregroundStyle(.orange) }
                }
            }
            Section("Popups") {
                Toggle("Show my bundle when I switch to an agent", isOn: bind({ Prefs.preview }, { Prefs.preview = $0 }))
                Picker("Show popups", selection: bind({ Prefs.popupsInCorner }, { Prefs.popupsInCorner = $0 })) {
                    Text("Near my cursor").tag(false)
                    Text("Bottom right").tag(true)
                }
            }
            Section {
                ForEach(Prefs.ignored.sorted(), id: \.self) { bid in
                    LabeledContent(name(bid)) { Button("Remove") { Prefs.ignored.remove(bid); app?.refreshHotKeys(); model.refresh() } }
                }
                Menu("Add an app") {
                    ForEach(NSWorkspace.shared.runningApplications.filter {
                        $0.activationPolicy == .regular && $0.bundleIdentifier != nil && !Prefs.ignored.contains($0.bundleIdentifier!)
                    }, id: \.processIdentifier) { a in
                        Button(a.localizedName ?? a.bundleIdentifier!) {
                            Prefs.ignored.insert(a.bundleIdentifier!); app?.refreshHotKeys(); model.refresh()
                        }
                    }
                }.fixedSize()
            } header: { Text("Off in these apps") }
            Section("General") {
                Picker("Appearance", selection: bind({ Prefs.look }, { Prefs.look = $0; Prefs.applyLook() })) {
                    Text("Same as my Mac").tag("")
                    Text("Light").tag("light")
                    Text("Dark").tag("dark")
                }
                Toggle("Open at login", isOn: bind({ SMAppService.mainApp.status == .enabled }, { app?.setLogin($0) }))
                Toggle("Check for updates daily", isOn: bind({ app?.updates.automatic ?? false }, { app?.updates.automatic = $0 }))
            }
        }
        .formStyle(.grouped)
        .frame(width: 480, height: 600)
    }

    private func macKey(_ title: String, _ keys: String?) -> some View {
        LabeledContent(title) {
            if let keys { KeyCaps(keys: keys, tint: keyGreen) } else { Text("Off").foregroundStyle(.orange) }
        }
    }
}

/// Click, then press the new shortcut. Esc leaves it as it was.
struct KeyRecorder: View {
    let title: String
    @Binding var combo: KeyCombo?
    var clearable = false
    weak var app: AppDelegate?
    @State private var monitor: Any?
    @State private var problem: String?

    var body: some View {
        LabeledContent {
            HStack(spacing: 8) {
                if clearable, combo != nil, monitor == nil {
                    Button { combo = nil; app?.refreshHotKeys() } label: { Image(systemName: "xmark.circle.fill").foregroundStyle(.tertiary) }
                        .buttonStyle(.plain).help("No shortcut").accessibilityLabel("Remove shortcut")
                }
                Button(action: { monitor == nil ? start() : stop() }) {
                    if monitor != nil { Text("Press new keys…").foregroundStyle(.secondary) }
                    else if let combo { KeyCaps(keys: combo.text) } else { Text("Set…") }
                }
                .buttonStyle(.plain).help("Click to change")
            }
        } label: {
            Text(title)
            if let problem { Text(problem).foregroundStyle(.orange) }
        }
        .onReceive(NotificationCenter.default.publisher(for: NSWindow.didResignKeyNotification)) { _ in stop() }
    }

    private func start() {
        problem = nil
        app?.unregisterHotKeys()  // so the current shortcut can be pressed too
        monitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { e in
            take(e)
            return nil
        }
    }

    private func take(_ e: NSEvent) {
        let flags = e.modifierFlags.intersection([.command, .option, .control, .shift])
        if e.keyCode == 53, flags.isEmpty { stop(); return }  // Esc
        guard let new = KeyCombo(code: e.keyCode, flags: flags) else { problem = "Use ⌘ or ⌃ plus one more, like ⌥ or ⇧."; return }
        if new.usedByMac { problem = "macOS already uses \(new.text)."; return }
        if new != combo, new == Prefs.pasteKey || new == Prefs.shelfKey { problem = "NinjaClipy already uses \(new.text)."; return }
        let old = combo
        combo = new
        stop()
        if app?.failedKeys.contains(new.text) == true {
            problem = "Another app already uses \(new.text)."
            combo = old
            app?.refreshHotKeys()
        }
    }

    private func stop() {
        guard let m = monitor else { return }
        NSEvent.removeMonitor(m)
        monitor = nil
        app?.refreshHotKeys()
    }
}

final class SettingsWindow: NSObject, NSWindowDelegate {
    private var window: NSWindow?
    private var timer: Timer?
    private let model = SettingsModel()

    func show(_ app: AppDelegate) {
        if window == nil {
            let w = NSWindow(contentViewController: NSHostingController(rootView: SettingsView(model: model, app: app)))
            w.title = "NinjaClipy Settings"
            w.styleMask = [.titled, .closable]
            w.isReleasedWhenClosed = false
            w.delegate = self
            w.center()
            window = w
        }
        model.refresh()
        NSApp.activate(ignoringOtherApps: true)
        window?.makeKeyAndOrderFront(nil)
        if timer == nil {
            let t = Timer(timeInterval: 1, repeats: true) { [weak self] _ in self?.model.refresh() }
            RunLoop.main.add(t, forMode: .common)
            timer = t
        }
    }

    func windowWillClose(_ n: Notification) { timer?.invalidate(); timer = nil }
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
                    Text("macOS will warn that this lets an app control your Mac. NinjaClipy only pastes when you press the keys and finds the text box you're in. It doesn't record your screen, your sound or what you type, and never will.")
                        .foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
                    if ok { Label("Allowed", systemImage: "checkmark.circle.fill").foregroundStyle(.green) }
                    else { Button("Show Me Where", action: allow).buttonStyle(.borderedProminent).tint(ninjaRed) }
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
            Text("\(n)").font(.callout.bold()).foregroundStyle(.white).frame(width: 24, height: 24).background(Circle().fill(ninjaRed))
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
        NSApp.activate(ignoringOtherApps: true)
        window?.makeKeyAndOrderFront(nil)
        if timer == nil {
            let t = Timer(timeInterval: 1, repeats: true) { [weak self] _ in self?.model.refresh() }
            RunLoop.main.add(t, forMode: .common)
            timer = t
        }
    }

    func windowWillClose(_ notification: Notification) {
        timer?.invalidate()
        timer = nil
        window = nil  // built afresh next time, so the login box shows how things are
        Prefs.onboarded = true
    }
}
