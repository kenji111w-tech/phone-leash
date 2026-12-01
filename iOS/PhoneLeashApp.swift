import SwiftUI
import WatchConnectivity
import MapKit

// iPhone 側：Apple Watch からの「つながってる？」に返事をし、置き忘れの記録を受け取って見せる
final class PhoneLink: NSObject, ObservableObject, WCSessionDelegate {
    @Published var watchPaired = false
    @Published var watchAppInstalled = false
    @Published var lastPing: Date?
    @Published var events: [LeashEvent] = []

    override init() {
        super.init()
        if let d = UserDefaults.standard.data(forKey: "events"), let e = try? JSONDecoder().decode([LeashEvent].self, from: d) { events = e }
        if WCSession.isSupported() {
            WCSession.default.delegate = self
            WCSession.default.activate()
        }
    }

    func session(_ session: WCSession, activationDidCompleteWith state: WCSessionActivationState, error: Error?) { refresh(session) }
    func sessionWatchStateDidChange(_ session: WCSession) { refresh(session) }
    func sessionDidBecomeInactive(_ session: WCSession) {}
    func sessionDidDeactivate(_ session: WCSession) { session.activate() }

    func session(_ session: WCSession, didReceiveMessage message: [String: Any], replyHandler: @escaping ([String: Any]) -> Void) {
        replyHandler(["pong": Date().timeIntervalSince1970])
        DispatchQueue.main.async { self.lastPing = Date() }
    }

    func session(_ session: WCSession, didReceiveUserInfo userInfo: [String: Any] = [:]) {
        guard let d = userInfo["event"] as? [String: Any], let e = LeashEvent(dict: d) else { return }
        DispatchQueue.main.async {
            self.events.insert(e, at: 0)
            if self.events.count > 100 { self.events.removeLast(self.events.count - 100) }
            self.save()
        }
    }

    func delete(at offsets: IndexSet) { events.remove(atOffsets: offsets); save() }
    private func save() { if let d = try? JSONEncoder().encode(events) { UserDefaults.standard.set(d, forKey: "events") } }

    private func refresh(_ s: WCSession) {
        DispatchQueue.main.async {
            self.watchPaired = s.isPaired
            self.watchAppInstalled = s.isWatchAppInstalled
        }
    }
}

struct EventRow: View {
    let e: LeashEvent
    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(e.lostAt.formatted(date: .abbreviated, time: .shortened) + " に離れました").font(.headline)
            if let f = e.foundAt {
                let m = Int(f.timeIntervalSince(e.lostAt) / 60)
                Text("\(m)分後につながり直しました").font(.subheadline).foregroundStyle(.secondary)
            }
            if let lat = e.lat, let lon = e.lon {
                let c = CLLocationCoordinate2D(latitude: lat, longitude: lon)
                Map(initialPosition: .region(MKCoordinateRegion(center: c, latitudinalMeters: 400, longitudinalMeters: 400))) {
                    Marker("iPhone を置いた場所", systemImage: "iphone", coordinate: c)
                }
                .frame(height: 140).clipShape(RoundedRectangle(cornerRadius: 10))
            }
        }
        .padding(.vertical, 4)
    }
}

@main
struct PhoneLeashApp: App {
    @StateObject private var link = PhoneLink()
    var body: some Scene {
        WindowGroup {
            NavigationStack {
                List {
                    Section("つながり") {
                        LabeledContent("Apple Watch", value: link.watchPaired ? "ペアリング済み" : "見つかりません")
                        LabeledContent("Watch のアプリ", value: link.watchAppInstalled ? "入っています" : "入っていません")
                        if let t = link.lastPing {
                            LabeledContent("最後の確認", value: t.formatted(date: .omitted, time: .standard))
                        }
                    }
                    Section("置き忘れの記録") {
                        if link.events.isEmpty { Text("まだありません").foregroundStyle(.secondary) }
                        ForEach(link.events) { EventRow(e: $0) }
                            .onDelete { link.delete(at: $0) }
                    }
                    Section("使い方") {
                        Text("1. Apple Watch で「置き忘れ防止」を開き、「見守りを始める」を押します。文字盤にのせると、たたくだけで始められます。")
                        Text("2. iPhone から離れて通信が切れると、Watch が震えて知らせます。最後につながっていた場所も Watch で見られます。")
                        Text("3. 家や職場を「鳴らさない場所」に登録すると、そこでは震えません。")
                        Text("4. 同じ Wi-Fi の中では、離れても通信が切れないことがあります。")
                        Text("このアプリ（iPhone 側）は開いていなくても動きます。")
                    }
                }
                .navigationTitle("置き忘れ防止")
            }
        }
    }
}
