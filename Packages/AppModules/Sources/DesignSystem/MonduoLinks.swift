import Foundation

/// Pages on the website, in the language the app is shown in.
public enum MonduoLinks {
    public static var privacyPolicy: URL {
        page(turkish: "gizlilik", english: "en/privacy")
    }

    /// How to reach us, also from inside the app (App Review Guideline 1.5).
    public static var support: URL {
        page(turkish: "destek", english: "en/support")
    }

    private static func page(turkish: String, english: String) -> URL {
        let isTurkish = Bundle.module.preferredLocalizations.first == "tr"
        guard let site = URL(string: "https://monduoapp.com") else {
            preconditionFailure("The website address is a valid URL")
        }
        return site.appending(path: isTurkish ? turkish : english)
    }
}
