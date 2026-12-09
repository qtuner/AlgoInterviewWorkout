import SwiftUI

/// Everything written on the Grind list, kept for review before the interview: for each
/// problem, the code, Claude's verdict on each "What to say" step, its code review, and the
/// follow-up questions and answers. Unfinished work shows too.
struct GrindNotebookView: View {
    @Environment(AppModel.self) private var app
    @State private var copied = false
    @State private var coachError: String?

    private var days: [(title: String, ids: [String])] { GrindNotes.groups(app) }

    /// Every sitting, newest first: unfinished work and each marked attempt.
    private var sessions: [(id: String, date: Date, title: String, open: Bool)] {
        var out: [(id: String, date: Date, title: String, open: Bool)] = []
        for (id, r) in app.progress.data.grind {
            if let d = r.draft, !d.isEmpty { out.append((id, d.saved, "Session \(r.history.count + 1) · in progress\(d.rehearsal ? " · rehearsal" : "")", true)) }
            for (n, a) in r.history.enumerated() { out.append((id, a.date, "Session \(n + 1) · completed\(a.work.rehearsal ? " · rehearsal" : "")", false)) }
        }
        return out.sorted { $0.date > $1.date }
    }

    var body: some View {
        List {
            if !sessions.isEmpty {
                Section("Sessions, newest first") {
                    ForEach(Array(sessions.enumerated()), id: \.offset) { _, s in
                        NavigationLink {
                            GrindNoteView(problemID: s.id)
                        } label: {
                            HStack(spacing: 10) {
                                Image(systemName: s.open ? "pencil.circle.fill" : "checkmark.circle")
                                    .foregroundStyle(s.open ? Theme.accent : .secondary)
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(app.content.problem(s.id)?.problem.title ?? s.id)
                                    Text("\(s.date.formatted(date: .abbreviated, time: .shortened)) · \(s.title)")
                                        .font(.caption).foregroundStyle(.secondary)
                                }
                            }
                        }
                    }
                }
            }
            if days.isEmpty {
                Text("Nothing here yet. Your code, Claude's feedback and your questions are saved here as you work through the list.")
                    .foregroundStyle(.secondary)
            }
            ForEach(days, id: \.title) { title, ids in
                Section(title) {
                    ForEach(ids, id: \.self) { id in
                        NavigationLink {
                            GrindNoteView(problemID: id)
                        } label: {
                            VStack(alignment: .leading, spacing: 2) {
                                Text(app.content.problem(id)?.problem.title ?? id)
                                Text(summary(id)).font(.caption).foregroundStyle(.secondary)
                            }
                        }
                    }
                }
            }
        }
        .navigationTitle("Notebook")
        .toolbar {
            ToolbarItem(placement: .primaryAction) {
                Button {
                    UIPasteboard.general.string = GrindNotes.all(app)
                    copied = true
                } label: {
                    Label(copied ? "Copied" : "Copy all", systemImage: copied ? "checkmark" : "doc.on.doc")
                }
                .disabled(days.isEmpty)
            }
            if Coach.available {
                ToolbarItem(placement: .primaryAction) {
                    Button {
                        do { try Coach.open(notebook: GrindNotes.all(app), interviewDate: app.settings.interviewDate); coachError = nil }
                        catch { coachError = error.localizedDescription }
                    } label: {
                        Label("Analyze my mistakes", systemImage: "terminal")
                    }
                    .help("Opens Terminal with Claude Code to find your common mistakes, save an analysis and quiz you")
                    .disabled(days.isEmpty)
                }
            }
        }
        .overlay(alignment: .bottom) {
            if let coachError {
                Label(coachError, systemImage: "exclamationmark.triangle")
                    .font(.caption).foregroundStyle(Theme.bad).padding()
            }
        }
    }

    private func summary(_ id: String) -> String {
        guard let r = app.progress.data.grind[id] else { return "" }
        var parts: [String] = []
        if let last = r.history.last { parts.append(last.result.title) }
        if r.history.count > 1 { parts.append("\(r.history.count) attempts") }
        if r.draft?.isEmpty == false { parts.append("unfinished work saved") }
        return parts.joined(separator: " · ")
    }
}

/// One problem's notes: unfinished work first, then each attempt, newest first.
struct GrindNoteView: View {
    @Environment(AppModel.self) private var app
    let problemID: String
    /// Shown from inside the problem: no Continue buttons, it's already open.
    var readOnly = false
    @State private var continuing = false
    @State private var pendingWork: GrindWork?

    var body: some View {
        let entry = app.content.problem(problemID)
        let r = app.progress.data.grind[problemID]
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                if let p = entry?.problem {
                    VStack(alignment: .leading, spacing: 6) {
                        Text("\(p.difficulty)\(p.source.map { " · \($0)" } ?? "")")
                            .font(.caption).foregroundStyle(.secondary)
                        ProseText(p.prompt).font(.callout)
                    }
                    .card()
                }
                if let d = r?.draft, !d.isEmpty {
                    workView("Session \((r?.history.count ?? 0) + 1) · in progress\(d.rehearsal ? " · rehearsal" : "") · last saved \(d.saved.formatted(date: .abbreviated, time: .shortened))", d, draft: true)
                } else if !readOnly {
                    Button {
                        continuing = true
                    } label: {
                        Label("Start a fresh attempt", systemImage: "square.and.pencil")
                    }
                }
                ForEach(Array((r?.history ?? []).enumerated().reversed()), id: \.offset) { n, a in
                    workView("Session \(n + 1) · \(a.work.rehearsal ? "rehearsal" : "completed") \(a.date.formatted(date: .abbreviated, time: .shortened)) · \(max(1, a.seconds / 60)) min", a.work, draft: false)
                }
                if let p = entry?.problem {
                    DisclosureGroup("Reference solution") {
                        CodeBlock(code: p.code, size: 13, copyable: true).padding(.top, 6)
                        ProseText(p.insight).font(.callout)
                    }
                    .card()
                }
            }
            .textSelection(.enabled)
            .padding(16)
            .frame(maxWidth: 900, alignment: .leading)
            .frame(maxWidth: .infinity)
        }
        .background(Theme.page)
        .navigationTitle(entry?.problem.title ?? problemID)
        .navigationBarTitleDisplayMode(.inline)
        .navigationDestination(isPresented: $continuing) {
            GrindProblemView(problemID: problemID) { continuing = false }
        }
        .confirmationDialog("Replace your unfinished work?", isPresented: Binding(
            get: { pendingWork != nil }, set: { if !$0 { pendingWork = nil } }), titleVisibility: .visible) {
            Button("Replace it and continue", role: .destructive) {
                if let w = pendingWork { resume(w) }
                pendingWork = nil
            }
        } message: {
            Text("This problem already has unfinished work. Continuing an older attempt puts that attempt in the editor instead.")
        }
        .toolbar {
            ToolbarItem(placement: .primaryAction) {
                Button {
                    UIPasteboard.general.string = GrindNotes.problem(problemID, app)
                } label: {
                    Label("Copy", systemImage: "doc.on.doc")
                }
            }
        }
    }

    /// Puts this work in the editor (as the problem's unfinished work) and opens the problem.
    private func resume(_ w: GrindWork) {
        var copy = w
        copy.saved = .now
        app.progress.mutate { data in
            var rec = data.grind[problemID] ?? GrindRecord()
            rec.draft = copy
            data.grind[problemID] = rec
        }
        continuing = true
    }

    private func workView(_ title: String, _ w: GrindWork, draft: Bool) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text(title).font(.headline)
                Spacer()
                if !readOnly {
                Button {
                    if draft {
                        continuing = true
                    } else if let d = app.progress.data.grind[problemID]?.draft, !d.isEmpty {
                        pendingWork = w
                    } else {
                        resume(w)
                    }
                } label: {
                    Label("Continue", systemImage: "arrow.right.circle.fill")
                }
                .buttonStyle(.borderedProminent)
                .controlSize(.small)
                }
            }
            if w.rehearsal {
                Text("Rehearsal: the notes and code below are Claude's model answers, written to be read out loud, not your own work.")
                    .font(.caption).foregroundStyle(.secondary)
            }
            if !w.code.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                CodeBlock(code: w.code, size: 13, copyable: true)
            }
            ForEach(w.steps.keys.sorted(), id: \.self) { i in
                if let st = w.steps[i], i < GrindProblemView.talk.count {
                    VStack(alignment: .leading, spacing: 4) {
                        HStack(spacing: 6) {
                            if let v = st.verdict {
                                Image(systemName: v.symbol).foregroundStyle(v.color)
                            } else {
                                Image(systemName: "checkmark.circle.fill").foregroundStyle(Theme.good)
                            }
                            Text("\(i + 1). \(GrindProblemView.talk[i].title)").font(.subheadline.weight(.semibold))
                            if let m = st.model.flatMap(ClaudeModel.init(rawValue:)) {
                                Text(m.short).font(.caption2).foregroundStyle(.secondary)
                            }
                        }
                        if let f = st.feedback { RichText(text: f).font(.callout) }
                        if let say = st.suggestion {
                            Text("Try saying: \(say)").font(.callout.italic())
                        }
                        ForEach(Array(st.compare.enumerated()), id: \.offset) { _, r in
                            VStack(alignment: .leading, spacing: 2) {
                                Text("\(r.model.flatMap(ClaudeModel.init(rawValue:))?.short ?? "Earlier"): \(r.verdict?.word ?? "")")
                                    .font(.caption.weight(.semibold)).foregroundStyle(.secondary)
                                if let f = r.feedback { RichText(text: f).font(.callout).foregroundStyle(.secondary) }
                            }
                            .padding(.leading, 12)
                        }
                        qa(st.followUps)
                    }
                }
            }
            if let review = w.review {
                VStack(alignment: .leading, spacing: 4) {
                    HStack(spacing: 6) {
                        Label("Code review", systemImage: "sparkles").font(.subheadline.weight(.semibold))
                        if let m = w.reviewModel.flatMap(ClaudeModel.init(rawValue:)) {
                            Text(m.short).font(.caption2).foregroundStyle(.secondary)
                        }
                    }
                    RichText(text: review).font(.callout)
                    ForEach(Array(w.reviewCompare.enumerated()), id: \.offset) { _, r in
                        Text(r.model.flatMap(ClaudeModel.init(rawValue:))?.short ?? "Earlier")
                            .font(.caption.weight(.semibold)).foregroundStyle(.secondary)
                        RichText(text: r.feedback ?? "").font(.callout).foregroundStyle(.secondary)
                    }
                    qa(Array(w.reviewThread.dropFirst(2)))
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .card()
    }

    @ViewBuilder private func qa(_ messages: [ClaudeClient.Message]) -> some View {
        ForEach(Array(messages.enumerated()), id: \.offset) { _, m in
            if m.role == "user" {
                Text("Q: " + m.content.replacingOccurrences(of: FollowUpBox.marker, with: ""))
                    .font(.callout.weight(.semibold))
            } else {
                RichText(text: m.content).font(.callout).padding(.leading, 12)
            }
        }
    }
}

/// The notebook as plain text, for copying into a document to read before the interview.
enum GrindNotes {
    /// Problems with notes, grouped by the plan's days, then those picked from "All problems".
    static func groups(_ app: AppModel) -> [(title: String, ids: [String])] {
        let noted = { (id: String) in app.progress.data.grind[id]?.hasNotes == true }
        let days = app.grindDays
        var out: [(title: String, ids: [String])] = days.compactMap { day in
            let ids = day.problems.filter(noted)
            return ids.isEmpty ? nil : ("By day: \(day.label) · \(day.title)", ids)
        }
        let planned = Set(days.flatMap(\.problems))
        let others = app.content.problemsByTopic.flatMap(\.problems).map(\.id)
            .filter { !planned.contains($0) && noted($0) }
        if !others.isEmpty { out.append(("Other problems", others)) }
        return out
    }

    static func all(_ app: AppModel) -> String {
        groups(app).map { group in
            (["# \(group.title)"] + group.ids.map { problem($0, app) }).joined(separator: "\n\n")
        }
        .joined(separator: "\n\n")
    }

    static func problem(_ id: String, _ app: AppModel) -> String {
        guard let r = app.progress.data.grind[id] else { return "" }
        let title = app.content.problem(id)?.problem.title ?? id
        var out = ["## \(title)"]
        if let d = r.draft, !d.isEmpty { out.append(work("Session \(r.history.count + 1), in progress\(d.rehearsal ? ", rehearsal" : "")", d)) }
        for (n, a) in r.history.enumerated().reversed() {
            out.append(work("Session \(n + 1), \(a.work.rehearsal ? "rehearsal" : "completed") \(a.date.formatted(date: .abbreviated, time: .shortened)), \(max(1, a.seconds / 60)) min", a.work))
        }
        return out.joined(separator: "\n\n")
    }

    private static func work(_ title: String, _ w: GrindWork) -> String {
        var out = ["### \(title)"]
        if w.rehearsal {
            out.append("_Rehearsal: the notes and code are Claude's model answers to read out loud, not the learner's own work. Don't grade them as the learner's._")
        }
        if !w.code.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            out.append("```csharp\n\(w.code)\n```")
        }
        for i in w.steps.keys.sorted() where i < GrindProblemView.talk.count {
            guard let st = w.steps[i] else { continue }
            var s = "**\(i + 1). \(GrindProblemView.talk[i].title)**"
            if let v = st.verdict { s += ": \(v.word)" }
            if let m = st.model.flatMap(ClaudeModel.init(rawValue:)) { s += " (\(m.short))" }
            if let f = st.feedback { s += "\n\(f)" }
            if let say = st.suggestion { s += "\nTry saying: \(say)" }
            for r in st.compare {
                s += "\n(\(r.model.flatMap(ClaudeModel.init(rawValue:))?.short ?? "Earlier"): \(r.verdict?.word ?? "")) \(r.feedback ?? "")"
            }
            s += qa(st.followUps)
            out.append(s)
        }
        if let review = w.review {
            out.append("**Code review**\n\(review)" + qa(Array(w.reviewThread.dropFirst(2))))
        }
        return out.joined(separator: "\n\n")
    }

    private static func qa(_ messages: [ClaudeClient.Message]) -> String {
        messages.map { m in
            m.role == "user"
                ? "\n\nQ: " + m.content.replacingOccurrences(of: FollowUpBox.marker, with: "")
                : "\nA: " + m.content
        }
        .joined()
    }
}
