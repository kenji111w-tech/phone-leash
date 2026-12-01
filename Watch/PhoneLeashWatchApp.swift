import SwiftUI
import WatchKit
import WatchConnectivity
import HealthKit

// Apple Watch 側：iPhone とつながっているかを数秒おきに確かめ、切れたら震わせる
final class Leash: NSObject, ObservableObject, WCSessionDelegate, HKWorkoutSessionDelegate {
    enum Status { case idle, connected, checking, lost }
    @Published var status: Status = .idle
    @Published var watching = false
    @Published var failCount = 0
    // 何回続けて切れたら知らせるか（5秒ごとに確認）
    @Published var needFails: Int = (UserDefaults.standard.object(forKey: "needFails") as? Int) ?? 3 {
        didSet { UserDefaults.standard.set(needFails, forKey: "needFails") }
    }

    private var timer: Timer?
    private var buzzTimer: Timer?
    private let health = HKHealthStore()
    private var workout: HKWorkoutSession?

    override init() {
        super.init()
        if WCSession.isSupported() {
            WCSession.default.delegate = self
            WCSession.default.activate()
        }
    }

    // ---------- 見守りの開始・終了 ----------
    func start() {
        watching = true; failCount = 0; status = .checking
        startWorkout()                                   // 画面を下ろしてもアプリを動かし続けるため
        timer?.invalidate()
        timer = Timer.scheduledTimer(withTimeInterval: 5, repeats: true) { [weak self] _ in self?.check() }
        check()
        WKInterfaceDevice.current().play(.start)
    }

    func stop() {
        watching = false; status = .idle
        timer?.invalidate(); timer = nil
        stopBuzz()
        workout?.end(); workout = nil
        WKInterfaceDevice.current().play(.stop)
    }

    // ---------- つながりの確認 ----------
    private func check() {
        guard watching else { return }
        let s = WCSession.default
        guard s.activationState == .activated, s.isReachable else { fail(); return }
        // 念のため、iPhone に返事をもらって確かめる
        s.sendMessage(["ping": Date().timeIntervalSince1970], replyHandler: { [weak self] _ in
            DispatchQueue.main.async { self?.ok() }
        }, errorHandler: { [weak self] _ in
            DispatchQueue.main.async { self?.fail() }
        })
    }

    private func ok() {
        let wasLost = status == .lost
        failCount = 0; status = .connected
        if wasLost { stopBuzz(); WKInterfaceDevice.current().play(.success) }
    }

    private func fail() {
        failCount += 1
        if failCount >= needFails {
            if status != .lost { status = .lost; startBuzz() }
        } else if status != .lost {
            status = .checking
        }
    }

    // ---------- 震わせる ----------
    private func startBuzz() {
        buzz()
        buzzTimer?.invalidate()
        // 気づくまで、しばらく何度も震わせる（約1分）
        var n = 0
        buzzTimer = Timer.scheduledTimer(withTimeInterval: 3, repeats: true) { [weak self] t in
            n += 1; self?.buzz(); if n >= 20 { t.invalidate() }
        }
    }
    private func buzz() {
        let d = WKInterfaceDevice.current()
        d.play(.notification)
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.6) { d.play(.failure) }
    }
    func stopBuzz() { buzzTimer?.invalidate(); buzzTimer = nil }

    // ---------- ワークアウト扱いで動かし続ける ----------
    private func startWorkout() {
        guard HKHealthStore.isHealthDataAvailable(), workout == nil else { return }
        let type = HKObjectType.workoutType()
        health.requestAuthorization(toShare: [type], read: []) { [weak self] _, _ in
            DispatchQueue.main.async {
                guard let self, self.watching, self.workout == nil else { return }
                let conf = HKWorkoutConfiguration()
                conf.activityType = .other
                conf.locationType = .unknown
                do {
                    let w = try HKWorkoutSession(healthStore: self.health, configuration: conf)
                    w.delegate = self
                    w.startActivity(with: Date())
                    self.workout = w
                } catch { /* 動かし続けられなくても、画面を開いている間は見守る */ }
            }
        }
    }
    func workoutSession(_ s: HKWorkoutSession, didChangeTo to: HKWorkoutSessionState, from: HKWorkoutSessionState, date: Date) {}
    func workoutSession(_ s: HKWorkoutSession, didFailWithError error: Error) {}

    // ---------- WCSession ----------
    func session(_ session: WCSession, activationDidCompleteWith state: WCSessionActivationState, error: Error?) {}
    func sessionReachabilityDidChange(_ session: WCSession) {
        DispatchQueue.main.async {
            guard self.watching else { return }
            if session.isReachable { self.check() } else { self.fail() }
        }
    }
}

struct ContentView: View {
    @EnvironmentObject var leash: Leash
    var color: Color {
        switch leash.status {
        case .idle: return .gray
        case .connected: return .green
        case .checking: return .yellow
        case .lost: return .red
        }
    }
    var label: String {
        switch leash.status {
        case .idle: return "見守りは止まっています"
        case .connected: return "iPhone とつながっています"
        case .checking: return "確かめています…"
        case .lost: return "iPhone から離れています！"
        }
    }
    var body: some View {
        ScrollView {
            VStack(spacing: 10) {
                Image(systemName: leash.status == .lost ? "iphone.slash" : "iphone")
                    .font(.system(size: 40)).foregroundStyle(color)
                Text(label).font(.headline).multilineTextAlignment(.center).foregroundStyle(color)
                if leash.watching {
                    if leash.status == .lost {
                        Button("止める（気づいた）") { leash.stopBuzz() }.tint(.red)
                    }
                    Button("見守りを終える") { leash.stop() }
                } else {
                    Button("見守りを始める") { leash.start() }.tint(.green)
                }
                Picker("知らせるまで", selection: $leash.needFails) {
                    Text("約10秒").tag(2)
                    Text("約15秒").tag(3)
                    Text("約30秒").tag(6)
                }
                Text("見守り中は電池の減りが早くなります。").font(.footnote).foregroundStyle(.secondary)
            }
        }
    }
}

@main
struct PhoneLeashWatchApp: App {
    @StateObject private var leash = Leash()
    var body: some Scene {
        WindowGroup { ContentView().environmentObject(leash) }
    }
}
