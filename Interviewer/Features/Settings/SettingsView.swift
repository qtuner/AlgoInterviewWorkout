import SwiftUI
import UserNotifications

/// Local "time for a spurt" nudges spread across the chosen hours.
enum Reminders {
    static let messages = [
        "A small C# refresher or a quick review?",
        "Swap one scroll for one spurt.",
        "Your weakest pattern is waiting. Quick spurt?",
        "A few reps now beats an hour later.",
        "Due reviews are ready. Two minutes.",
        "Name the pattern, state the complexity. Quick round?",
    ]

    /// Times of day (hour, minute) for `count` nudges centred in equal slices of the window.
    static func times(start: Int, end: Int, count: Int) -> [(hour: Int, minute: Int)] {
        let span = Double(max(1, end - start)) * 60
        return (0..<max(0, count)).map { i in
            let minutes = Double(start) * 60 + span * (Double(i) + 0.5) / Double(count)
            return (Int(minutes) / 60 % 24, Int(minutes) % 60)
        }
    }

    /// Replaces all scheduled nudges. Returns false if notifications are not permitted.
    @discardableResult
    static func apply(_ settings: AppSettings) async -> Bool {
        let center = UNUserNotificationCenter.current()
        center.removeAllPendingNotificationRequests()
        guard settings.remindersOn else { return true }
        guard (try? await center.requestAuthorization(options: [.alert, .sound])) == true else { return false }
        let slots = times(start: settings.reminderStartHour, end: settings.reminderEndHour,
                          count: settings.reminderCount)
        for (i, slot) in slots.enumerated() {
            let content = UNMutableNotificationContent()
            content.title = "AlgoReps"
            content.body = messages[i % messages.count]
            content.sound = .default
            let trigger = UNCalendarNotificationTrigger(
                dateMatching: DateComponents(hour: slot.hour, minute: slot.minute), repeats: true)
            try? await center.add(UNNotificationRequest(identifier: "spurt-\(i)", content: content, trigger: trigger))
        }
        return true
    }
}

struct SettingsView: View {
    @Environment(AppModel.self) private var app
    @Environment(\.dismiss) private var dismiss
    @State private var keyError: String?

    @State private var keyDraft = ""
    @State private var confirmReset = false
    @State private var notificationsDenied = false

    private var settings: AppSettings { app.settings }

    private func binding<T>(_ keyPath: WritableKeyPath<AppSettings, T>, reschedule: Bool = false) -> Binding<T> {
        Binding(
            get: { app.settings[keyPath: keyPath] },
            set: { value in
                app.progress.mutate { $0.settings[keyPath: keyPath] = value }
                if reschedule { applyReminders() }
            })
    }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    Toggle("Think before showing choices", isOn: binding(\.thinkFirst))
                    Picker("Questions per drill", selection: binding(\.spurtSize)) {
                        Text("3 (about a minute)").tag(3)
                        Text("5 (about 2 minutes)").tag(5)
                        Text("10 (about 5 minutes)").tag(10)
                    }
                } header: {
                    Text("Spurts")
                } footer: {
                    Text("Every answer is saved as you go, so you can stop a spurt at any point.")
                }

                if let plan = app.content.plan {
                    Section {
                        if settings.interviewDate == nil {
                            Button("Set your interview date") {
                                app.setInterviewDate(Calendar.current.date(byAdding: .day, value: 14, to: .now))
                            }
                        } else {
                            DatePicker("Interview", selection: Binding(
                                get: { settings.interviewDate ?? .now },
                                set: { app.setInterviewDate($0) }))
                            Button("Clear the date", role: .destructive) { app.setInterviewDate(nil) }
                        }
                        Stepper("Aim for \(settings.dailySpurts) spurts a day",
                                value: binding(\.dailySpurts), in: AppSettings.dailySpurtsRange)
                        Toggle("Study in interview-priority order", isOn: binding(\.followPlan))
                    } header: {
                        Text("Interview plan")
                    } footer: {
                        Text("With the priority order on, lessons are taught most-reported first. Off, they follow the Learn tab's order. The last \(plan.reviewDays) days before the interview are kept for review.")
                    }
                }

                Section {
                    VStack(alignment: .leading, spacing: 10) {
                        HStack {
                            Text("Text size")
                            Spacer()
                            Text(AppSettings.textSizeNames[min(max(settings.textSize, 0), AppSettings.textSizeNames.count - 1)])
                                .foregroundStyle(.secondary)
                        }
                        HStack(spacing: 12) {
                            Image(systemName: "textformat.size.smaller").foregroundStyle(.secondary)
                            Slider(value: Binding(
                                get: { Double(settings.textSize) },
                                set: { v in app.progress.mutate { $0.settings.textSize = Int(v.rounded()) } }),
                                in: Double(AppSettings.textSizeRange.lowerBound)...Double(AppSettings.textSizeRange.upperBound),
                                step: 1)
                                .accessibilityLabel("Text size")
                                .accessibilityIdentifier("settingsTextSize")
                            Image(systemName: "textformat.size.larger").foregroundStyle(.secondary)
                        }
                        Text("Every word in the app, code included, grows with this. Code size below scales the code on top of it.")
                            .font(.caption).foregroundStyle(.secondary)
                    }
                    VStack(alignment: .leading, spacing: 10) {
                        HStack {
                            Text("Code size")
                            Spacer()
                            Text("\(Int((settings.codeScale * 100).rounded()))%")
                                .monospacedDigit().foregroundStyle(.secondary)
                        }
                        HStack(spacing: 12) {
                            Image(systemName: "textformat.size.smaller").foregroundStyle(.secondary)
                            Slider(value: binding(\.codeScale), in: AppSettings.codeScaleRange, step: 0.1)
                                .accessibilityLabel("Code size")
                            Image(systemName: "textformat.size.larger").foregroundStyle(.secondary)
                        }
                        CodeBlock(code: "for (int r = 0; r < a.Length; r++) {\n    sum += a[r];\n    if (r >= k) sum -= a[r - k];\n}")
                    }
                    Toggle("Wrap long code lines", isOn: binding(\.wrapCode))
                } header: {
                    Text("Reading")
                } footer: {
                    Text("Code and text also follow the iPhone's Text Size setting (Settings > Display & Brightness > Text Size). With wrapping off, long lines scroll sideways instead.")
                }

                Section {
                    Toggle("Nudge me through the day", isOn: binding(\.remindersOn, reschedule: true))
                    if settings.remindersOn {
                        Stepper("\(settings.reminderCount) a day", value: binding(\.reminderCount, reschedule: true), in: 1...8)
                        Picker("From", selection: binding(\.reminderStartHour, reschedule: true)) {
                            ForEach(5..<settings.reminderEndHour, id: \.self) { Text(hourLabel($0)).tag($0) }
                        }
                        Picker("Until", selection: binding(\.reminderEndHour, reschedule: true)) {
                            ForEach((settings.reminderStartHour + 1)...23, id: \.self) { Text(hourLabel($0)).tag($0) }
                        }
                    }
                    if notificationsDenied {
                        Text("Notifications are turned off for AlgoReps. Enable them in the Settings app.")
                            .font(.footnote).foregroundStyle(Theme.bad)
                    }
                } header: {
                    Text("Reminders")
                }

                if ClaudeCLI.path != nil {
                    Section {
                        Picker("Run checks with", selection: binding(\.useClaudeCode)) {
                            Text("Claude Code (your Claude plan)").tag(true)
                            Text("API key (pay per call)").tag(false)
                        }
                    } header: {
                        Text("Where Claude runs")
                    } footer: {
                        Text("Claude Code is installed on this Mac. Through it, checks count against your Claude plan's usage limits instead of costing API credits. Each check takes a second or two longer.")
                    }
                }

                Section {
                    if app.hasAPIKey {
                        Label("API key saved", systemImage: "checkmark.seal.fill")
                            .foregroundStyle(Theme.good)
                        Button("Remove key", role: .destructive) { app.setClaudeKey(nil) }
                    } else {
                        SecureField("sk-ant-...", text: $keyDraft)
                            .textInputAutocapitalization(.never)
                            .autocorrectionDisabled()
                        Button("Save key") {
                            if app.setClaudeKey(keyDraft) {
                                keyDraft = ""
                                keyError = nil
                            } else {
                                keyError = "Couldn't save the key to the Keychain (error \(KeychainStore.lastSaveStatus)). Your typing is kept; try again, or tell Claude this number."
                            }
                        }
                        .disabled(keyDraft.trimmingCharacters(in: .whitespaces).count < 20)
                        if let keyError {
                            Label(keyError, systemImage: "exclamationmark.triangle")
                                .font(.caption).foregroundStyle(Theme.bad)
                        }
                    }
                    Picker("Model", selection: binding(\.model)) {
                        ForEach(ClaudeModel.allCases) { Text($0.title).tag($0.rawValue) }
                    }
                } header: {
                    Text("Claude")
                } footer: {
                    Text("Optional. Unlocks Ask Claude on every explanation, lesson and problem, the Explain it back drill, and fresh AI-written questions. The key stays on this device (the Keychain on iPhone; on the Mac, a file only your user can read) and requests go straight to api.anthropic.com; usage is billed to your Anthropic account.")
                }

                Section {
                    LabeledContent("Topics", value: "\(app.content.orderedTopics.count)")
                    LabeledContent("Questions", value: "\(app.content.allQuestions.count)")
                    LabeledContent("Worked problems", value: "\(app.content.allProblems.count)")
                } header: {
                    Text("Content")
                }

                Section {
                    Button("Reset all progress", role: .destructive) { confirmReset = true }
                }
            }
            .navigationTitle("Settings")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() } }
            }
            .confirmationDialog("Erase all answers, levels and streaks?", isPresented: $confirmReset,
                                titleVisibility: .visible) {
                Button("Reset progress", role: .destructive) { app.progress.reset() }
            } message: {
                Text("This cannot be undone. Your settings and API key are kept.")
            }
        }
    }

    private func hourLabel(_ hour: Int) -> String {
        let h = hour % 12 == 0 ? 12 : hour % 12
        return "\(h) \(hour < 12 ? "AM" : "PM")"
    }

    private func applyReminders() {
        Task {
            let allowed = await Reminders.apply(app.settings)
            notificationsDenied = !allowed
            if !allowed {
                app.progress.mutate { $0.settings.remindersOn = false }
            }
        }
    }
}
