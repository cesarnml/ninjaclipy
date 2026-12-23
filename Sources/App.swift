import AppKit
import Carbon.HIToolbox
import ServiceManagement
import Sparkle

// MARK: - Updates

/// Sparkle, with quiet reminders: a daily check that finds an update shows a popup and a menu item
/// instead of opening a window over whatever the user is doing.
final class Updates: NSObject, SPUStandardUserDriverDelegate {
    private(set) var ready: String?  // version waiting for the user, if any
    var onFound: ((String) -> Void)?
    private lazy var controller = SPUStandardUpdaterController(
        startingUpdater: false, updaterDelegate: nil, userDriverDelegate: self)

    func start() { controller.startUpdater() }

    var automatic: Bool {
        get { controller.updater.automaticallyChecksForUpdates }
        set { controller.updater.automaticallyChecksForUpdates = newValue }
    }

    /// Also brings up an update that a daily check already found.
    func check() {
        NSApp.activate(ignoringOtherApps: true)
        controller.checkForUpdates(nil)
    }

    var supportsGentleScheduledUpdateReminders: Bool { true }

    func standardUserDriverShouldHandleShowingScheduledUpdate(_ update: SUAppcastItem, andInImmediateFocus immediateFocus: Bool) -> Bool {
        false
    }

    func standardUserDriverWillHandleShowingUpdate(_ handleShowingUpdate: Bool, forUpdate update: SUAppcastItem, state: SPUUserUpdateState) {
        guard !handleShowingUpdate else { return }
        ready = update.displayVersionString
        onFound?(update.displayVersionString)
    }

    func standardUserDriverWillFinishUpdateSession() { ready = nil }
}

// MARK: - App

var delegateRef: AppDelegate?

final class AppDelegate: NSObject, NSApplicationDelegate, NSMenuDelegate {
    var shelf: Shelf!
    let popup = Popup()
    let welcome = Welcome()
    let updates = Updates()
    let guide = Guide()
    let settings = SettingsWindow()
    let shelfWindow = ShelfWindow()
    var statusItem: NSStatusItem!
    var timers: [Timer] = []
    var activity: NSObjectProtocol?
    var hotKeys: [EventHotKeyRef?] = []
    var failedKeys: [String] = []
    var lastCount = 0
    var lastOtherApp: NSRunningApplication?
    var pasting = false
    var clipHasFiles = false         // Finder's own ⌥⌘V (Move Item Here) is meant when files were copied last
    var repeatAsked: (app: String, at: Date)?  // a second press in the same app, within a few seconds, means it
    var heldPolls = 0
    var restoreWork: DispatchWorkItem?
    var before: ClipboardCopy?
    var batchCount = -1              // the clipboard's change count while it holds our batch

    func applicationDidFinishLaunching(_ note: Notification) {
        NSApp.setActivationPolicy(.accessory)
        delegateRef = self
        migratePrefs()
        Prefs.applyLook()
        shelf = Shelf(dir: shelfDir())
        shelf.expire()
        welcome.app = self

        // Stop App Nap from stretching the poll interval and dropping quick copies.
        activity = ProcessInfo.processInfo.beginActivity(
            options: .userInitiatedAllowingIdleSystemSleep, reason: "Watching the clipboard for screenshots")

        statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        // The ninja head; a template image, so macOS tints it for light and dark menu bars.
        let icon = Bundle.main.image(forResource: "MenuBarIconTemplate")
            ?? NSImage(systemSymbolName: "photo.stack", accessibilityDescription: "NinjaClipy")
        icon?.isTemplate = true
        icon?.size = NSSize(width: 18, height: 18)
        icon?.accessibilityDescription = "NinjaClipy"
        statusItem.button?.image = icon
        let menu = NSMenu()
        menu.delegate = self
        statusItem.menu = menu
        statusItem.button?.imagePosition = .imageLeading
        showCount()

        // Whatever is on the clipboard at launch isn't a new shot.
        lastCount = NSPasteboard.general.changeCount
        clipHasFiles = NSPasteboard.general.types?.contains(.fileURL) ?? false
        // Nobody copies two screenshots within 0.3 s; slower polling saves battery.
        let poll = Timer(timeInterval: 0.3, repeats: true) { [weak self] _ in self?.poll() }
        poll.tolerance = 0.1
        let expiry = Timer(timeInterval: 300, repeats: true) { [weak self] _ in if self?.shelf.expire() == true { self?.showCount() } }
        expiry.tolerance = 30
        for t in [poll, expiry] { RunLoop.main.add(t, forMode: .common) }  // .common keeps polling while the menu is open
        timers = [poll, expiry]

        installHotKeyHandler()
        NSWorkspace.shared.notificationCenter.addObserver(
            self, selector: #selector(frontAppChanged(_:)),
            name: NSWorkspace.didActivateApplicationNotification, object: nil)
        if let front = NSWorkspace.shared.frontmostApplication { track(front) }
        refreshHotKeys()
        if !Prefs.onboarded { welcome.show() }
        updates.onFound = { [weak self] v in
            self?.popup.show(PopupContent(title: "NinjaClipy \(v) is ready", detail: "Install it from the menu bar."), at: .pointer, seconds: 4)
        }
        updates.start()
        guide.onDone = { [weak self] in
            self?.popup.show(PopupContent(title: "All set", keys: Prefs.pasteKey.text, after: "pastes your bundle"), at: .pointer, seconds: 5)
        }
    }

    // MARK: Clipboard

    func poll() {
        checkHeldKeys()
        let pb = NSPasteboard.general
        let count = pb.changeCount
        guard count != lastCount else { return }
        lastCount = count
        let items = pb.pasteboardItems ?? []
        let files = pb.types?.contains(.fileURL) ?? false
        if files != clipHasFiles { clipHasFiles = files; refreshHotKeys() }
        guard shotType(for: items.flatMap { $0.types.map(\.rawValue) }) != nil else { shelf.forgetLast(); return }
        var added: Shot?
        for item in items {
            guard let t = shotType(for: item.types.map(\.rawValue)),
                  let d = item.data(forType: NSPasteboard.PasteboardType(t)),
                  let png = pngData(d, type: t) else { continue }
            if let s = shelf.add(png, from: lastOtherApp?.bundleIdentifier) { added = s }
        }
        if let s = added { showCount(); showNewShot(s) }
    }

    func showNewShot(_ s: Shot) {
        popup.show(PopupContent(shots: [shelf.url(s)], title: "\(plural(shelf.batch.count)) ready", keys: Prefs.pasteKey.text, after: "to paste",
                                bundle: shelf.batch.map(shelf.url)),
                   at: .pointer, seconds: 3, onOpen: { [weak self] in self?.openShelf(at: $0) }, onDragged: { [weak self] in self?.bundleDragged() })
    }

    func openShelf(at u: URL) { shelfWindow.show(self, zoom: shelf.shots.first { shelf.url($0) == u }?.id) }

    func showNoShots(at spot: Spot) {
        if !shelf.shots.isEmpty {
            popup.show(PopupContent(title: "Nothing picked", detail: "Copy a screenshot, or pick some on the shelf.", keys: Prefs.shelfKey?.text,
                                    after: "opens it"), at: spot, seconds: 5)
            return
        }
        let mac = MacKeys.current()
        popup.show(PopupContent(title: "No shots yet", detail: "Copy a screenshot first.", keys: mac.selection ?? mac.screen,
                                after: mac.selection != nil ? "copies a selection" : "copies the whole screen"), at: spot, seconds: 5)
    }

    /// The bundle was dropped somewhere by hand: as good as pasted, but where isn't known.
    func bundleDragged() { if !shelf.batch.isEmpty { _ = shelf.takeBatch(); showCount() } }

    /// How many shots the next paste holds, beside the menu-bar icon.
    func showCount() {
        let n = shelf.batch.count
        statusItem.button?.title = n > 0 ? "\(n)" : ""
        shelfWindow.model.refresh()
    }

    // MARK: Preview

    /// Shows the bundle, and where it would go.
    func showPreview(seconds: Double) {
        guard let app = lastOtherApp else { return }
        let shots = shelf.next.shots, urls = shots.map(shelf.url)
        guard !shots.isEmpty else { showNoShots(at: .typing(app)); return }
        let again = shelf.batch.isEmpty
        popup.show(PopupContent(shots: urls, title: again ? "Your last \(plural(shots.count))" : "\(plural(shots.count)) ready",
                                keys: Prefs.pasteKey.text, after: "to paste \(again ? "again " : "")into \(app.localizedName ?? "this app")", bundle: urls),
                   at: .typing(app), seconds: seconds, onOpen: { [weak self] in self?.openShelf(at: $0) }, onDragged: { [weak self] in self?.bundleDragged() })
    }

    /// Holding the peek keys alone for about half a second shows the bundle. Part of the clipboard poll, so it costs nothing extra.
    func checkHeldKeys() {
        let keys = Prefs.peekKeys
        let held = KeyCombo.text(keys).count > 1 && NSEvent.modifierFlags.intersection([.option, .command, .shift, .control]) == keys
        heldPolls = held ? heldPolls + 1 : 0
        if heldPolls == 2, !pasting, !NSApp.isActive, !hotKeys.isEmpty { showPreview(seconds: 3) }
    }

    // MARK: Hotkeys

    func installHotKeyHandler() {
        var spec = EventTypeSpec(eventClass: OSType(kEventClassKeyboard), eventKind: UInt32(kEventHotKeyPressed))
        InstallEventHandler(GetApplicationEventTarget(), { _, event, _ in
            var hk = EventHotKeyID()
            GetEventParameter(event, EventParamName(kEventParamDirectObject), EventParamType(typeEventHotKeyID),
                              nil, MemoryLayout<EventHotKeyID>.size, nil, &hk)
            let id = hk.id
            DispatchQueue.main.async { if id == 2 { delegateRef?.toggleShelf() } else { delegateRef?.pasteBatch() } }
            return noErr
        }, 1, &spec, nil, nil)
    }

    func unregisterHotKeys() {
        for ref in hotKeys { if let ref { UnregisterEventHotKey(ref) } }
        hotKeys = []
    }

    func registerHotKeys(paste: Bool) {
        unregisterHotKeys()
        failedKeys = []
        for (id, key) in [(1, paste ? Prefs.pasteKey : nil), (2, Prefs.shelfKey)] as [(UInt32, KeyCombo?)] {
            guard let k = key else { continue }
            var ref: EventHotKeyRef?
            if RegisterEventHotKey(k.code, k.mods, EventHotKeyID(signature: OSType(0x4E434C50), id: id), GetApplicationEventTarget(), 0, &ref) == noErr {
                hotKeys.append(ref)
            } else {
                failedKeys.append(k.text)
            }
        }
    }

    /// The shortcuts work everywhere except in ignored apps, and pasting not in Finder while ⌥⌘V would move files there.
    func refreshHotKeys() {
        let front = NSWorkspace.shared.frontmostApplication?.bundleIdentifier
        if front.map(Prefs.ignored.contains) == true { unregisterHotKeys() } else { registerHotKeys(paste: !finderWants(front)) }
    }

    /// Finder's own Move Item Here: files were copied last, and the shortcut is still ⌥⌘V.
    func finderWants(_ front: String?) -> Bool { front == "com.apple.finder" && clipHasFiles && Prefs.pasteKey == .paste }

    func track(_ app: NSRunningApplication) {
        if app.bundleIdentifier != Bundle.main.bundleIdentifier { lastOtherApp = app }
    }

    @objc func frontAppChanged(_ n: Notification) {
        if let app = n.userInfo?[NSWorkspace.applicationUserInfoKey] as? NSRunningApplication { track(app) }
        refreshHotKeys()
        guard Prefs.preview, !pasting, let front = lastOtherApp, front.isActive, let bid = front.bundleIdentifier, agentApps.contains(bid),
              !Prefs.ignored.contains(bid), !shelf.batch.isEmpty else { return }
        // A moment for the app to put its cursor back in the text box.
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.25) { [weak self] in
            guard let self, front.isActive, !self.pasting, !self.shelf.batch.isEmpty else { return }
            self.showPreview(seconds: 3.5)
        }
    }

    // MARK: Paste

    /// `asked`: the menu says plainly that it pastes the last batch again, so it isn't questioned.
    func pasteBatch(asked: Bool = false) {
        guard !pasting else { return }
        poll()  // pick up a shot copied just before the shortcut
        heldPolls = 3  // no preview while the keys of this press are still down
        shelf.expire()
        guard let app = NSWorkspace.shared.frontmostApplication, let bid = app.bundleIdentifier else { return }
        if bid == Bundle.main.bundleIdentifier {  // pressed on the shelf itself
            guard !shelf.next.shots.isEmpty else { return }
            popup.show(PopupContent(title: "\(plural(shelf.next.shots.count)) ready", detail: "Click into your chat first, then press it there.",
                                    keys: Prefs.pasteKey.text), at: .pointer, seconds: 5)
            return
        }
        if !asked, finderWants(bid) { return }  // files were copied a moment ago: not a paste for us
        guard !shelf.next.shots.isEmpty else {
            showNoShots(at: .typing(app))
            return
        }
        if !asked, shelf.isRepeat(in: bid) {
            guard let r = repeatAsked, r.app == bid, Date().timeIntervalSince(r.at) < 7 else {
                repeatAsked = (bid, Date())
                let n = shelf.next.shots.count, name = app.localizedName ?? "this app"
                popup.show(PopupContent(title: n == 1 ? "This shot is already in \(name)" : "These \(n) shots are already in \(name)",
                                        detail: "We stopped a duplicate paste.", keys: Prefs.pasteKey.text, after: "to paste \(n == 1 ? "it" : "them") again"),
                           at: .typing(app), seconds: 6)
                return
            }
        }
        repeatAsked = nil

        let pb = NSPasteboard.general
        let allowed = PastePermission.covers(bid)
        // A paste right after another: the clipboard to go back to is still the first one's.
        let pending = restoreWork != nil && pb.changeCount == batchCount ? before : nil
        restoreWork?.cancel(); restoreWork = nil
        before = allowed ? pending ?? ClipboardCopy(pb) : nil
        let (shots, again) = shelf.takeBatch(for: bid)
        showCount()
        putOnClipboard(shots)
        let what = plural(shots.count)

        guard allowed else {
            shelf.forgetWhere()
            popup.show(PopupContent(title: "\(what) ready", detail: "Allow NinjaClipy once and next time it pastes for you.", keys: "⌘V", after: "to paste",
                                    action: "Show Me Where"), at: .pointer, seconds: 8, action: { [weak self] in self?.guide.start() })
            return
        }
        pasting = true
        Task { @MainActor in
            defer { pasting = false }
            popup.hideNow()
            if PastePermission.forEverything {
                // Let go of the shortcut's keys first so the app sees a plain ⌘V.
                var waited = 0
                while !NSEvent.modifierFlags.intersection([.option, .control, .shift, .command]).isEmpty, waited < 100 {
                    try? await Task.sleep(nanoseconds: 20_000_000); waited += 1
                }
            }
            // One paste for all of them, or one each where the app would keep only the first.
            let rounds = oneAtATime.contains(bid) ? shots.map { [$0] } : [shots]
            var done = 0
            for (i, round) in rounds.enumerated() {
                if i > 0 {
                    try? await Task.sleep(nanoseconds: 450_000_000)  // time to read the last one
                    guard pb.changeCount == batchCount else { break }  // something else was copied: it isn't ours to replace
                }
                if rounds.count > 1 { putOnClipboard(round) }
                guard pressPaste(in: app) else { break }
                done += round.count
            }
            guard done > 0 else {  // the batch stays on the clipboard, so nothing is lost
                before = nil
                if rounds.count > 1, pb.changeCount == batchCount { putOnClipboard(shots) }
                shelf.forgetWhere()
                popup.show(PopupContent(title: "\(what) ready", keys: "⌘V", after: "to paste"), at: .pointer, seconds: 5)
                return
            }
            if done < shots.count {
                if !again { shelf.giveBack(shots.dropFirst(done).map(\.id)) }  // old shots don't become new ones
                showCount()
                popup.show(PopupContent(title: "Pasted \(done) of \(shots.count)", detail: again ? nil : "The rest are still ready.", keys: Prefs.pasteKey.text,
                                        after: again ? "to paste them all again" : "to carry on"), at: .pointer, seconds: 6)
            } else {
                popup.show(PopupContent(title: "Pasted \(what)"), at: .typing(app), seconds: 1.6)
            }
            putClipboardBack(after: 2)
        }
    }

    func putOnClipboard(_ shots: [Shot]) {
        let pb = NSPasteboard.general
        pb.clearContents()
        pb.writeObjects(shots.map { shelf.url($0) as NSURL })
        lastCount = pb.changeCount
        batchCount = lastCount
    }

    /// False if it couldn't, or you've moved to another app.
    func pressPaste(in app: NSRunningApplication) -> Bool {
        guard NSWorkspace.shared.frontmostApplication?.processIdentifier == app.processIdentifier else { return false }
        guard PastePermission.forEverything else { return pressPasteMenu(pid: app.processIdentifier) }
        postCmdV()
        return true
    }

    /// The app reads the clipboard as it pastes; a moment later, what you had copied goes back,
    /// so ⌘V stays yours. Skipped if anything else was copied meanwhile.
    func putClipboardBack(after seconds: Double) {
        let work = DispatchWorkItem { [weak self] in
            guard let self else { return }
            self.restoreWork = nil
            let pb = NSPasteboard.general
            guard let before = self.before, pb.changeCount == self.batchCount else { self.before = nil; return }
            before.restore(to: pb)
            self.before = nil
            self.lastCount = pb.changeCount
        }
        restoreWork = work
        DispatchQueue.main.asyncAfter(deadline: .now() + seconds, execute: work)
    }

    // MARK: Menu

    func menuNeedsUpdate(_ menu: NSMenu) {
        shelf.expire()
        menu.removeAllItems()
        showCount()
        let (next, again) = shelf.next
        let into = lastOtherApp?.localizedName.map { " into \($0)" } ?? ""
        if next.isEmpty {
            let none = NSMenuItem(title: shelf.shots.isEmpty ? "No shots yet" : "Nothing picked", action: nil, keyEquivalent: "")
            none.isEnabled = false
            menu.addItem(none)
        } else {
            let shots = next.count == 1 ? "1 Shot" : "\(next.count) Shots"
            let paste = add(menu, "Paste \(shots)\(again ? " Again" : "")\(into)", #selector(pasteFromMenu))
            let k = Prefs.pasteKey
            if k.key.count == 1 { paste.keyEquivalent = k.key.lowercased(); paste.keyEquivalentModifierMask = k.flags }
        }
        let open = add(menu, "Show Shelf" + (shelf.shots.isEmpty ? "" : " (\(shelf.shots.count))"), #selector(showShelf))
        if let k = Prefs.shelfKey, k.key.count == 1 { open.keyEquivalent = k.key.lowercased(); open.keyEquivalentModifierMask = k.flags }
        if !failedKeys.isEmpty {
            let w = NSMenuItem(title: "⚠︎ \(failedKeys.joined(separator: ", ")) taken by another app", action: nil, keyEquivalent: "")
            w.isEnabled = false
            menu.addItem(w)
        }
        menu.addItem(.separator())
        if !PastePermission.any { add(menu, "Finish Setup…", #selector(showWelcome)) }
        if let v = updates.ready { add(menu, "Install NinjaClipy \(v)…", #selector(checkForUpdates)) }
        add(menu, "Settings…", #selector(showSettings))
        add(menu, "Check for Updates…", #selector(checkForUpdates))
        menu.addItem(NSMenuItem(title: "Quit NinjaClipy", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q"))
    }

    @discardableResult
    func add(_ menu: NSMenu, _ title: String, _ action: Selector) -> NSMenuItem {
        let item = NSMenuItem(title: title, action: action, keyEquivalent: "")
        item.target = self
        menu.addItem(item)
        return item
    }

    @objc func pasteFromMenu() {
        // From the shelf or Settings, NinjaClipy itself is in front.
        if NSApp.isActive { lastOtherApp?.activate(options: [.activateIgnoringOtherApps]) }
        // The menu took focus from the target app; give it a moment to come back first.
        DispatchQueue.main.asyncAfter(deadline: .now() + (NSApp.isActive ? 0.5 : 0.2)) { self.pasteBatch(asked: true) }
    }

    @objc func checkForUpdates() { updates.check() }

    @objc func showWelcome() { welcome.show() }

    @objc func showSettings() { settings.show(self) }

    func setLogin(_ on: Bool) {
        do { if on { try SMAppService.mainApp.register() } else { try SMAppService.mainApp.unregister() } } catch { NSSound.beep() }
    }

    @objc func showShelf() { shelf.expire(); shelfWindow.show(self) }

    func toggleShelf() { if shelfWindow.isOpen, NSApp.isActive { shelfWindow.close() } else { showShelf() } }
}

