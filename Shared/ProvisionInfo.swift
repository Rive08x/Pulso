import Foundation

/// Reads the signing profile's expiration date (free Apple ID profiles last 7 days)
/// so the app can warn before it stops opening.
enum ProvisionInfo {
    static var expiration: Date? {
        guard let url = Bundle.main.url(forResource: "embedded", withExtension: "mobileprovision"),
              let data = try? Data(contentsOf: url),
              let start = data.range(of: Data("<?xml".utf8)),
              let end = data.range(of: Data("</plist>".utf8)) else { return nil }
        let plistData = data.subdata(in: start.lowerBound..<end.upperBound)
        guard let plist = try? PropertyListSerialization.propertyList(from: plistData, format: nil) as? [String: Any] else {
            return nil
        }
        return plist["ExpirationDate"] as? Date
    }

    static var daysLeft: Int? {
        guard let expiration else { return nil }
        return Calendar.current.dateComponents([.day], from: Date(), to: expiration).day
    }

    static var summary: String {
        guard let days = daysLeft else { return "Firma: sin perfil" }
        if days <= 0 { return "La firma vence hoy" }
        return days == 1 ? "La firma vence en 1 día" : "La firma vence en \(days) días"
    }
}
