import AppKit
import ServiceManagement
import SwiftUI

// MARK: - The buttons to press in System Settings, drawn

/// Where you are in System Settings. Its dialogs, the password box too, are windows of their own, so their sizes alone say which one is up.
enum SetupPage: String, CaseIterable {
    case plus, thisOne, locks, allow         // macOS 27.3 and later
    case wrongDoor, takeOff, again, remove   // Choose Apps, and the way back: Done with no app picked has macOS take it off the list
    case flip                                // before that, a plain switch

    /// Pure. `sheets`: the sizes of the dialogs showing. `partly`: allowed, but not everywhere. `refused`: on the list with nothing allowed.
    /// Being refused only matters on the way back from a mistake: opening setup may put NinjaClipy on the list by itself.
    static func now(sheets: [CGSize], was: SetupPage, partly: Bool, refused: Bool) -> SetupPage {
        guard was != .flip else { return .flip }
        let dialog = sheets.first { $0.width >= 340 }
        if sheets.contains(where: { $0.width < 340 }) { return (dialog?.width ?? 0) < 500 ? .takeOff : .allow }
        if let d = dialog { return d.width < 500 ? .wrongDoor : d.height > 600 ? .locks : .thisOne }
        let back = [.wrongDoor, .takeOff, .again, .remove].contains(was)
        return partly || (back && refused) ? .remove : back ? .again : .plus
    }

    var asksPassword: Bool { self == .allow || self == .takeOff }

    /// + and − are drawn as the buttons they are.
    var title: Text {
        switch self {
        case .plus, .again: return Text("Click \(Image(systemName: "plus.square")), then add NinjaClipy")
        case .thisOne: return Text("Click Override System Protections")
        case .locks: return Text("Click OK five times, then Allow")
        case .allow, .takeOff: return Text("Use Touch ID or your password")
        case .wrongDoor: return Text("Click Done to try again")
        case .remove: return Text("Pick NinjaClipy, then click \(Image(systemName: "minus.square"))")
        case .flip: return Text("Switch on NinjaClipy")
        }
    }
    var note: Text {
        switch self {
        case .plus, .again: return Text("The + is under the list. Scroll down if it's hiding.")
        case .thisOne: return Text("Don't click the blue button.")
        case .locks: return Text("The locks turn red, and that's normal.")
        case .allow: return Text("Last step. This lets NinjaClipy paste for you.")
        case .takeOff: return Text("macOS needs it to take NinjaClipy off the list.")
        case .wrongDoor: return Text("You clicked Choose Apps by mistake. It's OK, we'll remove NinjaClipy and add it again.")
        case .remove: return Text("NinjaClipy is still on the list without permission. Click \(Image(systemName: "minus.square")) to remove it.")
        case .flip: return Text("Then use Touch ID or your password.")
        }
    }
    /// The list has the proof beside it: every app in it says so. After that comes macOS's own warning, and this answers it.
    var promise: String {
        [.plus, .again, .remove].contains(self) ? "macOS says scary things about every app in this list." : "NinjaClipy keeps your data private. Always."
    }
}

/// A picture of System Settings with everything grayed out but the button that matters. Also used on the website.
struct SetupPicture: View {
    let page: SetupPage
    var forSome = false // allowed in some apps already, so the row doesn't say "No apps"
    var moves = false   // plays the five clicks; otherwise they're numbered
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
        case .plus, .again:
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
            dialog(272, 178) {
                face(30); bar(130, 9); bar(200, 6); bar(180, 6)
                Spacer(minLength: 0)
                HStack(spacing: 8) {
                    button("Override System Protections", .white, dim).background(target(8))
                        .overlay(alignment: .top) { verdict("checkmark.circle.fill", Color(red: 0.16, green: 0.62, blue: 0.3)) }
                    Spacer(minLength: 0)
                    button("Choose Apps", .white.opacity(0.45), Color(red: 0.2, green: 0.36, blue: 0.62).opacity(0.6))
                        .overlay(alignment: .top) { verdict("xmark.circle.fill", ninjaRed) }
                }
            }
        case .locks: LocksPicture(moves: moves)
        case .allow, .takeOff:
            dialog(150, 172) {
                Image(systemName: "touchid").font(.system(size: 42)).foregroundStyle(red).padding(7).background(target(14)).padding(.top, 6)
                VStack(spacing: 6) { bar(112, 7); bar(96, 6); bar(70, 6) }.padding(.top, 5)
                Spacer(minLength: 0)
                Text("Use Password…").font(.system(size: 9.5, weight: .semibold)).foregroundStyle(.white).frame(maxWidth: .infinity).frame(height: 21).background(Capsule().fill(dim))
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
                row(110); mine(selected: true, detail: forSome ? nil : "No apps"); row(90)
                HStack(spacing: 10) { glyph("plus").opacity(0.3); glyph("minus").frame(height: 11).padding(3).background(target(7)); Spacer() }
                    .padding(.horizontal, 9).frame(height: 30).background(dimmer)
                Spacer(minLength: 0)
            }
            .overlay(alignment: .topLeading) { ninja.offset(x: 196, y: 145) }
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
    /// Good or bad, over a button without covering it.
    private func verdict(_ symbol: String, _ fill: Color) -> some View {
        Image(systemName: symbol).resizable().symbolRenderingMode(.palette).foregroundStyle(.white, fill).frame(width: 28, height: 28).offset(y: -45)
    }
    private func row(_ w: CGFloat) -> some View {
        HStack(spacing: 9) { RoundedRectangle(cornerRadius: 5).fill(Color(white: 0.32)).frame(width: 20, height: 20); bar(w, 7); Spacer() }
            .padding(.horizontal, 10).frame(height: 36).overlay(alignment: .bottom) { Rectangle().fill(.white.opacity(0.06)).frame(height: 1) }
    }
    private func mine(selected: Bool, detail: String? = nil) -> some View {
        HStack(spacing: 9) {
            face(20)
            VStack(alignment: .leading, spacing: 0) {
                Text("NinjaClipy").font(.system(size: 12, weight: .semibold)).foregroundStyle(.white)
                if let detail { Text(detail).font(.system(size: 9)).foregroundStyle(.white.opacity(0.8)) }
            }
            Spacer()
        }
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

/// Five OKs, then Allow: played over and over beside the real thing, or numbered where nothing should move.
struct LocksPicture: View {
    let moves: Bool
    @Environment(\.accessibilityReduceMotion) private var still
    @State private var start = Date()
    private static let first = 0.9, every = 0.55, allow = 4.1, end = 6.2
    private static let ok = 0..<5
    private let dim = Color(white: 0.27), dimmer = Color(white: 0.21), red = Color(red: 1, green: 0.32, blue: 0.29)

    var body: some View {
        if moves, !still {
            TimelineView(.animation(minimumInterval: 1 / 30)) { c in
                let t = max(0, c.date.timeIntervalSince(start)).truncatingRemainder(dividingBy: Self.end)
                picture(t).opacity(min(1, t / 0.25, (Self.end - t) / 0.25))
            }
        } else { picture(nil) }
    }

    /// When each click lands, and where.
    private static let clicks: [(at: Double, spot: CGPoint)] =
        ok.map { (first + every * Double($0), CGPoint(x: 243, y: row($0))) } + [(allow, CGPoint(x: 150, y: 167))]
    private static func row(_ i: Int) -> CGFloat { 48 + 22 * CGFloat(i) }

    static func pointer(_ t: Double) -> CGPoint {
        var from = (at: 0.2, spot: CGPoint(x: 190, y: 120))
        for c in clicks {
            if t < c.at {
                // There a moment before the click, so it's seen to be over the button.
                let x = min(1, max(0, (t - from.at - 0.12) / max(0.01, c.at - from.at - 0.22))), e = x * x * (3 - 2 * x)
                return CGPoint(x: from.spot.x + (c.spot.x - from.spot.x) * e, y: from.spot.y + (c.spot.y - from.spot.y) * e)
            }
            from = c
        }
        return from.spot
    }

    private func picture(_ t: Double?) -> some View {
        let done = Self.clicks.map { c in t.map { $0 >= c.at } ?? false }
        let lit = t == nil || done[4]
        return ZStack {
            RoundedRectangle(cornerRadius: 12).fill(Color(white: 0.19)).overlay(RoundedRectangle(cornerRadius: 12).strokeBorder(.white.opacity(0.1)))
                .frame(width: 272, height: 184).position(x: 144, y: 98)
            Image(systemName: "exclamationmark.octagon.fill").font(.system(size: 15)).foregroundStyle(red).position(x: 144, y: 24)
            ForEach(Self.ok, id: \.self) { i in
                HStack(spacing: 8) {
                    Image(systemName: done[i] ? "lock.open.fill" : "lock.fill").font(.system(size: 10, weight: .bold)).foregroundStyle(done[i] ? red : .white.opacity(0.6)).frame(width: 14)
                    Capsule().fill(Color(white: 0.36)).frame(width: [120, 104, 128, 96, 112][i], height: 6)
                    Spacer(minLength: 0)
                    Text(done[i] ? "Undo" : "OK").font(.system(size: 8.5, weight: .bold)).foregroundStyle(done[i] ? .white.opacity(0.7) : red)
                        .frame(width: 34, height: 14).background(Capsule().fill(dim))
                }
                .padding(.horizontal, 8).frame(width: 248, height: 18).background(RoundedRectangle(cornerRadius: 5).fill(dimmer)).position(x: 144, y: Self.row(i))
            }
            Text("Allow System & App Protection Override").font(.system(size: 9.5, weight: .semibold)).foregroundStyle(lit ? red : .white.opacity(0.3)).lineLimit(1).fixedSize()
                .frame(width: 204, height: 21).background(RoundedRectangle(cornerRadius: 6).fill(dim.opacity(lit ? 1 : 0.6))).position(x: 122, y: 167)
            if let t {
                ForEach(Self.clicks.indices, id: \.self) { i in
                    let age = (t - Self.clicks[i].at) / 0.45
                    if age >= 0, age < 1 {
                        Circle().strokeBorder(Look.coral.opacity(1 - age), lineWidth: 2.5).frame(width: 10 + 26 * age, height: 10 + 26 * age).position(Self.clicks[i].spot)
                    }
                }
                let p = Self.pointer(t)
                Image(systemName: "cursorarrow").font(.system(size: 17, weight: .bold)).foregroundStyle(.white).shadow(color: .black, radius: 1.5).position(x: p.x + 5, y: p.y + 8)
            } else {
                RoundedRectangle(cornerRadius: 9).strokeBorder(Look.coral, lineWidth: 2.5).frame(width: 44, height: 116).position(x: 243, y: 92)
                RoundedRectangle(cornerRadius: 9).strokeBorder(Look.coral, lineWidth: 2.5).frame(width: 212, height: 29).position(x: 122, y: 167)
                number("1").position(x: 209, y: 92)
                number("2").position(x: 243, y: 167)
            }
        }
        .frame(width: SetupPicture.size.width, height: SetupPicture.size.height)
    }

    private func number(_ n: String) -> some View {
        Text(n).font(.system(size: 12, weight: .heavy, design: .rounded)).foregroundStyle(Look.ink).frame(width: 20, height: 20).background(Circle().fill(Look.coral))
    }
}

// MARK: - The card beside System Settings

final class GuideModel: ObservableObject {
    @Published var page = SetupPage.plus
    var forSome = false   // allowed in some apps already
}

struct GuideCard: View {
    @ObservedObject var model: GuideModel
    let close: () -> Void
    static let size = NSSize(width: 330, height: 390)

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            VStack(alignment: .leading, spacing: 4) {
                model.page.title.font(.system(size: 19, weight: .heavy, design: .rounded)).lineLimit(1).minimumScaleFactor(0.75).frame(height: 24)
                (model.page == .remove && model.forSome ? Text("NinjaClipy is only allowed in some apps. Click \(Image(systemName: "minus.square")) to remove it.") : model.page.note).font(.system(size: 13)).foregroundStyle(.secondary).lineLimit(2).frame(height: 34, alignment: .topLeading)
            }
            SetupPicture(page: model.page, forSome: model.forSome, moves: true)
            Text(model.page.promise).font(.system(size: 12, weight: .semibold)).lineLimit(1).minimumScaleFactor(0.8)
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

/// The prompt to give your agent, for anyone who'd rather not take our word for it.
let trustQuestion = """
Read the source code of NinjaClipy, a Mac app: https://github.com/cesarnml/ninjaclipy
It asks for macOS's Accessibility permission. In plain words: what does it do with that, what does it save, what does it send anywhere, and is there anything I should worry about?
"""

final class WelcomeModel: ObservableObject {
    enum Page { case ask, done }
    @Published var page = Page.ask
    @Published var tick = 0
}

/// A stand-in until the welcome screen with the two pills (`docs/no-permission-mode.md`): drag and drop, or set up pasting.
/// Then well done. Always the same size, so nothing jumps.
struct WelcomeView: View {
    @ObservedObject var model: WelcomeModel
    let allow: () -> Void
    let done: (_ login: Bool) -> Void
    @State var login: Bool
    @State var asked = false   // the prompt has been copied
    static let size = NSSize(width: 460, height: 590)

    var body: some View {
        let _ = model.tick
        VStack(spacing: 0) {
            ZStack(alignment: .bottom) {
                Look.header
                if let n = NSImage(named: model.page == .done ? "NinjaThumbs" : "Ninja") { Image(nsImage: n).resizable().scaledToFit().frame(height: model.page == .done ? 188 : 170).padding(.bottom, model.page == .done ? 0 : 10).accessibilityHidden(true) }
            }
            .frame(height: 210)
            VStack(spacing: 14) {
                switch model.page {
                case .ask: ask
                case .done: finished
                }
            }
            .multilineTextAlignment(.center).padding(.horizontal, 36).padding(.top, 26).padding(.bottom, 20)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        }
        .frame(width: Self.size.width, height: Self.size.height).background(Look.ground)
        .overlay { if model.page == .done { Confetti() } }
        .ignoresSafeArea()
    }

    private func title(_ s: String) -> some View { Text(s).font(.system(size: 25, weight: .heavy, design: .rounded)).accessibilityAddTraits(.isHeader) }
    private func words(_ s: String) -> some View { Text(s).font(.system(size: 14)).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true) }
    private func quiet(_ s: String, _ act: @escaping () -> Void) -> some View {
        Button(action: act) { Text(s).font(.system(size: 13)).foregroundStyle(.secondary).padding(4).contentShape(Rectangle()) }.buttonStyle(.plain)
    }

    @ViewBuilder private var ask: some View {
        title("NinjaClipy is ready to use")
        words("Press \(Prefs.pasteKey.text), then drag your screenshots in.")
        BigKey(title: "Start Using Drag & Drop") { done(login) }.padding(.top, 6)
        words("Or have NinjaClipy paste them for you. It needs a permission, and takes about a minute to set up.").padding(.top, 14)
        Button("Set Up Paste", action: allow).controlSize(.large)
        Toggle("Open at login", isOn: $login).tint(Look.coral)
        Spacer(minLength: 0)
        VStack(spacing: 8) {
            Text(asked ? "Prompt copied.\nPaste it to your agent to have NinjaClipy's code reviewed." : "NinjaClipy is safe. Your agent can check the code for you.")
                .font(.system(size: 13)).foregroundStyle(.secondary).frame(height: 34, alignment: .bottom)
            CopyKey(title: "Copy Safety Review Prompt") {
                NSPasteboard.general.clearContents()
                NSPasteboard.general.setString(trustQuestion, forType: .string)
                asked = true
            }
        }
    }

    private func line(_ what: String, _ keys: String, _ tint: Color?) -> some View {
        HStack { Text(what); Spacer(); KeyCaps(keys: keys, tint: tint) }
    }

    /// The Mac's shortcuts that NinjaClipy doesn't work with, in the same words as the ones above it.
    @ViewBuilder private func notSupported(screen: String?, selection: String?) -> some View {
        let off = Color.primary.opacity(0.4)
        HStack(spacing: 12) {
            Rectangle().fill(.primary.opacity(0.14)).frame(height: 1)
            Text("Not supported").font(.system(size: 12)).foregroundStyle(.secondary).fixedSize()
            Rectangle().fill(.primary.opacity(0.14)).frame(height: 1)
        }
        .padding(.top, 6)
        Group {
            if let k = screen { line("Save the whole screen", k, off) }
            if let k = selection { line("Save part of the screen", k, off) }
        }
        .fontWeight(.regular).foregroundStyle(off)
    }

    @ViewBuilder private var finished: some View {
        let mac = MacKeys.current(), saving = MacKeys.saving()
        title("You did it!")
        words("NinjaClipy is all set up.")
        VStack(spacing: 12) {
            if let k = mac.screen { line("Copy the whole screen", k, keyGreen) }
            if let k = mac.selection { line("Copy part of the screen", k, keyGreen) }
            if mac.screen == nil, mac.selection == nil {
                HStack { Text("Copying screenshots is switched off"); Spacer(); Button("Turn It On") { MacKeys.openSettings() } }
            }
            line("Paste with NinjaClipy", Prefs.pasteKey.text, nil)
            if saving.screen != nil || saving.selection != nil { notSupported(screen: saving.screen, selection: saving.selection) }
        }
        .font(.system(size: 14, weight: .medium)).padding(.top, 10)
        Spacer(minLength: 0)
        HStack {
            Toggle("Open at login", isOn: $login)
            Spacer()
            Button("Done") { done(login) }.keyboardShortcut(.defaultAction).controlSize(.large).buttonStyle(.borderedProminent)
        }
        .tint(Look.coral)
    }
}

/// One burst, then gone.
struct Confetti: View {
    @Environment(\.accessibilityReduceMotion) private var still
    @State private var start = Date()
    @State private var over = false
    private static let lasts = 2.6
    private struct Bit { let x, vx, vy, spin, size: Double; let color: Color }
    @State private var bits: [Bit] = (0..<90).map { i in
        let left = i % 2 == 0
        return Bit(x: left ? 0.12 : 0.88, vx: Double.random(in: 20...330) * (left ? 1 : -1), vy: Double.random(in: 260...620),
                   spin: Double.random(in: -9...9), size: Double.random(in: 6...10), color: [.white, .yellow, Look.coral, keyGreen, .cyan].randomElement()!)
    }

    var body: some View {
        if !still, !over {
            TimelineView(.animation) { c in
                Canvas { g, size in
                    let t = c.date.timeIntervalSince(start)
                    for b in bits {
                        var p = g
                        p.opacity = min(1, max(0, (Self.lasts - t) / 0.6))
                        p.translateBy(x: b.x * size.width + b.vx * t * (1 - t * 0.12), y: 200 - b.vy * t + 330 * t * t)
                        p.rotate(by: .radians(b.spin * t))
                        p.fill(Path(CGRect(x: -b.size / 2, y: -b.size / 4, width: b.size, height: b.size / 2)), with: .color(b.color))
                    }
                }
            }
            .allowsHitTesting(false).accessibilityHidden(true)
            .task { try? await Task.sleep(nanoseconds: UInt64(Self.lasts * 1e9)); over = true }
        }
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

/// A quieter button that copies something, and says so for a few seconds. Always the same width.
struct CopyKey: View {
    let title: String
    let copy: () -> Void
    @State private var over = false
    @State private var copied = 0   // counts, so a second click starts the wait again
    @State private var showing = false
    var body: some View {
        Button { copy(); copied += 1; showing = true } label: {
            ZStack {
                Label(title, systemImage: "doc.on.doc").opacity(showing ? 0 : 1).accessibilityHidden(showing)
                Label("Copied", systemImage: "checkmark").opacity(showing ? 1 : 0).accessibilityHidden(!showing)
            }
            .font(.system(size: 13, weight: .semibold)).padding(.horizontal, 14).frame(height: 32)
            .background(RoundedRectangle(cornerRadius: 9).fill(Color.primary.opacity(over ? 0.09 : 0.03)))
            .overlay(RoundedRectangle(cornerRadius: 9).strokeBorder(Color.primary.opacity(0.28)))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain).onHover { over = $0 }
        .task(id: copied) {
            guard copied > 0 else { return }
            try? await Task.sleep(nanoseconds: 4_000_000_000)
            if !Task.isCancelled { showing = false }
        }
    }
}

/// Shown on first launch, and from Settings to set up pasting.
final class Welcome: NSObject, NSWindowDelegate {
    private var window: NSWindow?
    private var timer: Timer?
    let model = WelcomeModel()
    weak var app: AppDelegate?

    var isOpen: Bool { window != nil }

    func view() -> WelcomeView {
        WelcomeView(model: model, allow: { [weak self] in self?.app?.guide.start() }, done: { [weak self] login in
            if login != (SMAppService.mainApp.status == .enabled) { self?.app?.setLogin(login) }
            self?.window?.close()
        }, login: !Prefs.onboarded || SMAppService.mainApp.status == .enabled)
    }

    func show() {
        if window == nil {
            model.page = PastePermission.ready ? .done : .ask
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
        if model.page == .ask, PastePermission.ready { model.page = .done }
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
    }
}
