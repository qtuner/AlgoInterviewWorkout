import Foundation

enum AppPaths {
    /// Where this build keeps its files: Application Support/<bundle id>/. The Mac app isn't
    /// sandboxed, so naming the folder after the bundle id keeps two builds (say your own and a
    /// test build) from sharing or overwriting each other's progress.
    static var dataFolder: URL {
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        let dir = base.appendingPathComponent(Bundle.main.bundleIdentifier ?? "AlgoReps", isDirectory: true)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir
    }
}
