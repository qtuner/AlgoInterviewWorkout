#if DEBUG
import UIKit

/// Debug-only helpers for the README screenshots.
/// `-windowSize 1440x900` fixes the Mac window's size; `-snapshot <path> <seconds>` saves the
/// window as a PNG after that many seconds (so no screen-recording permission is needed).
enum DebugCapture {
    @MainActor static func start() {
        let args = ProcessInfo.processInfo.arguments
        func value(after flag: String, _ offset: Int = 1) -> String? {
            guard let i = args.firstIndex(of: flag), args.indices.contains(i + offset) else { return nil }
            return args[i + offset]
        }
        Task { @MainActor in
            try? await Task.sleep(for: .seconds(0.3))
            if let size = value(after: "-windowSize")?.split(separator: "x").compactMap({ Double($0) }), size.count == 2 {
                for case let scene as UIWindowScene in UIApplication.shared.connectedScenes {
                    scene.sizeRestrictions?.minimumSize = CGSize(width: size[0], height: size[1])
                    scene.sizeRestrictions?.maximumSize = CGSize(width: size[0], height: size[1])
                }
            }
            guard let path = value(after: "-snapshot"), let seconds = value(after: "-snapshot", 2).flatMap(Double.init) else { return }
            try? await Task.sleep(for: .seconds(seconds))
            let windows = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.flatMap(\.windows)
            guard let window = windows.first(where: \.isKeyWindow) ?? windows.first else { return }
            let image = UIGraphicsImageRenderer(bounds: window.bounds).image { _ in
                window.drawHierarchy(in: window.bounds, afterScreenUpdates: true)
            }
            try? image.pngData()?.write(to: URL(fileURLWithPath: path))
        }
    }
}
#endif
