import Foundation

// Watch のアプリと文字盤（ウィジェット）と iPhone で共有する決まりごと
enum Shared {
    static let appGroup = "group.com.kenji111w.phoneleash"
    static let keyStatus = "status"          // "idle" / "connected" / "checking" / "lost"
    static var defaults: UserDefaults { UserDefaults(suiteName: appGroup) ?? .standard }
    static let startURL = URL(string: "phoneleash://start")!
}

// 置き忘れの記録（Watch で作り、つながり直したら iPhone へ送る）
struct LeashEvent: Codable, Identifiable, Hashable {
    var id = UUID()
    var lostAt: Date
    var foundAt: Date?
    var lat: Double?
    var lon: Double?

    var dict: [String: Any] {
        var d: [String: Any] = ["id": id.uuidString, "lostAt": lostAt.timeIntervalSince1970]
        if let f = foundAt { d["foundAt"] = f.timeIntervalSince1970 }
        if let lat, let lon { d["lat"] = lat; d["lon"] = lon }
        return d
    }
    init(lostAt: Date, foundAt: Date? = nil, lat: Double? = nil, lon: Double? = nil) {
        self.lostAt = lostAt; self.foundAt = foundAt; self.lat = lat; self.lon = lon
    }
    init?(dict d: [String: Any]) {
        guard let t = d["lostAt"] as? Double else { return nil }
        id = UUID(uuidString: d["id"] as? String ?? "") ?? UUID()
        lostAt = Date(timeIntervalSince1970: t)
        if let f = d["foundAt"] as? Double { foundAt = Date(timeIntervalSince1970: f) }
        lat = d["lat"] as? Double; lon = d["lon"] as? Double
    }
}
