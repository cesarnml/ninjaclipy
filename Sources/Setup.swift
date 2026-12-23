import AppKit
import ServiceManagement
import SwiftUI

// MARK: - The buttons to press in System Settings, drawn

/// Where you are in System Settings. Its dialogs are windows of their own, so their size alone says which one is up.
enum SetupPage: String, CaseIterable {
    case plus, thisOne, locks, wrongDoor, remove   // macOS 27.3 and later
    case flip                                      // before that, a plain switch

    /// Pure. `sheet`: the dialog's size, nil when there's none. `partly`: allowed for some apps only.
    static func now(sheet: CGSize?, was: SetupPage, partly: Bool) -> SetupPage {
        guard was != .flip else { return .flip }
        guard let s = sheet else { return partly || was == .wrongDoor || was == .remove ? .remove : .plus }
        return s.width < 500 ? .wrongDoor : s.height > 600 ? .locks : .thisOne
    }

    var title: String {
        switch self {
        case .plus: return "Click +, then NinjaClipy"
        case .thisOne: return "This one, on the left"
        case .locks: return "Click until it looks like this"
        case .wrongDoor: return "Wrong door! Click Done"
        case .remove: return "Pick NinjaClipy, click −"
        case .flip: return "Switch on NinjaClipy"
        }
    }
    var note: String {
        switch self {
        case .plus: return "The + is under the list. Scroll down if it's hiding."
        case .thisOne: return "Not the blue one. That's for adding apps one by one."
        case .locks: return "Five OKs, then Allow. Then your finger or password."
        case .wrongDoor: return "Easy to do. We'll go back and try again."
        case .remove: return "Then click + and add NinjaClipy again."
        case .flip: return "Then your finger or password."
        }
    }
}

/// A picture of System Settings with everything grayed out but the button that matters. Also used on the website.
struct SetupPicture: View {
    let page: SetupPage
    static let size = CGSize(width: 288, height: 196)
    private let ground = Color(white: 0.15), dim = Color(white: 0.27), dimmer = Color(white: 0.21), red = Color(red: 1, green: 0.32, blue: 0.29)

    var body: some View {
        ZStack { ground; content }
            .frame(width: Self.size.width, height: Self.size.height)
            .clipShape(RoundedRectangle(cornerRadius: 10))
            .overlay(RoundedRectangle(cornerRadius: 10).strokeBorder(.white.opacity(0.12)))
            .environment(\.colorScheme, .dark).accessibilityHidden(true)
    }

    @ViewBuilder private var content: some View {
        switch page {
        case .plus:
            VStack(alignment: .leading, spacing: 0) {
                row(110); row(80)
                HStack(spacing: 10) { glyph("plus").padding(3).background(target(7)); glyph("minus").opacity(0.3); Spacer() }
                    .padding(.horizontal, 9).frame(height: 30).background(dimmer)
                VStack(alignment: .leading, spacing: 9) {
                    bar(74, 7).padding(.horizontal, 7)
                    HStack(spacing: 7) { face(16); Text("NinjaClipy").font(.system(size: 12, weight: .semibold)).foregroundStyle(.white); Spacer(minLength: 0) }
                        .padding(.horizontal, 6).frame(height: 26).background(RoundedRectangle(cornerRadius: 6).fill(Color(red: 0.2, green: 0.47, blue: 0.96)))
                }
                .padding(7).padding(.top, 4).frame(width: 142).background(RoundedRectangle(cornerRadius: 10).fill(Color(white: 0.25))).padding(.leading, 9).padding(.top, 6)
                Spacer(minLength: 0)
            }
            .overlay(alignment: .topLeading) { ninja.offset(x: 196, y: 122).scaleEffect(x: 1, y: 1) }
        case .thisOne:
            dialog(272, 164) {
                face(34); bar(130, 9); bar(200, 6); bar(180, 6)
                Spacer(minLength: 0)
                HStack(spacing: 8) {
                    button("Override System Protections", .white, dim).background(target(8))
                    Spacer(minLength: 0)
                    button("Choose Apps", .white.opacity(0.45), Color(red: 0.2, green: 0.36, blue: 0.62).opacity(0.6))
                }
            }
        case .locks:
            dialog(272, 184) {
                Image(systemName: "exclamationmark.octagon.fill").font(.system(size: 15)).foregroundStyle(red)
                VStack(spacing: 4) {
                    ForEach(0..<5, id: \.self) { i in
                        HStack(spacing: 8) {
                            Image(systemName: "lock.open.fill").font(.system(size: 10, weight: .bold)).foregroundStyle(red)
                            bar([120, 104, 128, 96, 112][i], 6)
                            Spacer(minLength: 0)
                            Text("Undo").font(.system(size: 8, weight: .medium)).foregroundStyle(.white.opacity(0.55)).padding(.horizontal, 7).frame(height: 13).background(Capsule().fill(dim))
                        }
                        .padding(.horizontal, 8).frame(height: 18).background(RoundedRectangle(cornerRadius: 5).fill(dimmer))
                    }
                }
                Spacer(minLength: 0)
                HStack { button("Allow…", red, dim).background(target(8)); Spacer() }
            }
        case .wrongDoor:
            dialog(236, 150) {
                HStack { bar(80, 9); Spacer() }
                RoundedRectangle(cornerRadius: 6).fill(dimmer).overlay(Text("No Items").font(.system(size: 11)).foregroundStyle(.white.opacity(0.5))).frame(height: 52)
                Spacer(minLength: 0)
                HStack { Spacer(); button("Done", .white, Color(red: 0.2, green: 0.47, blue: 0.96)).background(target(8)) }
            }
        case .remove:
            VStack(alignment: .leading, spacing: 0) {
                row(110); mine(selected: true); row(90)
                HStack(spacing: 10) { glyph("plus").opacity(0.3); glyph("minus").frame(height: 11).padding(3).background(target(7)); Spacer() }
                    .padding(.horizontal, 9).frame(height: 30).background(dimmer)
                Spacer(minLength: 0)
            }
        case .flip:
            VStack(alignment: .leading, spacing: 0) {
                row(110).overlay(alignment: .trailing) { knob(false).padding(.trailing, 14) }
                mine(selected: false).overlay(alignment: .trailing) { knob(true).padding(4).background(target(14)).padding(.trailing, 10) }
                row(80).overlay(alignment: .trailing) { knob(false).padding(.trailing, 14) }
                row(96).overlay(alignment: .trailing) { knob(false).padding(.trailing, 14) }
                Spacer(minLength: 0)
            }
        }
    }

    private var ninja: some View { Group { if let n = NSImage(named: "NinjaPeek") { Image(nsImage: n).resizable().scaledToFit().frame(width: 82).scaleEffect(x: -1) } } }
    private func bar(_ w: CGFloat, _ h: CGFloat) -> some View { Capsule().fill(Color(white: 0.36)).frame(width: w, height: h) }
    private func glyph(_ s: String) -> some View { Image(systemName: s).font(.system(size: 11, weight: .bold)).foregroundStyle(.white).frame(width: 12) }
    private func face(_ s: CGFloat) -> some View { Image(nsImage: NSApp.applicationIconImage).resizable().frame(width: s, height: s) }
    private func target(_ r: CGFloat) -> some View { RoundedRectangle(cornerRadius: r).strokeBorder(Look.coral, lineWidth: 2.5).padding(-4) }
    private func row(_ w: CGFloat) -> some View {
        HStack(spacing: 9) { RoundedRectangle(cornerRadius: 5).fill(Color(white: 0.32)).frame(width: 20, height: 20); bar(w, 7); Spacer() }
            .padding(.horizontal, 10).frame(height: 36).overlay(alignment: .bottom) { Rectangle().fill(.white.opacity(0.06)).frame(height: 1) }
    }
    private func mine(selected: Bool) -> some View {
        HStack(spacing: 9) { face(20); Text("NinjaClipy").font(.system(size: 12, weight: .semibold)).foregroundStyle(.white); Spacer() }
            .padding(.horizontal, 10).frame(height: 36).background(selected ? Color(red: 0.2, green: 0.47, blue: 0.96) : .clear)
    }
    private func knob(_ on: Bool) -> some View {
        Capsule().fill(on ? Color(red: 0.2, green: 0.47, blue: 0.96) : dim).frame(width: 30, height: 17)
            .overlay(alignment: on ? .trailing : .leading) { Circle().fill(.white.opacity(on ? 1 : 0.6)).padding(2) }
    }
    private func button(_ t: String, _ ink: Color, _ fill: Color) -> some View {
        Text(t).font(.system(size: 9.5, weight: .semibold)).foregroundStyle(ink).lineLimit(1).fixedSize().padding(.horizontal, 9).frame(height: 21).background(RoundedRectangle(cornerRadius: 6).fill(fill))
    }
    private func dialog<C: View>(_ w: CGFloat, _ h: CGFloat, @ViewBuilder _ c: () -> C) -> some View {
        VStack(spacing: 8, content: c).padding(12).frame(width: w, height: h).background(RoundedRectangle(cornerRadius: 12).fill(Color(white: 0.19))).overlay(RoundedRectangle(cornerRadius: 12).strokeBorder(.white.opacity(0.1)))
    }
}

// MARK: - The card beside System Settings

final class GuideModel: ObservableObject { @Published var page = SetupPage.plus }

struct GuideCard: View {
    @ObservedObject var model: GuideModel
    let close: () -> Void
    static let size = NSSize(width: 330, height: 390)

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            VStack(alignment: .leading, spacing: 4) {
                Text(model.page.title).font(.system(size: 19, weight: .heavy, design: .rounded)).lineLimit(1).minimumScaleFactor(0.8)
                Text(model.page.note).font(.system(size: 13)).foregroundStyle(.secondary).lineLimit(2).frame(height: 34, alignment: .topLeading)
            }
            SetupPicture(page: model.page)
            Text("macOS says scary things about every app in this list.").font(.system(size: 11)).foregroundStyle(.secondary)
        }
        .padding(18).padding(.top, 6)
        .frame(width: 324, height: 340, alignment: .top)
        .background(RoundedRectangle(cornerRadius: 16).fill(Look.card))
        .overlay(RoundedRectangle(cornerRadius: 16).strokeBorder(ninjaRed, lineWidth: 2))
        .padding(.top, 44)
        .overlay(alignment: .topLeading) { if let n = NSImage(named: "NinjaPeek") { Image(nsImage: n).padding(.leading, 14).accessibilityHidden(true) } }
        .overlay(alignment: .topTrailing) {
            Button(action: close) {
                Image(systemName: "xmark").font(.system(size: 10, weight: .heavy)).frame(width: 24, height: 24)
                    .background(Circle().fill(Look.key)).overlay(Circle().strokeBorder(Look.keySide)).contentShape(Circle())
            }
            .buttonStyle(.plain).help("Close").accessibilityLabel("Close").offset(x: 6, y: 35)
        }
        .frame(width: Self.size.width, height: Self.size.height, alignment: .topLeading)
        .animation(.easeOut(duration: 0.12), value: model.page)
    }
}

// MARK: - Welcome

/// The question to give your agent, for anyone who'd rather not take our word for it.
let trustQuestion = """
Read the source code of NinjaClipy, a Mac app: https://github.com/cesarnml/ninjaclipy
It asks for macOS's Accessibility permission. In plain words: what does it do with that, what does it save, what does it send anywhere, and is there anything I should worry about?
"""

final class WelcomeModel: ObservableObject {
    enum Page { case ask, shot, done }
    @Published var page = Page.ask
    @Published var tick = 0
}

/// One thing to do at a time: say OK, take a screenshot, done. Always the same size, so nothing jumps.
struct WelcomeView: View {
    @ObservedObject var model: WelcomeModel
    let allow: () -> Void
    let done: (_ login: Bool) -> Void
    @State var login: Bool
    @State private var asked = false
    static let size = NSSize(width: 460, height: 540)

    var body: some View {
        let _ = model.tick
        VStack(spacing: 0) {
            ZStack(alignment: .bottom) {
                Look.header
                if let n = NSImage(named: "Ninja") { Image(nsImage: n).resizable().scaledToFit().frame(height: 170).padding(.bottom, 10).accessibilityHidden(true) }
            }
            .frame(height: 210)
            VStack(spacing: 14) {
                switch model.page {
                case .ask: ask
                case .shot: shot
                case .done: finished
                }
            }
            .multilineTextAlignment(.center).padding(.horizontal, 36).padding(.top, 26).padding(.bottom, 20)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        }
        .frame(width: Self.size.width, height: Self.size.height).background(Look.ground).ignoresSafeArea()
    }

    private func title(_ s: String) -> some View { Text(s).font(.system(size: 25, weight: .heavy, design: .rounded)).accessibilityAddTraits(.isHeader) }
    private func words(_ s: String) -> some View { Text(s).font(.system(size: 14)).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true) }
    private func quiet(_ s: String, _ act: @escaping () -> Void) -> some View {
        Button(action: act) { Text(s).font(.system(size: 13)).foregroundStyle(.secondary).padding(4).contentShape(Rectangle()) }.buttonStyle(.plain)
    }

    @ViewBuilder private var ask: some View {
        title("NinjaClipy needs your OK to paste")
        words("The only thing it keeps is your shelf of screenshots, and that never leaves your Mac until you paste.")
        BigKey(title: "Show Me Where", act: allow).padding(.top, 6)
        Spacer(minLength: 0)
        Button {
            NSPasteboard.general.clearContents()
            NSPasteboard.general.setString(trustQuestion, forType: .string)
            asked = true
        } label: {
            Text(asked ? "Copied. Now paste it to your agent." : "Don't trust us? Ask your agent to read the code.")
                .font(.system(size: 13, weight: .medium)).foregroundStyle(Look.coral).padding(4).contentShape(Rectangle())
        }
        .buttonStyle(.plain).help("Copies a question to paste into Claude, Codex or any other agent")
        quiet("Not now") { done(false) }
    }

    @ViewBuilder private var shot: some View {
        let mac = MacKeys.current()
        title("Now take a screenshot")
        if mac.selection == nil && mac.screen == nil {
            words("Your Mac's shortcuts for copying one are switched off.")
            BigKey(title: "Turn Them On") { MacKeys.openSettings() }.padding(.top, 6)
        } else {
            words("He'll show up when you do.")
            HStack(alignment: .top, spacing: 58) {
                if let k = mac.screen { keys(k, "the whole screen") }
                if let k = mac.selection { keys(k, "part of the screen") }
            }
            .padding(.top, 14)
        }
        Spacer(minLength: 0)
        quiet("Skip") { model.page = .done }
    }

    private func keys(_ k: String, _ what: String) -> some View {
        VStack(spacing: 8) { KeyCaps(keys: k, tint: keyGreen).scaleEffect(1.25).frame(height: 30); Text(what).font(.system(size: 13)).foregroundStyle(.secondary) }
    }

    @ViewBuilder private var finished: some View {
        title("That's it")
        words("Take a few, click into Claude, Codex or Antigravity, and paste them all:")
        KeyCaps(keys: Prefs.pasteKey.text).scaleEffect(1.5).frame(height: 38)
        if Raycast.installed {
            let sent = Command.allCases.allSatisfy { Raycast.state($0) != .new }
            Button(sent ? "Sent to Raycast" : "Add It to Raycast Too") { Raycast.add(Command.allCases); model.tick += 1 }.disabled(sent).padding(.top, 4)
        }
        Spacer(minLength: 0)
        HStack {
            Toggle("Open at login", isOn: $login)
            Spacer()
            Button("Done") { done(login) }.keyboardShortcut(.defaultAction).controlSize(.large).buttonStyle(.borderedProminent)
        }
        .tint(Look.coral)
    }
}

/// The one button to press, drawn like a key from the landing page.
struct BigKey: View {
    let title: String
    let act: () -> Void
    @State private var over = false
    var body: some View {
        Button(action: act) {
            Text(title).font(.system(size: 16, weight: .bold, design: .rounded)).foregroundStyle(.white).padding(.horizontal, 26).frame(height: 44)
                .background {
                    RoundedRectangle(cornerRadius: 12).fill(Color(red: 0.6, green: 0.16, blue: 0.13)).offset(y: 4)
                    RoundedRectangle(cornerRadius: 12).fill(ninjaRed.opacity(1)).brightness(over ? 0.05 : 0)
                }
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain).keyboardShortcut(.defaultAction).onHover { over = $0 }
    }
}

/// Shown on first launch, and from the menu until pasting is allowed.
final class Welcome: NSObject, NSWindowDelegate {
    private var window: NSWindow?
    private var timer: Timer?
    let model = WelcomeModel()
    weak var app: AppDelegate?

    var isOpen: Bool { window != nil }

    func view() -> WelcomeView {
        WelcomeView(model: model, allow: { [weak self] in self?.app?.guide.start() }, done: { [weak self] login in
            // "Not now" leaves this alone: there's nothing to open yet.
            if PastePermission.ready, login != (SMAppService.mainApp.status == .enabled) { self?.app?.setLogin(login) }
            self?.window?.close()
        }, login: !Prefs.onboarded || SMAppService.mainApp.status == .enabled)
    }

    /// The first shot after the OK: he just showed up.
    func gotShot() { if isOpen, model.page == .shot { model.page = .done } }

    func show() {
        if window == nil {
            model.page = PastePermission.ready ? .shot : .ask
            let host = NSHostingController(rootView: view())
            host.sizingOptions = []  // or it makes room for a title bar it runs under
            let w = NSWindow(contentViewController: host)
            w.title = "Welcome to NinjaClipy"
            w.styleMask = [.titled, .closable, .fullSizeContentView]
            w.titlebarAppearsTransparent = true
            w.titleVisibility = .hidden
            w.isReleasedWhenClosed = false
            w.delegate = self
            w.setContentSize(WelcomeView.size)
            w.center()
            window = w
        }
        advance()
        window.map(Stage.present)
        if timer == nil {
            let t = Timer(timeInterval: 1, repeats: true) { [weak self] _ in self?.advance() }
            RunLoop.main.add(t, forMode: .common)
            timer = t
        }
    }

    private func advance() {
        if model.page == .ask, PastePermission.ready { model.page = .shot }
        if model.page != .ask, !PastePermission.ready { model.page = .ask }
        model.tick += 1
    }

    func windowWillClose(_ notification: Notification) {
        timer?.invalidate()
        timer = nil
        // While you're being shown where to click, that card has to stay up.
        Stage.closed(window, hide: app?.guide.running != true)
        window = nil  // built afresh next time, so the login box shows how things are
        Prefs.onboarded = true
        Prefs.setupSeen = true
    }
}
