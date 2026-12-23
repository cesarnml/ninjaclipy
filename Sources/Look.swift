import AppKit
import SwiftUI

// MARK: - The look: the landing page's red and white keys, and the ninja's navy

enum Look {
    private static func color(_ light: UInt32, _ dark: UInt32) -> Color {
        func c(_ h: UInt32) -> NSColor {
            NSColor(srgbRed: CGFloat(h >> 16 & 255) / 255, green: CGFloat(h >> 8 & 255) / 255, blue: CGFloat(h & 255) / 255, alpha: 1)
        }
        return Color(nsColor: NSColor(name: nil) { $0.bestMatch(from: [.aqua, .darkAqua]) == .darkAqua ? c(dark) : c(light) })
    }
    static let ground = color(0xF5F1EE, 0x12142A)
    static let card = color(0xFFFFFF, 0x1C1F3B)
    static let edge = color(0xE4DCD7, 0x2E3259)
    static let stage = color(0xE7E0DB, 0x0B0C1B)   // behind an enlarged shot
    static let header = color(0xD0342B, 0xB92B23)
    static let key = color(0xFFFFFF, 0x34385F)      // a keycap that sits on an edge
    static let keySide = color(0xC9BFBA, 0x565B8C)
    /// What's picked or on. Softer than the ninja's red, which is for him and for deleting.
    static let coral = color(0xEB6660, 0xF47F76)
    static let ink = Color(red: 0.14, green: 0.09, blue: 0.11)
}

/// A tab drawn as a key from the landing page. The chosen one is pressed in.
struct KeyTab: View {
    let title: String
    let symbol: String
    let on: Bool
    let act: () -> Void
    @State private var over = false

    var body: some View {
        Button(action: act) {
            Label(title, systemImage: symbol).font(.system(size: 13, weight: .bold, design: .rounded))
                .foregroundStyle(on ? Look.header : Look.ink)
                .padding(.horizontal, 16).frame(minWidth: 108, minHeight: 34)
                .background {
                    ZStack {
                        if !on { RoundedRectangle(cornerRadius: 9).fill(Color(white: 0.72)).offset(y: 4) }
                        RoundedRectangle(cornerRadius: 9).fill(on ? Color.white : Color(white: over ? 0.98 : 0.9))
                    }
                }
                .offset(y: on ? 4 : 0)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain).onHover { over = $0 }
        .animation(.easeOut(duration: 0.08), value: on)
    }
}

/// A titled group of settings.
struct Card<C: View, T: View>: View {
    let title: String
    let symbol: String
    let tint: Color
    var icon: NSImage?   // an app's own, in place of the symbol
    @ViewBuilder let content: C
    @ViewBuilder let trailing: T   // across from the title

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 10) {
                if let icon { Image(nsImage: icon).resizable().frame(width: 32, height: 32).padding(-2) } else {
                    Image(systemName: symbol).font(.system(size: 13, weight: .bold)).foregroundStyle(.white)
                        .frame(width: 28, height: 28).background(RoundedRectangle(cornerRadius: 8).fill(tint))
                }
                Text(title).font(.system(size: 15, weight: .bold, design: .rounded)).accessibilityAddTraits(.isHeader)
                Spacer(minLength: 0)
                trailing
            }
            .frame(height: 28)
            content
        }
        .padding(18)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .background(RoundedRectangle(cornerRadius: 14).fill(Look.card))
        .overlay(RoundedRectangle(cornerRadius: 14).strokeBorder(Look.edge))
    }
}

extension Card where T == EmptyView {
    init(title: String, symbol: String, tint: Color, icon: NSImage? = nil, @ViewBuilder content: () -> C) {
        self.init(title: title, symbol: symbol, tint: tint, icon: icon, content: content, trailing: { EmptyView() })
    }
}

/// A setting's name on the left, its control on the right.
struct Row<C: View>: View {
    let title: String
    var note: String?
    var warn = false
    @ViewBuilder let content: C

    var body: some View {
        HStack(spacing: 12) {
            VStack(alignment: .leading, spacing: 2) {
                if !title.isEmpty { Text(title) }
                if let note { Text(note).font(.callout).foregroundStyle(warn ? Color.orange : .secondary).fixedSize(horizontal: false, vertical: true) }
            }
            Spacer(minLength: 8)
            content.labelsHidden()
        }
        .frame(minHeight: 26)
        .accessibilityElement(children: .contain)
    }
}

/// On a shot: in the next paste, or left out.
struct Check: View {
    let on: Bool
    var size: CGFloat = 22
    var body: some View {
        Image(systemName: on ? "checkmark.circle.fill" : "circle").font(.system(size: size))
            .foregroundStyle(.white, on ? Look.coral : .white)
            .background(Circle().fill(.black.opacity(on ? 0 : 0.5)))
    }
}

/// A quick shake of the head: no.
struct Shake: GeometryEffect {
    var n: CGFloat
    var animatableData: CGFloat { get { n } set { n = newValue } }
    func effectValue(size: CGSize) -> ProjectionTransform { ProjectionTransform(CGAffineTransform(translationX: 5 * sin(n * .pi * 6), y: 0)) }
}

extension View {
    /// Shakes each time `n` goes up by one.
    func shake(_ n: Int) -> some View {
        modifier(Shake(n: CGFloat(n))).animation(NSWorkspace.shared.accessibilityDisplayShouldReduceMotion ? nil : .linear(duration: 0.35), value: n)
    }
}

// MARK: - Flipping through shots

/// Where you are in a run of shots, and which arrow was just used, by key or by click.
final class Flipper: ObservableObject {
    let ids: [String]
    @Published var at: String?
    @Published private(set) var nudge = 0
    private var turn = 0
    init(_ ids: [String], at: String?) { self.ids = ids; self.at = at }

    func go(_ n: Int) {
        guard ids.count > 1 else { return }
        at = step(ids, from: at, by: n)
        nudge = n
        turn += 1
        let mine = turn
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.11) { [weak self] in if self?.turn == mine { self?.nudge = 0 } }
    }
}

/// The two arrows over a picture. The one used gives a little, the way it points.
struct Arrows: View {
    @ObservedObject var flip: Flipper
    var size: CGFloat = 28
    var body: some View {
        HStack {
            arrow(-1, "chevron.left", "Previous (←)")
            Spacer()
            arrow(1, "chevron.right", "Next (→)")
        }
    }
    private func arrow(_ n: Int, _ symbol: String, _ help: String) -> some View {
        let used = flip.nudge == n
        return RoundButton(symbol: symbol, help: help, size: size, lit: used) { flip.go(n) }
            .offset(x: used ? CGFloat(n) * size * 0.14 : 0).animation(.easeOut(duration: 0.1), value: flip.nudge)
    }
}
