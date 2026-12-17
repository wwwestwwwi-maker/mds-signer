import UIKit

/// Helpers to present system UI (share sheet, "save to Files", open URL).
enum Presenter {
    static var top: UIViewController? {
        let scenes = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }
        let scene = scenes.first(where: { $0.activationState == .foregroundActive }) ?? scenes.first
        var vc = scene?.windows.first(where: { $0.isKeyWindow })?.rootViewController
        while let p = vc?.presentedViewController { vc = p }
        return vc
    }

    static func share(_ url: URL) {
        let av = UIActivityViewController(activityItems: [url], applicationActivities: nil)
        if let pop = av.popoverPresentationController, let v = top?.view {
            pop.sourceView = v
            pop.sourceRect = CGRect(x: v.bounds.midX, y: v.bounds.midY, width: 0, height: 0)
            pop.permittedArrowDirections = []
        }
        top?.present(av, animated: true)
    }

    static func saveToFiles(_ url: URL) {
        let dp = UIDocumentPickerViewController(forExporting: [url], asCopy: true)
        top?.present(dp, animated: true)
    }

    static func open(_ url: URL) {
        UIApplication.shared.open(url, options: [:], completionHandler: nil)
    }
}
