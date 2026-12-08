import SwiftUI
import UIKit

enum Theme {
    static let accent = Color.indigo
    static let good = Color.green
    static let bad = Color.red
    static let warn = Color.orange
    static let page = Color(uiColor: .systemGroupedBackground)
    static let card = Color(uiColor: .secondarySystemGroupedBackground)
    static let codeBackground = dynamic(light: 0xF4F5F9, dark: 0x16171D)
    /// Base code sizes at the default Text Size; `CodeFont` scales them.
    static let codeSize: CGFloat = 13
    static let rowCodeSize: CGFloat = 12.5

    // Syntax colours
    static let keyword = dynamic(light: 0x9B2393, dark: 0xFC5FA3)
    static let type = dynamic(light: 0x0B4F79, dark: 0x5DD8FF)
    static let string = dynamic(light: 0xC41A16, dark: 0xFC6A5D)
    static let number = dynamic(light: 0x1C00CF, dark: 0xD0BF69)
    static let comment = dynamic(light: 0x5D6C79, dark: 0x7F8C98)
    static let plain = dynamic(light: 0x1F1F24, dark: 0xE4E4EA)

    static func dynamic(light: UInt32, dark: UInt32) -> Color {
        Color(uiColor: UIColor { traits in
            let hex = traits.userInterfaceStyle == .dark ? dark : light
            return UIColor(red: CGFloat((hex >> 16) & 0xFF) / 255,
                           green: CGFloat((hex >> 8) & 0xFF) / 255,
                           blue: CGFloat(hex & 0xFF) / 255, alpha: 1)
        })
    }

    static func masteryColor(_ value: Double) -> Color {
        switch value {
        case ..<0.35: bad
        case ..<0.7: warn
        default: good
        }
    }
}

extension View {
    /// Standard rounded card used across the app.
    func card(padding: CGFloat = 16) -> some View {
        self.padding(padding)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(Theme.card, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
    }
}

enum Haptics {
    static func result(_ correct: Bool) {
        UINotificationFeedbackGenerator().notificationOccurred(correct ? .success : .error)
    }

    static func tap() {
        UIImpactFeedbackGenerator(style: .light).impactOccurred()
    }
}

/// Wrapping row of chips.
struct FlowLayout: Layout {
    var spacing: CGFloat = 8

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let rows = arrange(subviews, width: proposal.width ?? .infinity)
        return CGSize(width: proposal.width ?? rows.map(\.width).max() ?? 0,
                      height: rows.last.map { $0.y + $0.height } ?? 0)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        for row in arrange(subviews, width: bounds.width) {
            var x = bounds.minX
            for i in row.indices {
                let size = subviews[i].sizeThatFits(.unspecified)
                subviews[i].place(at: CGPoint(x: x, y: bounds.minY + row.y),
                                  proposal: ProposedViewSize(width: min(size.width, bounds.width), height: size.height))
                x += min(size.width, bounds.width) + spacing
            }
        }
    }

    private struct Row {
        var indices: [Int] = []
        var width: CGFloat = 0
        var height: CGFloat = 0
        var y: CGFloat = 0
    }

    private func arrange(_ subviews: Subviews, width: CGFloat) -> [Row] {
        var rows: [Row] = []
        var row = Row()
        for i in subviews.indices {
            let size = subviews[i].sizeThatFits(.unspecified)
            let w = min(size.width, width)
            if !row.indices.isEmpty, row.width + spacing + w > width {
                rows.append(row)
                row = Row(y: row.y + row.height + spacing)
            }
            row.width += (row.indices.isEmpty ? 0 : spacing) + w
            row.height = max(row.height, size.height)
            row.indices.append(i)
        }
        if !row.indices.isEmpty { rows.append(row) }
        return rows
    }
}

struct MasteryRing: View {
    let value: Double
    var size: CGFloat = 34
    var lineWidth: CGFloat = 4
    var showsLabel = true

    var body: some View {
        ZStack {
            Circle().stroke(Color.primary.opacity(0.1), lineWidth: lineWidth)
            Circle().trim(from: 0, to: max(0.001, value))
                .stroke(Theme.masteryColor(value), style: StrokeStyle(lineWidth: lineWidth, lineCap: .round))
                .rotationEffect(.degrees(-90))
            if showsLabel {
                Text("\(Int((value * 100).rounded()))")
                    .font(.system(size: size * 0.32, weight: .semibold, design: .rounded))
                    .monospacedDigit()
            }
        }
        .frame(width: size, height: size)
        .accessibilityLabel("Mastery \(Int((value * 100).rounded())) percent")
    }
}

struct LevelBadge: View {
    let level: Int

    var body: some View {
        HStack(spacing: 2) {
            ForEach(1...3, id: \.self) { i in
                RoundedRectangle(cornerRadius: 1.5)
                    .fill(i <= level ? Theme.accent : Color.primary.opacity(0.15))
                    .frame(width: 4, height: CGFloat(4 + i * 3))
            }
        }
        .frame(height: 13, alignment: .bottom)
        .accessibilityLabel("Difficulty level \(level) of 3")
    }
}

struct SectionHeader: View {
    let title: String
    var symbol: String?

    var body: some View {
        HStack(spacing: 6) {
            if let symbol { Image(systemName: symbol).foregroundStyle(Theme.accent) }
            Text(title).font(.headline)
        }
    }
}
