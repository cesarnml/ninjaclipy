import AppKit
import ServiceManagement
import SwiftUI

// MARK: - The buttons to press in System Settings, drawn

/// Where you are in System Settings. Its dialogs, the password box too, are windows of their own, so their sizes alone say which one is up.
enum SetupPage: String, CaseIterable {
    case plus, thisOne, locks, allow         // macOS 27.3 and later
    case apps                                // Choose Apps: pick them and set each to Always
    case takeOff, again, remove              // Done with no app picked has macOS take it off the list
    case flip                                // before that, a plain switch

    /// Pure. `sheets`: the sizes of the dialogs showing. `partly`: allowed, but not everywhere. `refused`: on the list with nothing allowed.
    /// Being refused only matters on the way back from a mistake: opening setup may put NinjaClipy on the list by itself.
    static func now(sheets: [CGSize], was: SetupPage, partly: Bool, refused: Bool) -> SetupPage {
        guard was != .flip else { return .flip }
        let dialog = sheets.first { $0.width >= 340 }
        if sheets.contains(where: { $0.width < 340 }) {
            // Every app added and every Always takes a password too, over the list of apps.
            guard let d = dialog else { return .takeOff }
            return d.width < 500 ? .apps : .allow
        }
        if let d = dialog { return d.width < 500 ? .apps : d.height > 600 ? .locks : .thisOne }
        let back = [.apps, .takeOff, .again, .remove].contains(was)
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
        case .apps: return Text("Add each app, then set it to Always")
        case .remove: return Text("Pick NinjaClipy, then click \(Image(systemName: "minus.square"))")
        case .flip: return Text("Switch on NinjaClipy")
        }
    }
    var note: Text {
        switch self {
        case .plus, .again: return Text("The + is under the list. Scroll down if it's hiding.")
        case .thisOne: return Text("Choose Apps limits NinjaClipy to the apps you add.")
        case .locks: return Text("The locks turn red, and that's normal.")
        case .allow: return Text("Last step. This lets NinjaClipy paste for you.")
        case .takeOff: return Text("macOS needs it to take NinjaClipy off the list.")
        case .apps: return Text("NinjaClipy will only paste in these. macOS asks for Touch ID or your password twice per app.")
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
        case .apps: AppsPicture(moves: moves)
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
    /// Over a button without covering it.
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

/// Choose Apps: how the list should end up, then how to get there, app by app. Without motion it's the finished list.
struct AppsPicture: View {
    let moves: Bool
    var frozen: Double?   // dev check: one moment of it
    @Environment(\.accessibilityReduceMotion) private var still
    @State private var start = Date()
    @State private var icons: [String: NSImage] = Dictionary(uniqueKeysWithValues: AgentApp.here.compactMap { a in a.icon.map { (a.id, $0) } })
    private let apps = AgentApp.here   // in the order they're added
    private let dim = Color(white: 0.27), dimmer = Color(white: 0.21), blue = Color(red: 0.2, green: 0.47, blue: 0.96)

    /// Seconds: the finished list first, then each app's turn, then Done.
    static let finished = 2.8, each = 5.2, last = 1.8
    /// In an app's turn: click +, type, click Add, Touch ID, open its menu, Always, Touch ID.
    static let plus = 0.6, typed = 1.7, add = 2.2, touched = 3.0, always = 3.8, sure = 4.7
    static func length(_ n: Int) -> Double { finished + each * Double(n) + last }

    var body: some View {
        if let frozen { picture(frozen) } else if moves, !still {
            TimelineView(.animation(minimumInterval: 1 / 30)) { c in
                let all = Self.length(apps.count), t = max(0, c.date.timeIntervalSince(start)).truncatingRemainder(dividingBy: all)
                picture(t).opacity(min(1, t / 0.25, (all - t) / 0.25))
            }
        } else { picture(nil) }
    }

    /// macOS keeps the list in alphabetical order.
    private func listed(_ added: Int) -> [AgentApp] { apps.prefix(added).sorted { $0.name < $1.name } }
    private static func row(_ i: Int) -> CGFloat { 45 + 27 * CGFloat(i) }

    private func picture(_ t: Double?) -> some View {
        let since = (t ?? 0) - Self.finished
        let turn = t == nil || since < 0 ? nil : Int(since / Self.each)
        let now = turn.flatMap { $0 < apps.count ? $0 : nil }                 // whose turn it is
        let s = since - Double(turn ?? 0) * Self.each                         // how far into it
        let added = now.map { s >= Self.add ? $0 + 1 : $0 } ?? apps.count
        let set = now.map { s >= Self.always ? $0 + 1 : $0 } ?? apps.count    // on Always
        let list = listed(added)
        let mine = now.flatMap { n in list.firstIndex { $0.id == apps[n].id } }
        let bottom = Self.row(3) - 2
        let touch: (n: Int, from: Double)? = now.flatMap { n in
            s >= Self.add && s < Self.touched ? (2 * n + 1, Self.add) : s >= Self.always + 0.1 && s < Self.sure ? (2 * n + 2, Self.always + 0.1) : nil
        }
        return ZStack {
            RoundedRectangle(cornerRadius: 12).fill(Color(white: 0.19)).overlay(RoundedRectangle(cornerRadius: 12).strokeBorder(.white.opacity(0.1)))
                .frame(width: 264, height: 184).position(x: 144, y: 98)
            Text("NinjaClipy.app").font(.system(size: 10, weight: .bold)).foregroundStyle(.white).position(x: 62, y: 19)
            RoundedRectangle(cornerRadius: 7).fill(dimmer).frame(width: 244, height: 104).position(x: 144, y: 82)
            if list.isEmpty { Text("No Items").font(.system(size: 10)).foregroundStyle(.white.opacity(0.5)).position(x: 144, y: 72) }
            ForEach(Array(list.enumerated()), id: \.element.id) { i, a in
                HStack(spacing: 7) {
                    icon(a, 17)
                    Text(a.name + ".app").font(.system(size: 10.5, weight: .medium)).foregroundStyle(.white)
                    Spacer(minLength: 0)
                    let on = apps.firstIndex { $0.id == a.id }! < set
                    Text(on ? "Always" : "Ask First").font(.system(size: 10, weight: on ? .bold : .regular)).foregroundStyle(on ? keyGreen : .white.opacity(0.75))
                    Image(systemName: "chevron.up.chevron.down").font(.system(size: 7, weight: .bold)).foregroundStyle(.white.opacity(0.8)).frame(width: 13, height: 13).background(Circle().fill(dim))
                }
                .padding(.horizontal, 9).frame(width: 244, height: 27).position(x: 144, y: Self.row(i))
            }
            HStack(spacing: 9) { Image(systemName: "plus"); Image(systemName: "minus").opacity(0.4) }
                .font(.system(size: 9, weight: .bold)).foregroundStyle(.white).position(x: 42, y: bottom)
            // On, as macOS has it.
            HStack {
                Text("Live Activity").font(.system(size: 9.5)).foregroundStyle(.white.opacity(0.55))
                Spacer()
                Capsule().fill(blue.opacity(0.6)).frame(width: 20, height: 11).overlay(alignment: .trailing) { Circle().fill(.white.opacity(0.8)).padding(1.5) }
            }
            .padding(.horizontal, 9).frame(width: 244, height: 20).background(RoundedRectangle(cornerRadius: 6).fill(dimmer)).position(x: 144, y: 148)
            Text("Done").font(.system(size: 9.5, weight: .semibold)).foregroundStyle(.white).frame(width: 44, height: 19).background(RoundedRectangle(cornerRadius: 6).fill(blue)).position(x: 244, y: 173)
            if t == nil { RoundedRectangle(cornerRadius: 9).strokeBorder(Look.coral, lineWidth: 2.5).frame(width: 52, height: 27).position(x: 244, y: 173) }
            if let n = now, s >= Self.plus, s < Self.add { picker(apps[n], s) }
            if let touch { password(touch.n) }
            if t != nil {
                let stops = clicks(mine.map(Self.row) ?? Self.row(0), done: turn != nil && now == nil)
                if turn != nil, touch == nil || s < (touch?.from ?? 0) + 0.25 {
                    ForEach(stops.indices, id: \.self) { i in
                        let age = (s - stops[i].at) / 0.4
                        if age >= 0, age < 1 { Circle().strokeBorder(Look.coral.opacity(1 - age), lineWidth: 2.5).frame(width: 10 + 24 * age, height: 10 + 24 * age).position(stops[i].spot) }
                    }
                    let p = Self.pointer(s, stops)
                    Image(systemName: "cursorarrow").font(.system(size: 17, weight: .bold)).foregroundStyle(.white).shadow(color: .black, radius: 1.5).position(x: p.x + 5, y: p.y + 8)
                }
            }
        }
        .frame(width: SetupPicture.size.width, height: SetupPicture.size.height)
    }

    private func clicks(_ y: CGFloat, done: Bool) -> [(at: Double, spot: CGPoint)] {
        done ? [(0.8, CGPoint(x: 244, y: 173))]
             : [(Self.plus, CGPoint(x: 34, y: Self.row(3) - 2)), (Self.add, CGPoint(x: 240, y: 158)), (Self.always, CGPoint(x: 253, y: y))]
    }

    /// Resting on the last click, then over to the next one in good time.
    static func pointer(_ t: Double, _ clicks: [(at: Double, spot: CGPoint)]) -> CGPoint {
        var from = (at: (clicks.first?.at ?? 0) - 0.6, spot: CGPoint(x: 150, y: 120))
        for c in clicks {
            if t < c.at {
                let begins = max(from.at + 0.1, c.at - 0.6), x = min(1, max(0, (t - begins) / max(0.01, c.at - 0.1 - begins))), e = x * x * (3 - 2 * x)
                return CGPoint(x: from.spot.x + (c.spot.x - from.spot.x) * e, y: from.spot.y + (c.spot.y - from.spot.y) * e)
            }
            from = c
        }
        return from.spot
    }

    /// Finding the app: its name typed into the search box, then Add.
    private func picker(_ a: AgentApp, _ s: Double) -> some View {
        let part = min(1, max(0, (s - Self.plus - 0.25) / (Self.typed - Self.plus - 0.25)))
        let text = String(a.name.lowercased().prefix(Int((Double(a.name.count) * part).rounded())))
        return VStack(spacing: 8) {
            HStack {
                Text("Applications").font(.system(size: 10, weight: .semibold)).foregroundStyle(.white.opacity(0.7))
                Spacer()
                HStack(spacing: 4) { Image(systemName: "magnifyingglass").font(.system(size: 8, weight: .bold)); Text(text); Spacer(minLength: 0) }
                    .font(.system(size: 10, weight: .medium)).foregroundStyle(.white).padding(.horizontal, 6).frame(width: 104, height: 19)
                    .background(RoundedRectangle(cornerRadius: 6).fill(dim)).overlay(RoundedRectangle(cornerRadius: 6).strokeBorder(blue, lineWidth: 1.5))
            }
            if part >= 1 {
                HStack(spacing: 7) { icon(a, 17); Text(a.name + ".app").font(.system(size: 10.5, weight: .medium)).foregroundStyle(.white); Spacer() }
                    .padding(.horizontal, 7).frame(height: 26).background(RoundedRectangle(cornerRadius: 6).fill(blue))
            }
            Spacer(minLength: 0)
            HStack {
                Spacer()
                Text("Add").font(.system(size: 9.5, weight: .semibold)).foregroundStyle(.white.opacity(part >= 1 ? 1 : 0.4)).frame(width: 40, height: 19).background(RoundedRectangle(cornerRadius: 6).fill(part >= 1 ? blue : dim))
            }
        }
        .padding(10).frame(width: 252, height: 142).background(RoundedRectangle(cornerRadius: 12).fill(Color(white: 0.16))).overlay(RoundedRectangle(cornerRadius: 12).strokeBorder(.white.opacity(0.2)))
        .shadow(color: .black.opacity(0.5), radius: 8).position(x: 144, y: 98)
    }

    private func password(_ n: Int) -> some View {
        VStack(spacing: 7) {
            Image(systemName: "touchid").font(.system(size: 34)).foregroundStyle(Color(red: 1, green: 0.32, blue: 0.29))
            Text("Touch ID").font(.system(size: 11, weight: .bold)).foregroundStyle(.white)
            Text("\(n) of \(2 * apps.count)").font(.system(size: 10, weight: .semibold)).foregroundStyle(.white.opacity(0.65))
        }
        .frame(width: 108, height: 104).background(RoundedRectangle(cornerRadius: 14).fill(Color(white: 0.25))).overlay(RoundedRectangle(cornerRadius: 14).strokeBorder(.white.opacity(0.2)))
        .shadow(color: .black.opacity(0.5), radius: 8).position(x: 144, y: 98)
    }

    @ViewBuilder private func icon(_ a: AgentApp, _ size: CGFloat) -> some View {
        if let i = icons[a.id] { Image(nsImage: i).resizable().frame(width: size, height: size) } else { RoundedRectangle(cornerRadius: 4).fill(Color(white: 0.4)).frame(width: size, height: size) }
    }
}

// MARK: - The card beside System Settings

final class GuideModel: ObservableObject {
    @Published var page = SetupPage.plus
    var forSome = false   // allowed in some apps already
    @Published var always: Set<String> = []   // the apps set to Always so far
    /// Every app here is on Always, so all that's left is Done.
    var allSet: Bool { page == .apps && AgentApp.here.allSatisfy { always.contains($0.id) } }
}

struct GuideCard: View {
    @ObservedObject var model: GuideModel
    let close: () -> Void
    static let size = NSSize(width: 330, height: 390)

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            VStack(alignment: .leading, spacing: 4) {
                (model.allSet ? Text("Click Done") : model.page.title).font(.system(size: 19, weight: .heavy, design: .rounded)).lineLimit(1).minimumScaleFactor(0.75).frame(height: 24)
                (model.allSet ? Text("NinjaClipy can paste in every app you added.") : model.page == .remove && model.forSome ? Text("NinjaClipy is only allowed in some apps. Click \(Image(systemName: "minus.square")) to remove it.") : model.page.note).font(.system(size: 13)).foregroundStyle(.secondary).lineLimit(2).frame(height: 34, alignment: .topLeading)
            }
            SetupPicture(page: model.page, forSome: model.forSome, moves: !model.allSet)  // still, it's the finished list with Done outlined
            if model.page == .apps { progress } else { Text(model.page.promise).font(.system(size: 12, weight: .semibold)).lineLimit(1).minimumScaleFactor(0.8) }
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

    /// Ticks off each app once macOS says it's on Always.
    private var progress: some View {
        HStack(spacing: 14) {
            ForEach(AgentApp.here) { a in
                let on = model.always.contains(a.id)
                HStack(spacing: 5) {
                    Image(systemName: on ? "checkmark.circle.fill" : "circle").foregroundStyle(on ? keyGreen : .secondary)
                    Text(a.name)
                }
                .accessibilityElement(children: .ignore).accessibilityLabel("\(a.name), \(on ? "set to Always" : "not set to Always yet")")
            }
        }
        .font(.system(size: 12, weight: .semibold)).lineLimit(1).fixedSize()
    }
}

// MARK: - Welcome

/// The prompt to give your agent, for anyone who'd rather not take our word for it.
let trustQuestion = """
Read the source code of NinjaClipy, a Mac app: https://github.com/cesarnml/ninjaclipy
It asks for macOS's Accessibility permission. In plain words: what does it do with that, what does it save, what does it send anywhere, and is there anything I should worry about?
"""

final class WelcomeModel: ObservableObject {
    enum Page { case choose, done, drag }   // `drag`: chose to drag, and sees the shortcuts
    @Published var page = Page.choose
    @Published var active = true   // the window is in front
    @Published var tick = 0
}

/// Drag and drop, or set up pasting; then well done. Always the same size, so nothing jumps.
struct WelcomeView: View {
    @ObservedObject var model: WelcomeModel
    let allow: () -> Void
    let done: (_ login: Bool) -> Void
    @State var login: Bool
    var asked = false
    static let size = NSSize(width: 800, height: 690)

    var body: some View {
        let _ = model.tick
        VStack(spacing: 0) {
            switch model.page {
            case .choose: ChoiceView(login: $login, active: model.active, pick: { if $0 == .paste { allow() } else { model.page = .drag } }, asked: asked)
            case .done, .drag:
                ZStack(alignment: .bottom) {
                    Look.header
                    if let n = NSImage(named: "NinjaThumbs") { Image(nsImage: n).resizable().scaledToFit().frame(height: 216).accessibilityHidden(true) }
                }
                .frame(height: ChoiceView.header)
                VStack(spacing: 14) { finished }
                    .multilineTextAlignment(.center).padding(.top, 30).padding(.bottom, 28)
                    .frame(width: 400).frame(maxHeight: .infinity, alignment: .top)
            }
        }
        .frame(width: Self.size.width, height: Self.size.height).background(Look.ground)
        .overlay { if model.page != .choose { Confetti() } }
        .ignoresSafeArea()
    }

    private func title(_ s: String) -> some View { Text(s).font(.system(size: 25, weight: .heavy, design: .rounded)).accessibilityAddTraits(.isHeader) }
    private func words(_ s: String) -> some View { Text(s).font(.system(size: 14)).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true) }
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
        let paste = model.page == .done
        title(paste ? "You did it!" : "NinjaClipy is ready")
        words(paste ? "NinjaClipy is all set up." : "Copy a few screenshots, then drag them all in at once.")
        VStack(spacing: 12) {
            if let k = mac.screen { line("Copy the whole screen", k, keyGreen) }
            if let k = mac.selection { line("Copy part of the screen", k, keyGreen) }
            if mac.screen == nil, mac.selection == nil {
                HStack { Text("Copying screenshots is switched off"); Spacer(); Button("Turn It On") { MacKeys.openSettings() } }
            }
            line(paste ? "Paste with NinjaClipy" : "Drag with NinjaClipy", Prefs.pasteKey.text, nil)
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
            model.page = PastePermission.ready ? .done : .choose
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
        // Not after the first of several apps: the guide says when it's finished.
        if model.page == .choose, PastePermission.ready, app?.guide.running != true { model.page = .done }
        if model.page == .done, !PastePermission.ready { model.page = .choose }
        model.tick += 1
    }

    func windowDidBecomeKey(_ notification: Notification) { model.active = true }
    func windowDidResignKey(_ notification: Notification) { model.active = false }

    func windowWillClose(_ notification: Notification) {
        timer?.invalidate()
        timer = nil
        // While you're being shown where to click, that card has to stay up.
        Stage.closed(window, hide: app?.guide.running != true)
        window = nil  // built afresh next time, so the login box shows how things are
        Prefs.onboarded = true
    }
}
