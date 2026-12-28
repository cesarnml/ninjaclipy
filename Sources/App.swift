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
    let main = MainWindow()
    let viewer = Viewer()
    var statusItem: NSStatusItem!
    var timers: [Timer] = []
    var activity: NSObjectProtocol?
    var hotKeys: [EventHotKeyRef?] = []
    var popupKeys: [UInt32: EventHotKeyRef] = [:]        // Esc and the arrows, while the pointer is on a popup
    var opened: [(url: URL, from: String?)] = []         // links that came in before we were ready
    /// macOS lets it press Paste. Without that everything else works, and the paste shortcut shows the bundle to drag.
    var canPaste = false
    var polls = 0
    var halfCount = -1, halfPolls = 0   // a copy that was still being made when we looked
    var copied: String?              // the shot that's on the clipboard as it was copied
    var failedKeys: [String] = []
    var lastCount = 0
    var lastOtherApp: NSRunningApplication?   // where a paste goes
    var frontApp: String?                     // where a copy comes from: NinjaClipy counts, a launcher doesn't
    var pasting = false
    var presses = 0                  // a later press takes over from one that's still waiting for macOS's question
    var clipHasFiles = false         // Finder's own ⌥⌘V (Move Item Here) is meant when files were copied last
    /// A second press within a few seconds means it. `app`: nil for any. `twin`: it was the newest shot that was asked about.
    var repeatAsked: (app: String?, at: Date, twin: Bool)?
    var asking: Bool { repeatAsked.map { Date().timeIntervalSince($0.at) < 7 } == true }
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
        NSApp.mainMenu = mainMenu()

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
        canPaste = PastePermission.ready
        if !canPaste { Prefs.choseApps = false; Prefs.asks = [] }
        settlePermission()
        refreshHotKeys()
        NotificationCenter.default.addObserver(forName: NSWindow.willCloseNotification, object: nil, queue: .main) { _ in Stage.settle() }
        if !Prefs.onboarded { welcome.show() }
        popup.wantsKeys = { [weak self] in self?.takeKeys(esc: $0, arrows: $1) }
        updates.onFound = { [weak self] v in
            guard Prefs.popups else { return }  // the menu says so too
            self?.popup.show(PopupContent(title: "NinjaClipy \(v) is ready", detail: "Install it from the menu bar."), at: .pointer, seconds: 4)
        }
        updates.start()
        guide.onDone = { [weak self] in
            self?.checkPermission()
            if self?.welcome.isOpen == true { self?.welcome.show(); return }
            self?.popup.show(PopupContent(title: "All set", keys: Prefs.pasteKey.text, after: "pastes your bundle"), at: .pointer, seconds: 5)
        }
        opened.forEach { run($0.url, from: $0.from) }
        opened = []
    }

    func applicationWillTerminate(_ note: Notification) { shelf?.finishDrawings(); shelf?.forgetDropped() }

    // MARK: The permission to paste

    func checkPermission() {
        let now = PastePermission.ready
        guard now != canPaste else { return }
        canPaste = now
        if !now { Prefs.choseApps = false; Prefs.asks = [] }
        settlePermission()
    }

    private func settlePermission() {
        main.model.refresh()  // the shelf says what the shortcut does
        if canPaste { Prefs.wasAllowed = true; return }
        // Taking it off the list to add it again is part of allowing it, not news.
        guard Prefs.wasAllowed, !guide.running else { return }
        Prefs.wasAllowed = false  // said once
        popup.show(PopupContent(title: "NinjaClipy lost its permission to paste", detail: "You can still drag your screenshots in. To paste them again, fix the permission.", action: "Fix Permission"),
                   at: .pointer, seconds: 12, action: { [weak self] in self?.guide.start() })
    }

    /// The bundle, to drag in by hand: for when macOS doesn't let us paste, here or anywhere. It stays until it's dragged or closed.
    /// The clipboard is left alone, so ⌘V still pastes what was copied last.
    func showToDrag(_ app: NSRunningApplication, start: Int = 0) {
        let (shots, again) = shelf.next
        repeatAsked = nil
        show(shots, start: start, at: .typing(app), seconds: nil, note: again ? PopupContent.alreadyPasted(shots.count) : PopupContent.dragHint(shots.count),
             // What was pasted already isn't in the bundle, so there's nothing to leave out of it.
             prunable: !again, keys: nil)
    }

    // MARK: Links

    func application(_ a: NSApplication, open urls: [URL]) {
        let from = Launcher.sender()
        if statusItem == nil { opened += urls.map { ($0, from) } } else { urls.forEach { run($0, from: from) } }
    }

    /// `from`: the launcher it was picked in, if it was.
    func run(_ u: URL, from: String?) {
        let command = Command(u)
        if from == Launcher.raycast, let c = command { Prefs.raycastSeen.insert(c.rawValue) }
        switch command {
        case .paste: if from != nil { pasteFromLauncher() }  // never because a web page asked
        case .shelf: showShelf()
        case .settings: showSettings()
        case .zoom: zoomNewest()
        case .clearBundle: clearBundle()  // whoever asked: the shots stay on the shelf
        case .clear:
            shelf.expire()
            if shelf.shots.isEmpty { popup.show(PopupContent(title: "The shelf is already empty"), at: .pointer, seconds: 2.5); return }
            showShelf()
            DispatchQueue.main.async { self.main.model.confirming = true }  // it slides out of the window, which has to be up
        case nil: break
        }
    }

    /// The newest shot in NinjaClipy Zoom. The arrows go through the bundle if it's in there, otherwise through everything.
    func zoomNewest() {
        poll()
        shelf.expire()
        guard shelf.shots.last != nil else { showNoShots(at: .pointer); return }
        popup.hideNow()
        stepBack()
        // A launcher gives the keyboard back to the app you were in as it closes. Zoom has to come after that to have it.
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.25) { [self] in
            guard let s = shelf.shots.last else { return }
            viewer.show(flipThrough(s.id, showing: shelf.shots.map(\.id), picked: Set(shelf.bundle)), at: s.id, app: self)
        }
    }

    /// Opening a link can bring NinjaClipy to the front with no window to show for it. The app you were in goes back there.
    func stepBack() {
        if NSApp.isActive, !NSApp.windows.contains(where: { $0.isVisible && $0.canBecomeMain }) { lastOtherApp?.activate(options: [.activateIgnoringOtherApps]) }
    }

    /// Lets go of what the next paste holds. The shots stay on the shelf.
    func clearBundle() {
        guard !pasting else { return }
        poll()  // a shot copied just before is part of it
        viewer.close()
        stepBack()
        let n = shelf.batch.count
        repeatAsked = nil
        shelf.clearBundle()
        showCount()
        popup.show(n == 0 ? PopupContent(title: "Your bundle is already empty")
                          : PopupContent(title: "Bundle cleared", detail: n == 1 ? "The shot is still on your shelf." : "The \(n) shots are still on your shelf."), at: .pointer, seconds: 2.5)
    }

    /// As if you'd pressed the shortcut where you were typing: the launcher has to be out of the way first.
    func pasteFromLauncher() {
        let target = lastOtherApp
        Task { @MainActor in
            for i in 0..<40 {
                try? await Task.sleep(nanoseconds: 50_000_000)
                let front = NSWorkspace.shared.frontmostApplication
                if i > 2, front?.processIdentifier == target?.processIdentifier { break }
                if i == 3, NSApp.isActive || front?.bundleIdentifier.map(Launcher.known.contains) == true { target?.activate(options: [.activateIgnoringOtherApps]) }
            }
            try? await Task.sleep(nanoseconds: 100_000_000)  // and the text box to have the keyboard back
            guard NSWorkspace.shared.frontmostApplication?.processIdentifier == target?.processIdentifier else { return }
            pasteBatch()
        }
    }

    /// The Dock icon was clicked.
    func applicationShouldHandleReopen(_ a: NSApplication, hasVisibleWindows: Bool) -> Bool {
        if !hasVisibleWindows, !main.unminimize() { showShelf() }
        return true
    }

    // MARK: Clipboard

    func poll() {
        // Asking macOS is cheap but not free: every five seconds. The guide looks more often while it's up.
        polls += 1
        if polls % 17 == 0 { checkPermission() }
        checkHeldKeys()
        let pb = NSPasteboard.general
        let count = pb.changeCount
        guard count != lastCount else { return }
        // A copy empties the clipboard first and fills it a moment later. Caught in between, look again before deciding.
        if count != halfCount { halfCount = count; halfPolls = 0 }
        func half() -> Bool { halfPolls += 1; return halfPolls <= 10 }
        let items = pb.pasteboardItems ?? []
        if items.allSatisfy({ $0.types.isEmpty }), half() { return }
        if shotType(for: items.flatMap { $0.types.map(\.rawValue) }) != nil,
           !items.contains(where: { i in shotType(for: i.types.map(\.rawValue)).map { i.data(forType: NSPasteboard.PasteboardType($0)) != nil } == true }), half() { return }
        lastCount = count
        let files = pb.types?.contains(.fileURL) ?? false
        if files != clipHasFiles { clipHasFiles = files; refreshHotKeys() }
        guard shotType(for: items.flatMap { $0.types.map(\.rawValue) }) != nil else { shelf.forgetLast(); copied = nil; return }
        var added: Shot?
        for item in items {
            guard let t = shotType(for: item.types.map(\.rawValue)),
                  let d = item.data(forType: NSPasteboard.PasteboardType(t)),
                  let png = pngData(d, type: t) else { continue }
            if let s = shelf.add(png, from: frontApp) { added = s }
        }
        copied = added?.id ?? copied
        if let s = added { repeatAsked = nil; showCount(); if Prefs.popups || welcome.isOpen || popup.staying { showNewShot(s) } }
    }

    func showNewShot(_ s: Shot) {
        let shots = shelf.batch
        let at = shots.firstIndex(of: s) ?? shots.count - 1
        // It joins the ones waiting to be dragged.
        if popup.staying, let app = lastOtherApp { showToDrag(app, start: at) } else { show(shots, start: at, at: .pointer, seconds: 3) }
    }

    /// Shots to look through: arrows, leaving one out, a click for the large view, or dragging them all somewhere.
    private func show(_ shots: [Shot], start: Int, at spot: Spot, seconds: Double?, note: String? = nil, prunable: Bool = true, keys: String? = Prefs.pasteKey.text) {
        let ids = Dictionary(shots.map { (shelf.url($0), $0.id) }) { a, _ in a }
        popup.show(PopupContent(shots: shots.map(shelf.url), start: start, prunable: prunable, note: note, keys: keys),
                   at: spot, seconds: seconds,
                   onOpen: { [weak self] u in
                       guard let self, let id = ids[u] else { return }
                       self.viewer.show(shots.map(\.id), at: id, app: self)
                   },
                   onToggle: { [weak self] u in
                       guard let self, let id = ids[u], self.shelf.shots.contains(where: { $0.id == id }) else { return }
                       self.shelf.toggle(id)
                       self.showCount()
                   },
                   onDragged: { [weak self] in self?.bundleDragged() })
    }

    /// What popups look like now, after changing how they look.
    func showSample() {
        let u = shelf.shots.last.map(shelf.url) ?? Bundle.main.url(forResource: "Ninja@2x", withExtension: "png")
        popup.show(PopupContent(shots: u.map { [$0] } ?? [], title: "Popups look like this", keys: Prefs.pasteKey.text), at: .pointer, seconds: 2.5)
    }

    func showNoShots(at spot: Spot) {
        if !shelf.shots.isEmpty {
            popup.show(PopupContent(title: "Nothing picked", detail: "Copy a screenshot, or pick some on the shelf.", keys: Prefs.shelfKey?.text,
                                    after: "opens it"), at: spot, seconds: 5)
            return
        }
        let mac = MacKeys.current()
        popup.show(PopupContent(title: "No shots yet", detail: "Copy a screenshot first.", keys: mac.screen ?? mac.selection,
                                after: mac.screen != nil ? "copies the whole screen" : "copies a selection"), at: spot, seconds: 5)
    }

    /// The bundle was dropped somewhere by hand: as good as pasted, but where isn't known.
    func bundleDragged() { if !shelf.batch.isEmpty { _ = shelf.takeBatch(); showCount() } }

    /// How many shots the next paste holds, beside the menu-bar icon.
    func showCount() {
        let n = shelf.batch.count
        statusItem.button?.title = n > 0 ? "\(n)" : ""
        if popup.staying, popup.shows(gone: { !FileManager.default.fileExists(atPath: $0.path) }) { popup.hideNow() }  // deleted meanwhile
        main.model.refresh()
    }

    // MARK: Preview

    /// Shows the bundle.
    func showPreview(seconds: Double) {
        guard let app = lastOtherApp else { return }
        let shots = shelf.batch
        guard !shots.isEmpty else { showNoShots(at: .typing(app)); return }
        show(shots, start: 0, at: .typing(app), seconds: seconds)
    }

    /// Holding the peek keys alone for about half a second shows the bundle, for as long as they're held.
    /// Part of the clipboard poll, so it costs nothing extra.
    func checkHeldKeys() {
        let keys = Prefs.peekKeys
        let held = KeyCombo.text(keys).count > 1 && NSEvent.modifierFlags.intersection([.option, .command, .shift, .control]) == keys
        heldPolls = held ? heldPolls + 1 : 0
        popup.held = held
        // Not over the question about pasting again: the keys are on their way to the second press.
        if heldPolls == 2, !pasting, !asking, !popup.staying, !NSApp.isActive, !viewer.isOpen, !hotKeys.isEmpty { showPreview(seconds: 2) }
    }

    // MARK: Hotkeys

    func installHotKeyHandler() {
        var spec = EventTypeSpec(eventClass: OSType(kEventClassKeyboard), eventKind: UInt32(kEventHotKeyPressed))
        InstallEventHandler(GetApplicationEventTarget(), { _, event, _ in
            var hk = EventHotKeyID()
            GetEventParameter(event, EventParamName(kEventParamDirectObject), EventParamType(typeEventHotKeyID),
                              nil, MemoryLayout<EventHotKeyID>.size, nil, &hk)
            let id = hk.id
            DispatchQueue.main.async {
                switch id {
                case 2: delegateRef?.toggleShelf()
                case 3: delegateRef?.popup.hideNow()
                case 4: delegateRef?.popup.go(-1)
                case 5: delegateRef?.popup.go(1)
                default: delegateRef?.pasteBatch()
                }
            }
            return noErr
        }, 1, &spec, nil, nil)
    }

    /// Esc closes the popup under your pointer and the arrows flip through it. They're the app's own again right after.
    func takeKeys(esc: Bool, arrows: Bool) {
        for (id, key, on) in [(3, kVK_Escape, esc), (4, kVK_LeftArrow, arrows), (5, kVK_RightArrow, arrows)] as [(UInt32, Int, Bool)] {
            if on, popupKeys[id] == nil {
                var ref: EventHotKeyRef?
                RegisterEventHotKey(UInt32(key), 0, EventHotKeyID(signature: OSType(0x4E434C50), id: id), GetApplicationEventTarget(), 0, &ref)
                popupKeys[id] = ref
            } else if !on, let k = popupKeys.removeValue(forKey: id) { UnregisterEventHotKey(k) }
        }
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
        guard let b = app.bundleIdentifier, !Launcher.known.contains(b) else { return }
        frontApp = b
        if b != Bundle.main.bundleIdentifier { lastOtherApp = app }
    }

    @objc func frontAppChanged(_ n: Notification) {
        if let app = n.userInfo?[NSWorkspace.applicationUserInfoKey] as? NSRunningApplication { track(app) }
        refreshHotKeys()
        // On the shelf you pick what goes in, so a popup with the old picks would be wrong.
        DispatchQueue.main.async { [self] in if popup.staying, main.showsShelf { popup.hideNow() } }
    }

    // MARK: Paste

    /// `asked`: the menu says plainly that it pastes the last batch again, so it isn't questioned.
    func pasteBatch(asked: Bool = false, tries: Int = 0) {
        guard !pasting else { return }
        viewer.close()  // it has the keyboard; the paste belongs to the app underneath
        poll()  // pick up a shot copied just before the shortcut
        if NSPasteboard.general.changeCount != lastCount, tries < 11 {  // it's still being copied
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.1) { self.pasteBatch(asked: asked, tries: tries + 1) }
            return
        }
        shelf.finishDrawings()
        heldPolls = 3  // no preview while the keys of this press are still down
        shelf.expire()
        guard let app = NSWorkspace.shared.frontmostApplication, let bid = app.bundleIdentifier, bid != PastePermission.asker else { return }
        presses += 1
        if bid == Bundle.main.bundleIdentifier {  // pressed on the shelf itself
            guard !shelf.batch.isEmpty else {
                if !shelf.shots.isEmpty { popup.show(PopupContent(title: "Nothing picked", detail: "Click the shots you want to paste first."), at: .pointer, seconds: 3) }
                return
            }
            popup.show(PopupContent(title: "\(plural(shelf.batch.count)) ready", detail: "Click into your chat first, then press it there.",
                                    keys: Prefs.pasteKey.text), at: .pointer, seconds: 5)
            return
        }
        if !asked, finderWants(bid) { return }  // files were copied a moment ago: not a paste for us
        guard !shelf.next.shots.isEmpty else {
            showNoShots(at: .typing(app))
            return
        }
        guard PastePermission.covers(bid) else { askFirst(app, bid, asked: asked); return }
        pasting = true
        let lean = !Prefs.fullSize ? shelf.next.shots.map(shelf.url) : []
        Task { @MainActor in
            let pid = app.processIdentifier
            // The half-size copies are made while the prompt is being read.
            async let made: Void = Lean.make(lean)
            let attached = asked ? nil : await Task.detached(operation: { Prompt.attached(pid: pid, bid: bid) }).value
            await made
            pasting = false
            if asked {  // the menu said how many
                let shots = shelf.next.shots
                if !shots.isEmpty, NSWorkspace.shared.frontmostApplication?.processIdentifier == pid { paste(shots, into: app, bid) }
                return
            }
            let sure = asking && (repeatAsked?.app ?? bid) == bid
            let sureOfTwin = sure && repeatAsked?.twin == true
            repeatAsked = nil
            let (shots, again) = shelf.next
            guard !shots.isEmpty, NSWorkspace.shared.frontmostApplication?.processIdentifier == pid else { return }
            guard let attached else {
                if again, !sure { askAgain(shots.count, app, bid) } else { paste(shots, into: app, bid) }
                return
            }
            let (which, twin) = Prompt.missing(shots.map(\.file), attached: attached, newestCopied: !sureOfTwin && copied != nil && copied == shots.last?.id && shots.last?.hasDrawing != true)
            let there = shots.count - which.count - (twin ? 1 : 0)
            if again, !sure, !which.isEmpty { askAgain(shots.count, app, bid); return }
            if twin { repeatAsked = (bid, Date(), true) }
            guard !which.isEmpty else {
                _ = shelf.takeBatch(for: bid)  // they're in: the next copy starts afresh
                showCount()
                popup.show(twin ? PopupContent(title: "Your latest shot looks like it's already there", keys: Prefs.pasteKey.text, after: "again to add it", shake: true)
                                : PopupContent(title: "Already in your prompt", shake: true), at: .typing(app), seconds: twin ? 6 : 2)
                return
            }
            paste(which.map { shots[$0] }, into: app, bid, there: there, twin: twin)
        }
    }

    /// Not allowed in this app right now. If it's on Ask First, macOS asks you, and the paste goes on once you allow it.
    /// Otherwise, or after Not Now, there's the bundle to drag.
    func askFirst(_ app: NSRunningApplication, _ bid: String, asked: Bool) {
        // Nothing says which apps are on Ask First until macOS has asked once. Until then don't keep anyone waiting for a question that may not come.
        let known = Prefs.asks.contains(bid)
        if !known { showToDrag(app) }
        let up = PastePermission.questionUp  // from an earlier press: it's asked already
        if up, !known { return }
        let press = presses
        let front = { NSWorkspace.shared.frontmostApplication }
        pasting = true
        Task { @MainActor in
            var asking = true
            defer { if asking { pasting = false } }
            let pid = app.processIdentifier
            if !up { await Task.detached { PastePermission.knock(pid: pid) }.value }
            func wait(_ seconds: Double, until done: () -> Bool) async {
                let start = Date()
                while !done(), Date().timeIntervalSince(start) < seconds { try? await Task.sleep(nanoseconds: 100_000_000) }
            }
            await wait(1.5) { PastePermission.questionUp || PastePermission.covers(bid) }
            guard PastePermission.questionUp || PastePermission.covers(bid) else {
                if known { Prefs.asks.remove(bid); if front()?.processIdentifier == pid { showToDrag(app) } }
                return
            }
            Prefs.asks.insert(bid)
            Prefs.choseApps = true
            checkPermission()
            popup.hideNow()  // one question at a time
            asking = false
            pasting = false  // it can stay up for long, and pasting elsewhere goes on
            await wait(300) { !PastePermission.questionUp || presses != press }
            // Allowing it shows a moment after the click.
            await wait(1) { PastePermission.covers(bid) }
            guard presses == press, !pasting else { return }
            // Gone somewhere else meanwhile: it isn't wanted there.
            if let f = front(), f.processIdentifier != pid, f.activationPolicy == .regular { return }
            guard PastePermission.covers(bid) else { showToDrag(app); return }
            app.activate(options: [.activateIgnoringOtherApps])
            await wait(1) { front()?.processIdentifier == pid }
            guard front()?.processIdentifier == pid else { return }
            guard presses == press, !pasting else { return }
            pasteBatch(asked: asked)
        }
    }

    /// Nothing new since the last paste. A slip more often than a wish, so it takes a second press.
    func askAgain(_ n: Int, _ app: NSRunningApplication, _ bid: String) {
        repeatAsked = (bid, Date(), false)
        popup.show(.again(n, keys: Prefs.pasteKey.text), at: .typing(app), seconds: 6)
    }

    /// Pastes `shots`, all of the bundle or what's missing of it. `there`: how many were in the prompt already.
    /// `twin`: the newest was left out, since it looks like it's there too.
    func paste(_ shots: [Shot], into app: NSRunningApplication, _ bid: String, there: Int = 0, twin: Bool = false) {
        let pb = NSPasteboard.general
        // A paste right after another: the clipboard to go back to is still the first one's.
        let pending = restoreWork != nil && pb.changeCount == batchCount ? before : nil
        restoreWork?.cancel(); restoreWork = nil
        before = pending ?? ClipboardCopy(pb)
        let again = shelf.takeBatch(for: bid).again
        showCount()
        putOnClipboard(shots)
        let what = plural(shots.count)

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
            guard done > 0 else {  // as if it hadn't been pressed
                if again { repeatAsked = (nil, Date(), false) } else { shelf.giveBack(shots.map(\.id)) }
                showCount()
                putClipboardBack(after: 0)
                if !PastePermission.forEverything, NSWorkspace.shared.frontmostApplication?.processIdentifier == app.processIdentifier {
                    // Let into just this app, it can only choose Paste from the menu, and there isn't one here.
                    showToDrag(app)
                    return
                }
                popup.show(PopupContent(title: "That didn't go in", detail: "Click where you want \(shots.count == 1 ? "it" : "them") first.", keys: Prefs.pasteKey.text, after: "to try again", shake: true), at: .pointer, seconds: 5)
                return
            }
            if done < shots.count {
                // Old shots don't become new ones.
                if again { repeatAsked = (nil, Date(), false) } else { shelf.giveBack(shots.dropFirst(done).map(\.id)) }
                showCount()
                popup.show(PopupContent(title: "Pasted \(done) of \(shots.count)", detail: again ? nil : "The rest are still ready.", keys: Prefs.pasteKey.text,
                                        after: again ? "to paste them all again" : "to carry on"), at: .pointer, seconds: 6)
            } else if twin {
                repeatAsked = (bid, Date(), true)
                popup.show(PopupContent(title: "Added \(done)", detail: "Your latest shot looks like it's already there.", keys: Prefs.pasteKey.text, after: "again to add it"),
                           at: .typing(app), seconds: 6)
            } else if Prefs.popups {
                popup.show(there == 0 ? PopupContent(title: "Pasted \(what)")
                                      : PopupContent(title: "Added \(done)", detail: there == 1 ? "The other one was already there." : "The other \(there) were already there."),
                           at: .typing(app), seconds: there == 0 ? 1.6 : 2.5)
            }
            putClipboardBack(after: 2)
        }
    }

    func putOnClipboard(_ shots: [Shot]) {
        let pb = NSPasteboard.general
        pb.clearContents()
        pb.writeObjects(shots.map { (Prefs.fullSize ? shelf.url($0) : Lean.url(shelf.url($0))) as NSURL })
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

    /// What you do on top, the rest under one line. Updates and problems only turn up when there are any.
    func menuNeedsUpdate(_ menu: NSMenu) {
        shelf.expire()
        checkPermission()
        showCount()
        fill(menu)
    }

    func fill(_ menu: NSMenu) {
        menu.removeAllItems()
        func plain(_ title: String) {
            let i = NSMenuItem(title: title, action: nil, keyEquivalent: "")
            i.isEnabled = false
            menu.addItem(i)
        }
        let (next, again) = shelf.next
        let into = lastOtherApp?.localizedName.map { " into \($0)" } ?? ""
        let pastes = canPaste && lastOtherApp?.bundleIdentifier.map(PastePermission.reaches) != false
        if next.isEmpty { plain(shelf.shots.isEmpty ? "No shots yet" : "Nothing picked") } else {
            let shots = next.count == 1 ? "1 Shot" : "\(next.count) Shots"
            let paste = add(menu, pastes ? "Paste \(shots)\(again ? " Again" : "")\(into)" : "Show \(shots) to Drag", #selector(pasteFromMenu))
            let k = Prefs.pasteKey
            if k.key.count == 1 { paste.keyEquivalent = k.key.lowercased(); paste.keyEquivalentModifierMask = k.flags }
        }
        let open = add(menu, "Show Shelf" + (shelf.shots.isEmpty ? "" : " (\(shelf.shots.count))"), #selector(showShelf))
        if let k = Prefs.shelfKey, k.key.count == 1 { open.keyEquivalent = k.key.lowercased(); open.keyEquivalentModifierMask = k.flags }
        if !failedKeys.isEmpty { plain("⚠︎ \(failedKeys.joined(separator: ", ")) taken by another app") }
        menu.addItem(.separator())
        if let v = updates.ready { add(menu, "Install NinjaClipy \(v)…", #selector(checkForUpdates)) }
        add(menu, "Settings…", #selector(showSettings))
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

    @objc func showSettings() { main.show(.settings, self) }

    @objc func showAbout() { main.show(.about, self) }

    /// In the menu bar while our window is in front.
    func mainMenu() -> NSMenu {
        let bar = NSMenu()
        func sub(_ title: String) -> NSMenu {
            let item = NSMenuItem(), menu = NSMenu(title: title)
            item.submenu = menu
            bar.addItem(item)
            return menu
        }
        let a = sub("NinjaClipy")
        add(a, "About NinjaClipy", #selector(showAbout))
        add(a, "Check for Updates…", #selector(checkForUpdates))
        a.addItem(.separator())
        add(a, "Settings…", #selector(showSettings)).keyEquivalent = ","
        a.addItem(.separator())
        a.addItem(NSMenuItem(title: "Hide NinjaClipy", action: #selector(NSApplication.hide(_:)), keyEquivalent: "h"))
        a.addItem(NSMenuItem(title: "Quit NinjaClipy", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q"))
        let w = sub("Window")
        for (title, action, key) in [("Shelf", #selector(showShelf), "1"), ("Settings", #selector(showSettings), "2"), ("About", #selector(showAbout), "3")] {
            add(w, title, action).keyEquivalent = key
        }
        w.addItem(.separator())
        w.addItem(NSMenuItem(title: "Minimize", action: #selector(NSWindow.performMiniaturize(_:)), keyEquivalent: "m"))
        w.addItem(NSMenuItem(title: "Close", action: #selector(NSWindow.performClose(_:)), keyEquivalent: "w"))
        return bar
    }

    func setLogin(_ on: Bool) {
        do { if on { try SMAppService.mainApp.register() } else { try SMAppService.mainApp.unregister() } } catch { NSSound.beep() }
    }

    @objc func showShelf() { if popup.staying { popup.hideNow() }; shelf.expire(); main.show(.shelf, self) }

    func toggleShelf() { if main.showsShelf { main.close() } else { showShelf() } }
}

