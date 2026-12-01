import SwiftUI
import WatchConnectivity

// iPhone 側：Apple Watch からの「つながってる？」に返事をするだけ
final class PhoneLink: NSObject, ObservableObject, WCSessionDelegate {
    @Published var watchPaired = false
    @Published var watchAppInstalled = false
    @Published var lastPing: Date?

    override init() {
        super.init()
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

    private func refresh(_ s: WCSession) {
        DispatchQueue.main.async {
            self.watchPaired = s.isPaired
            self.watchAppInstalled = s.isWatchAppInstalled
        }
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
                    Section("使い方") {
                        Text("1. Apple Watch で「置き忘れ防止」を開き、「見守りを始める」を押します。")
                        Text("2. iPhone から離れて通信が切れると、Watch がブルッと震えて知らせます。")
                        Text("3. 同じ Wi-Fi の中では、離れても通信が切れないことがあります。")
                        Text("このアプリ（iPhone 側）は開いていなくても動きます。")
                    }
                }
                .navigationTitle("置き忘れ防止")
            }
        }
    }
}
