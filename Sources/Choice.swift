import AVFoundation
import SwiftUI

// MARK: - The first screen: two pills

/// The two ways to use NinjaClipy. As in the film, the red pill is in his right hand, so it's on the left as you look at him.
enum Side: CaseIterable {
    case paste, drag
    var other: Side { self == .paste ? .drag : .paste }
    var pill: String { self == .paste ? "PillRed" : "PillBlue" }
    var video: String { self == .paste ? "WelcomePaste" : "WelcomeDragAndDrop" }
    var color: Color { self == .paste ? Color(red: 0.8, green: 0.14, blue: 0.11) : Color(red: 0.11, green: 0.37, blue: 0.82) }
    /// The middle of the pill in the picture, from its top left corner.
    var at: UnitPoint { UnitPoint(x: self == .paste ? 0.22 : 0.784, y: 0.729) }
    var name: String { self == .paste ? "Paste" : "Drag & Drop" }
    var button: String { self == .paste ? "Set Up Paste" : "Start Using Drag & Drop" }
    /// `copy`: the Mac's own shortcut, which whoever sets up Paste is shown at the end.
    func words(_ keys: String, copy: String?) -> String {
        self == .paste
            ? "Press \(keys) and NinjaClipy pastes your screenshots for you. In Claude, Codex and Antigravity, it skips the ones already in your message."
            : copy.map { "Copy screenshots with \($0). Press \(keys), then drag them in." } ?? "Press \(keys), then drag your screenshots in."
    }
}

/// Pure: ⌥⌘V as "Option + Command + V".
func spelled(_ keys: String) -> String {
    let names: [Character: String] = ["⌃": "Control", "⌥": "Option", "⇧": "Shift", "⌘": "Command"]
    let mods = keys.prefix { names[$0] != nil }
    return (mods.compactMap { names[$0] } + [String(keys.dropFirst(mods.count))]).joined(separator: " + ")
}

/// Drag and drop is on already, just by getting here. Paste takes some setting up.
struct ChoiceView: View {
    @Binding var login: Bool
    let active: Bool             // the window is in front: videos play only then
    let pick: (Side) -> Void
    @State var asked = false     // the prompt has been copied
    @State private var over: Side?
    @State private var turn = Side.drag
    static let header: CGFloat = 240
    private static let picture: CGFloat = 278
    private let calm = NSWorkspace.shared.accessibilityDisplayShouldReduceMotion
    private let mac = MacKeys.current()
    /// The one you point at, or each in turn.
    private var playing: Side? { active && !calm ? over ?? turn : nil }

    var body: some View {
        VStack(spacing: 0) {
            ninja.frame(maxWidth: .infinity).frame(height: Self.header, alignment: .top).background(Look.header).clipped()
            Text("Choose how to use NinjaClipy").font(.system(size: 25, weight: .heavy, design: .rounded)).accessibilityAddTraits(.isHeader).padding(.top, 18)
            HStack(alignment: .top, spacing: 32) { ForEach(Side.allCases, id: \.self, content: column) }.padding(.top, 14)
            Spacer(minLength: 0)
            footer
        }
        .padding(.bottom, 16)
    }

    private var ninja: some View {
        ZStack {
            if let n = NSImage(named: "WelcomeNinja") { Image(nsImage: n).resizable() }
            ForEach(Side.allCases, id: \.self) { s in
                let lit = over == s
                if let p = NSImage(named: s.pill) {
                    Image(nsImage: p).resizable().scaleEffect(lit ? 1.14 : 1, anchor: s.at)
                        .shadow(color: .white.opacity(lit ? 0.95 : s == .paste ? 0.55 : 0), radius: lit ? 12 : 6)
                        .allowsHitTesting(false)
                }
                // The button under the video says the same, so VoiceOver needs only that one.
                Color.clear.contentShape(Rectangle()).frame(width: 78, height: 56)
                    .onTapGesture { pick(s) }.onHover { point(s, $0) }
                    .position(x: s.at.x * Self.picture, y: s.at.y * Self.picture).accessibilityHidden(true)
            }
        }
        .frame(width: Self.picture, height: Self.picture)
        .rotationEffect(.degrees(calm ? 0 : over == .paste ? -2 : over == .drag ? 2 : 0), anchor: .bottom)
        .animation(calm ? nil : .spring(response: 0.3, dampingFraction: 0.6), value: over)
        .padding(.top, 6)
        .accessibilityElement(children: .ignore).accessibilityLabel("NinjaClipy in dark glasses, holding out a red pill and a blue pill")
    }

    private func point(_ s: Side, _ on: Bool) { if on { over = s } else if over == s { over = nil; turn = s } }

    private func column(_ s: Side) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Clip(name: s.video, playing: playing == s) { if over == nil { turn = s.other } }
                .frame(width: 340, height: 212).clipShape(RoundedRectangle(cornerRadius: 12))
                .overlay(RoundedRectangle(cornerRadius: 12).strokeBorder(s.color, lineWidth: over == s ? 3 : 0))
                .accessibilityHidden(true)
            HStack(spacing: 5) {
                Text(s.name).font(.system(size: 18, weight: .heavy, design: .rounded))
                Spacer()
                if s == .drag { Image(systemName: "checkmark.circle.fill").foregroundStyle(keyGreen) }
                Text(s == .drag ? "Ready to use" : "Takes about a minute to set up").font(.system(size: 12, weight: .medium)).foregroundStyle(s == .drag ? keyGreen : .secondary)
            }
            Text(s.words(spelled(Prefs.pasteKey.text), copy: (mac.selection ?? mac.screen).map(spelled))).font(.system(size: 13)).foregroundStyle(.secondary).multilineTextAlignment(.leading)
                .fixedSize(horizontal: false, vertical: true).frame(maxWidth: .infinity, minHeight: 50, alignment: .topLeading)
            Button { pick(s) } label: {
                Text(s.button).font(.system(size: 14, weight: .bold, design: .rounded)).foregroundStyle(.white).frame(maxWidth: .infinity).frame(height: 38)
                    .background {
                        RoundedRectangle(cornerRadius: 11).fill(s.color).brightness(-0.18).offset(y: 3)
                        RoundedRectangle(cornerRadius: 11).fill(s.color).brightness(over == s ? 0.06 : 0)
                    }
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
        }
        .frame(width: 340).contentShape(Rectangle()).onHover { point(s, $0) }
    }

    private var footer: some View {
        HStack(spacing: 12) {
            Toggle("Open at login", isOn: $login).tint(Look.coral)
            Spacer()
            Text(asked ? "Prompt copied. Paste it to your agent." : "NinjaClipy is safe. Your agent can check the code.").font(.system(size: 12)).foregroundStyle(.secondary)
            CopyKey(title: "Copy Safety Review Prompt") {
                NSPasteboard.general.clearContents()
                NSPasteboard.general.setString(trustQuestion, forType: .string)
                asked = true
            }
        }
        .padding(.horizontal, 44)
    }
}

/// One of the welcome videos over a still from it. The still is all there is until it plays, and with Reduce Motion.
private struct Clip: View {
    let name: String
    let playing: Bool
    let ended: () -> Void
    var body: some View {
        ZStack {
            if let i = NSImage(named: name) { Image(nsImage: i).resizable() }
            if playing { Player(name: name, ended: ended).transition(.opacity) }
        }
        .animation(.easeOut(duration: 0.2), value: playing)
    }

    /// Made to play once from the start, and gone when it isn't its turn, so nothing runs behind a still.
    private struct Player: NSViewRepresentable {
        let name: String
        let ended: () -> Void
        func makeNSView(context: Context) -> PlayerView { PlayerView(name) }
        func updateNSView(_ v: PlayerView, context: Context) { v.ended = ended }
        static func dismantleNSView(_ v: PlayerView, coordinator: ()) { v.stop() }
    }
}

private final class PlayerView: NSView {
    var ended: (() -> Void)?
    private var player: AVPlayer?
    private var watch: Any?

    init(_ name: String) {
        super.init(frame: .zero)
        wantsLayer = true
        guard let u = Bundle.main.url(forResource: name, withExtension: "mp4") else { return }
        let p = AVPlayer(url: u)
        p.isMuted = true
        p.preventsDisplaySleepDuringVideoPlayback = false
        p.actionAtItemEnd = .pause
        let l = AVPlayerLayer(player: p)
        l.videoGravity = .resizeAspectFill
        layer = l
        player = p
        watch = NotificationCenter.default.addObserver(forName: .AVPlayerItemDidPlayToEndTime, object: p.currentItem, queue: .main) { [weak self] _ in
            self?.player?.seek(to: .zero)
            self?.player?.play()  // again if you're still pointing at it; otherwise this goes away now
            self?.ended?()
        }
        p.play()
    }
    required init?(coder: NSCoder) { nil }

    func stop() {
        watch.map(NotificationCenter.default.removeObserver)
        watch = nil
        player?.pause()
        player = nil
    }
}
