import UIKit

/// Presents the system share sheet directly from the top view controller.
///
/// Putting a `UIActivityViewController` inside a SwiftUI `.sheet` is unreliable:
/// on iPad the nested controller is shown as a popover, and iOS 15+ renders an
/// empty popover unless both `sourceView` and `sourceRect` are configured. A
/// direct presentation from the current top controller works on every layout.
@MainActor
enum SharePresenter {
    /// - Parameters:
    ///   - urls: Files to hand to the system share sheet.
    ///   - cleanupAfterDismissal: Delete the files after the share sheet closes.
    ///     Use this for one-off downloads in the temporary directory; keep it off
    ///     for files that are stored in Documents and should remain available.
    /// - Returns: `true` when the share sheet was presented.
    @discardableResult
    static func present(urls: [URL], cleanupAfterDismissal: Bool = false) -> Bool {
        guard !urls.isEmpty else { return false }
        guard let presenter = topViewController(),
              !(presenter is UIActivityViewController) else {
            BeansLogger.shared.log("分享面板未能弹出：没有可用的顶层界面", level: .debug)
            return false
        }

        let controller = UIActivityViewController(activityItems: urls, applicationActivities: nil)
        controller.completionWithItemsHandler = { _, _, _, _ in
            if cleanupAfterDismissal {
                cleanup(urls)
            }
        }

        // UIActivityViewController is a popover on iPad. It needs a real anchor
        // view AND a non-zero source rect; otherwise iPadOS 15+ shows a blank
        // popover (or drops the presentation entirely).
        presenter.loadViewIfNeeded()
        let sourceView = presenter.view!
        if let popover = controller.popoverPresentationController {
            popover.sourceView = sourceView
            popover.sourceRect = CGRect(
                x: sourceView.bounds.midX,
                y: sourceView.bounds.midY,
                width: 1,
                height: 1
            )
            popover.permittedArrowDirections = []
        }

        presenter.present(controller, animated: true, completion: nil)
        BeansLogger.shared.log("系统分享面板已弹出：\(urls.count) 个文件", level: .debug)
        return true
    }

    private nonisolated static func cleanup(_ urls: [URL]) {
        let fileManager = FileManager.default
        for url in urls {
            try? fileManager.removeItem(at: url)
        }
    }

    private static func topViewController() -> UIViewController? {
        let scenes = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }
        let activeScenes = scenes.filter { $0.activationState == .foregroundActive }
        let windows = (activeScenes.isEmpty ? scenes : activeScenes)
            .flatMap { $0.windows }
            .filter { !$0.isHidden && $0.windowLevel == .normal }
        guard let window = windows.first(where: { $0.isKeyWindow }) ?? windows.first else {
            return nil
        }

        var top = window.rootViewController
        while let presented = top?.presentedViewController {
            top = presented
        }
        return top
    }
}
