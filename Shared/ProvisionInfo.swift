import Foundation

/// Reads the signing profile: its expiration date (free Apple ID profiles last 7 days)
/// and the App Group the installer grants, used to share data with the complications.
enum ProvisionInfo {
    static let plist: [String: Any]? = {
        guard let url = Bundle.main.url(forResource: "embedded", withExtension: "mobileprovision"),
              let data = try? Data(contentsOf: url),
              let start = data.range(of: Data("<?xml".utf8)),
              let end = data.range(of: Data("</plist>".utf8)) else { return nil }
        let plistData = data.subdata(in: start.lowerBound..<end.upperBound)
        return try? PropertyListSerialization.propertyList(from: plistData, format: nil) as? [String: Any]
    }()

    static var expiration: Date? { plist?["ExpirationDate"] as? Date }

    static var appGroups: [String] {
        (plist?["Entitlements"] as? [String: Any])?["com.apple.security.application-groups"] as? [String] ?? []
    }

    static var hasHealthKit: Bool {
        (plist?["Entitlements"] as? [String: Any])?["com.apple.developer.healthkit"] as? Bool ?? false
    }

    static var daysLeft: Int? {
        guard let expiration else { return nil }
        return Calendar.current.dateComponents([.day], from: Date(), to: expiration).day
    }

    /// "Pulso 0.3.1 (16)", to check which version each device really has.
    static var version: String {
        let i = Bundle.main.infoDictionary ?? [:]
        return "Pulso \(i["CFBundleShortVersionString"] as? String ?? "?") (\(i["CFBundleVersion"] as? String ?? "?"))"
    }

    static var summary: String {
        guard let days = daysLeft else { return "Firma: sin perfil" }
        if days <= 0 { return "La firma vence hoy" }
        return days == 1 ? "La firma vence en 1 día" : "La firma vence en \(days) días"
    }
}
