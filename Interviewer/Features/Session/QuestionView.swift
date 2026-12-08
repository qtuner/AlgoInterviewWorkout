import SwiftUI

/// Renders any question kind. While `revealed` is false it edits `draft`;
/// afterwards it shows what was picked against the right answer.
struct QuestionView: View {
    let item: SessionItem
    @Binding var draft: Draft
    let revealed: Bool

    var thinkingFirst = false

    private var q: Question { item.question }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            ProseText(q.prompt)
                .font(.body.weight(.medium))
            switch q.kind {
            case .choice, .multi:
                if let code = q.code { CodeBlock(code: code) }
                if !thinkingFirst {
                    OptionsView(item: item, draft: $draft, revealed: revealed)
                }
            case .cloze:
                ClozeView(item: item, draft: $draft, revealed: revealed, thinkingFirst: thinkingFirst)
            case .order:
                if let code = q.code { CodeBlock(code: code) }
                OrderView(item: item, draft: $draft, revealed: revealed)
            case .bugline:
                BugLineView(item: item, draft: $draft, revealed: revealed)
            }
            if thinkingFirst {
                Text(q.kind == .cloze ? "Try filling the blanks from memory." : "Think of your answer, then reveal the choices.")
                    .font(.callout).foregroundStyle(.secondary)
            }
        }
    }
}

// MARK: - Choice / multi

private struct OptionsView: View {
    let item: SessionItem
    @Binding var draft: Draft
    let revealed: Bool

    private var q: Question { item.question }
    private var isMulti: Bool { q.kind == .multi }
    private var correct: Set<Int> { isMulti ? Set(q.answers ?? []) : Set([q.answer].compactMap { $0 }) }

    private func isSelected(_ i: Int) -> Bool { isMulti ? draft.multi.contains(i) : draft.choice == i }

    var body: some View {
        VStack(spacing: 10) {
            ForEach(Array(item.optionOrder.enumerated()), id: \.element) { position, i in
                Button {
                    guard !revealed else { return }
                    Haptics.tap()
                    if isMulti {
                        if draft.multi.contains(i) { draft.multi.remove(i) } else { draft.multi.insert(i) }
                    } else {
                        draft.choice = i
                    }
                } label: {
                    row(i)
                }
                .buttonStyle(.plain)
                .disabled(revealed)
                .accessibilityIdentifier("option-\(position)")
            }
        }
    }

    private func row(_ i: Int) -> some View {
        let selected = isSelected(i)
        let right = correct.contains(i)
        let tint: Color = revealed ? (right ? Theme.good : (selected ? Theme.bad : .secondary)) : (selected ? Theme.accent : .secondary)
        let highlighted = revealed ? (right || selected) : selected
        let icon: String = {
            if revealed {
                if right { return "checkmark.circle.fill" }
                return selected ? "xmark.circle.fill" : (isMulti ? "square" : "circle")
            }
            if isMulti { return selected ? "checkmark.square.fill" : "square" }
            return selected ? "largecircle.fill.circle" : "circle"
        }()
        return HStack(alignment: .top, spacing: 12) {
            Image(systemName: icon)
                .font(.title3)
                .foregroundStyle(tint)
                .padding(.top, 1)
            if q.optionsAreCode == true {
                CodeBody(q.options![i], size: Theme.rowCodeSize)
            } else {
                ProseText(q.options![i]).font(.callout)
            }
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(highlighted ? tint.opacity(0.12) : Theme.card,
                    in: RoundedRectangle(cornerRadius: 14, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .strokeBorder(highlighted ? tint : Color.primary.opacity(0.08), lineWidth: highlighted ? 1.5 : 1)
        )
        .opacity(revealed && !highlighted ? 0.6 : 1)
        .contentShape(Rectangle())
    }
}

// MARK: - Cloze

private struct ClozeView: View {
    let item: SessionItem
    @Binding var draft: Draft
    let revealed: Bool
    private var codeFont = CodeFont()
    let thinkingFirst: Bool

    init(item: SessionItem, draft: Binding<Draft>, revealed: Bool, thinkingFirst: Bool) {
        self.thinkingFirst = thinkingFirst
        self.item = item
        _draft = draft
        self.revealed = revealed
    }

    private var q: Question { item.question }
    private var blanks: [Blank] { q.blanks ?? [] }

    private var displays: [BlankDisplay] {
        blanks.enumerated().map { i, blank in
            let pick = draft.cloze.indices.contains(i) ? draft.cloze[i] : nil
            let text = pick.map { blank.options[$0] }
            if revealed {
                return BlankDisplay(text: text ?? blank.options[blank.answer],
                                    state: pick == blank.answer ? .correct : .wrong)
            }
            if i == draft.activeBlank { return BlankDisplay(text: text, state: .active) }
            return BlankDisplay(text: text, state: text == nil ? .empty : .filled)
        }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            ClozeCode(code: q.code ?? "", blanks: displays)
            if !revealed, !thinkingFirst, blanks.indices.contains(draft.activeBlank) {
                if blanks.count > 1 {
                    HStack(spacing: 8) {
                        ForEach(blanks.indices, id: \.self) { i in
                            let active = i == draft.activeBlank
                            Button {
                                draft.activeBlank = i
                            } label: {
                                HStack(spacing: 4) {
                                    Text("Blank \(i + 1)")
                                    if draft.cloze[i] != nil { Image(systemName: "checkmark") }
                                }
                                .font(.footnote.weight(.semibold))
                                .padding(.horizontal, 12).padding(.vertical, 7)
                                .background(active ? Theme.accent : Theme.card, in: Capsule())
                                .foregroundStyle(active ? .white : .primary)
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }
                let b = draft.activeBlank
                FlowLayout(spacing: 8) {
                    ForEach(Array(item.blankOrders[b].enumerated()), id: \.element) { position, opt in
                        let chosen = draft.cloze[b] == opt
                        Button {
                            Haptics.tap()
                            draft.cloze[b] = opt
                            // Move on to the next unfilled blank, if any.
                            if let next = blanks.indices.first(where: { draft.cloze[$0] == nil }) {
                                draft.activeBlank = next
                            }
                        } label: {
                            Text(blanks[b].options[opt])
                                .font(CSharp.font(codeFont.size(14)))
                                .padding(.horizontal, 14).padding(.vertical, 11)
                                .background(chosen ? Theme.accent.opacity(0.15) : Theme.card,
                                            in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                                .overlay(
                                    RoundedRectangle(cornerRadius: 10, style: .continuous)
                                        .strokeBorder(chosen ? Theme.accent : Color.primary.opacity(0.1), lineWidth: chosen ? 1.5 : 1)
                                )
                        }
                        .buttonStyle(.plain)
                        .accessibilityIdentifier("blankOption-\(position)")
                    }
                }
            }
        }
    }
}

// MARK: - Order

private struct OrderView: View {
    let item: SessionItem
    @Binding var draft: Draft
    let revealed: Bool

    private var lines: [String] { item.question.lines ?? [] }
    private var remaining: [Int] { item.linePool.filter { !draft.order.contains($0) } }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            VStack(spacing: 6) {
                ForEach(Array(draft.order.enumerated()), id: \.offset) { pos, lineIndex in
                    // Compared by text, as the grader does.
                    let ok = lines.indices.contains(pos)
                        && Grader.normalized(lines[pos]) == Grader.normalized(lines[lineIndex])
                    Button {
                        guard !revealed else { return }
                        Haptics.tap()
                        draft.order.remove(at: pos)
                    } label: {
                        lineRow(lines[lineIndex], number: pos + 1,
                                tint: revealed ? (ok ? Theme.good : Theme.bad) : Theme.accent, filled: true)
                    }
                    .buttonStyle(.plain)
                    .disabled(revealed)
                }
                if !revealed, draft.order.count < lines.count {
                    // One slot for the next line; showing every empty slot pushed the
                    // choices off screen.
                    RoundedRectangle(cornerRadius: 10, style: .continuous)
                        .strokeBorder(Theme.accent.opacity(0.45), style: StrokeStyle(lineWidth: 1, dash: [4, 4]))
                        .frame(minHeight: 44)
                        .overlay(alignment: .leading) {
                            Text("Line \(draft.order.count + 1) of \(lines.count)")
                                .font(.caption.weight(.semibold))
                                .foregroundStyle(Theme.accent).padding(.leading, 12)
                        }
                }
            }
            if !revealed, !remaining.isEmpty {
                Text(draft.order.isEmpty ? "Tap the lines in the right order" : "Tap a placed line to take it back")
                    .font(.footnote).foregroundStyle(.secondary)
                VStack(spacing: 6) {
                    ForEach(Array(remaining.enumerated()), id: \.element) { position, lineIndex in
                        Button {
                            Haptics.tap()
                            draft.order.append(lineIndex)
                        } label: {
                            lineRow(lines[lineIndex], number: nil, tint: .secondary, filled: false)
                        }
                        .buttonStyle(.plain)
                        .accessibilityIdentifier("poolLine-\(position)")
                    }
                }
            }
        }
    }

    private func lineRow(_ line: String, number: Int?, tint: Color, filled: Bool) -> some View {
        HStack(spacing: 10) {
            if let number {
                Text("\(number)")
                    .font(.caption.weight(.bold)).monospacedDigit()
                    .foregroundStyle(.white)
                    .frame(width: 20, height: 20)
                    .background(tint, in: Circle())
            }
            CodeLine(line: line)
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 6)
        .frame(minHeight: 44)
        .background(filled ? tint.opacity(0.1) : Theme.card, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .strokeBorder(filled ? tint.opacity(0.6) : Color.primary.opacity(0.1), lineWidth: 1)
        )
        .contentShape(Rectangle())
    }
}

// MARK: - Bug line

private struct BugLineView: View {
    let item: SessionItem
    @Binding var draft: Draft
    let revealed: Bool

    private var q: Question { item.question }

    var body: some View {
        VStack(spacing: 0) {
            ForEach(Array(q.codeLines.enumerated()), id: \.offset) { i, line in
                let number = i + 1
                let selected = draft.bugLine == number
                let isBug = q.bugLine == number
                let tint: Color? = revealed
                    ? (isBug ? Theme.good : (selected ? Theme.bad : nil))
                    : (selected ? Theme.accent : nil)
                Button {
                    guard !revealed else { return }
                    Haptics.tap()
                    draft.bugLine = number
                } label: {
                    HStack(spacing: 8) {
                        Text("\(number)")
                            .font(.system(.caption2, design: .monospaced))
                            .foregroundStyle(tint ?? Color.secondary)
                            .frame(width: 20, alignment: .trailing)
                        CodeLine(line: line)
                        if revealed, isBug {
                            Image(systemName: "ladybug.fill").font(.caption).foregroundStyle(Theme.good)
                        } else if revealed, selected {
                            Image(systemName: "xmark").font(.caption.weight(.bold)).foregroundStyle(Theme.bad)
                        }
                    }
                    .padding(.horizontal, 10)
                    .padding(.vertical, 4)
                    .frame(minHeight: 44)
                    .background((tint ?? .clear).opacity(0.16))
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .disabled(revealed)
                .accessibilityIdentifier("codeLine-\(number)")
            }
        }
        .padding(.vertical, 6)
        .background(Theme.codeBackground, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
        .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
    }
}
