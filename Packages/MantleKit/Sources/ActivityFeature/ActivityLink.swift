import Foundation
import MantleSDK

/// `mantle://activity/post?id=build&title=Building&progress=0.4` and
/// `mantle://activity/end?id=build`.
enum ActivityLink: Equatable {
    case post(Activity)
    case end(String)

    init?(_ url: URL) {
        guard url.scheme?.lowercased() == "mantle", url.host() == "activity",
              let items = URLComponents(url: url, resolvingAgainstBaseURL: false)?.queryItems else { return nil }
        let values = Dictionary(items.compactMap { item in item.value.map { (item.name, $0) } }) { first, _ in first }
        guard let id = values["id"], !id.isEmpty else { return nil }
        switch url.path() {
        case "/post":
            guard let title = values["title"] else { return nil }
            var activity = Activity(id: id, title: title, subtitle: values["subtitle"], symbolName: values["symbol"] ?? "app.badge")
            if values["progress"] == "indeterminate" {
                activity.progress = .indeterminate
            } else if let fraction = values["progress"].flatMap(Double.init) {
                activity.progress = .determinate(fraction)
            } else if let seconds = values["countdown"].flatMap(Double.init), seconds.isFinite, seconds > 0 {
                activity.progress = .countdown(until: .now.addingTimeInterval(min(seconds, 86_400)))
            }
            activity.opensNotch = values["open"] == "yes"
            self = .post(activity)
        case "/end":
            self = .end(id)
        default:
            return nil
        }
    }
}

extension ActivityModule {
    private static let linkSource = "mantle-link"

    @discardableResult
    public func open(_ url: URL) -> Bool {
        switch ActivityLink(url) {
        case .post(let activity): return publish(activity, source: Self.linkSource) == nil
        case .end(let id): end(id, source: Self.linkSource)
        case nil: return false
        }
        return true
    }
}
