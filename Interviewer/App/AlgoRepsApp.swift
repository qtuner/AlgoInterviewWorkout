import SwiftUI

@main
struct AlgoRepsApp: App {
    @State private var app: AppModel

    init() {
        #if DEBUG
        let args = ProcessInfo.processInfo.arguments
        // UI tests start from a clean slate.
        if args.contains("-resetProgress") {
            try? FileManager.default.removeItem(at: ProgressStore.defaultURL)
        }
        if args.contains("-keychainSelfTest") {
            // Save, read back and delete a dummy value; result goes to a temp file.
            let ok = KeychainStore.write("selftest-value-123", account: "selftest")
            let back = KeychainStore.read(account: "selftest")
            KeychainStore.write(nil, account: "selftest")
            let line = "ok=\(ok) status=\(KeychainStore.lastSaveStatus) readBack=\(back ?? "nil") gone=\(KeychainStore.read(account: "selftest") == nil)\n"
            try? line.write(toFile: NSTemporaryDirectory() + "algoreps-keychain-test.txt", atomically: true, encoding: .utf8)
        }
        if args.contains("-cliSelfTest") {
            // One tiny call through Claude Code, plain and with a schema; result to a temp file.
            Task.detached {
                var line = "path=\(ClaudeCLI.path ?? "nil")\n"
                let start = Date()
                do {
                    let a = try await ClaudeCLI.complete(system: "You are terse.", messages: [
                        .init(role: "user", content: "Say hi"), .init(role: "assistant", content: "Hi."),
                        .init(role: "user", content: "Reply with exactly: GOOD")],
                        model: .haiku, effort: "low", schema: nil)
                    line += "plain=\(a) secs=\(Date().timeIntervalSince(start))\n"
                    let b = try await ClaudeCLI.complete(system: "You are terse.", messages: [
                        .init(role: "user", content: "Give verdict GOOD")], model: .haiku, effort: "low",
                        schema: ["type": "object", "properties": ["verdict": ["type": "string"]],
                                 "required": ["verdict"], "additionalProperties": false])
                    line += "schema=\(b)\n"
                } catch { line += "error=\(error.localizedDescription)\n" }
                try? line.write(toFile: NSTemporaryDirectory() + "algoreps-cli-test.txt", atomically: true, encoding: .utf8)
            }
        }
        #endif
        let model = AppModel()
        #if DEBUG
        if args.contains("-resetProgress") {
            // Keep UI tests independent of today's date: always twelve days to go.
            model.progress.mutate {
                $0.settings.interviewDate = Calendar.current.date(byAdding: .day, value: 12, to: .now)
            }
        }
        if let i = args.firstIndex(of: "-demoSession"), args.indices.contains(i + 1) {
            model.startDemo(topicID: args[i + 1])
        }
        if let i = args.firstIndex(of: "-demoQuestion"), args.indices.contains(i + 1) {
            model.startDemo(questionID: args[i + 1])
        }
        #endif
        _app = State(initialValue: model)
        #if DEBUG
        DebugCapture.start()
        #endif
    }

    var body: some Scene {
        WindowGroup {
            RootView()
                .environment(app)
                .tint(Theme.accent)
                .dynamicTypeSize(Self.textSize(app.settings.textSize))
        }
    }

    /// The Dynamic Type size for the text-size setting; 0 leaves the system's own size.
    static func textSize(_ index: Int) -> DynamicTypeSize {
        let sizes: [DynamicTypeSize] = [.large, .xLarge, .xxLarge, .xxxLarge,
                                        .accessibility1, .accessibility2, .accessibility3]
        return sizes[min(max(index, 0), sizes.count - 1)]
    }
}

struct RootView: View {
    @Environment(AppModel.self) private var app
    @AppStorage("showAllTabs") private var showAllTabs = false

    /// On the Mac the app is for grinding problems, so the other tabs stay out of the way
    /// unless turned back on from the Grind menu.
    private var grindOnly: Bool { ProcessInfo.processInfo.isMacCatalystApp && !showAllTabs }

    var body: some View {
        @Bindable var app = app
        TabView {
            Tab("Grind", systemImage: "hammer.fill") {
                GrindHomeView()
            }
            if !grindOnly {
                Tab("Today", systemImage: "bolt.fill") {
                    NavigationStack { TodayView() }
                }
                Tab("Learn", systemImage: "book.fill") {
                    NavigationStack { LearnView() }
                }
                Tab("Write", systemImage: "keyboard") {
                    NavigationStack { WriteHomeView() }
                }
                Tab("Drills", systemImage: "dumbbell.fill") {
                    NavigationStack { DrillsView() }
                }
                Tab("Progress", systemImage: "chart.bar.fill") {
                    NavigationStack { StatsView() }
                }
            }
        }
        .fullScreenCover(item: $app.session) { session in
            SessionView(session: session)
                .environment(app)
                .tint(Theme.accent)
        }
    }
}
