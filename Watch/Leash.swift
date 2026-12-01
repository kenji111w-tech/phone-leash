import SwiftUI
import WatchKit
import WatchConnectivity
import HealthKit
import CoreLocation
import WidgetKit

// 鳴らさない場所（家・職場など）
struct SafePlace: Codable, Identifiable, Hashable {
    var id = UUID()
    var name: String
    var lat: Double
    var lon: Double
    var radius: Double = 200   // m
    func contains(_ l: CLLocation) -> Bool { l.distance(from: CLLocation(latitude: lat, longitude: lon)) <= radius + l.horizontalAccuracy * 0.5 }
}

// Apple Watch 側：iPhone とつながっているかを数秒おきに確かめ、切れたら震わせる
final class Leash: NSObject, ObservableObject, WCSessionDelegate, HKWorkoutSessionDelegate, CLLocationManagerDelegate {
    enum Status: String { case idle, connected, checking, lost }
    @Published var status: Status = .idle { didSet { publishStatus() } }
    @Published var watching = false
    @Published var failCount = 0
    @Published var quietHere = false                  // いま鳴らさない場所にいる
    @Published var lastPlace: CLLocation?            // 最後に iPhone とつながっていた場所
    @Published var lastPlaceTime: Date?

    // 設定（Watch の中に保存）
    @Published var needFails: Int = UserDefaults.standard.object(forKey: "needFails") as? Int ?? 3 { didSet { UserDefaults.standard.set(needFails, forKey: "needFails") } }
    @Published var strength: Int = UserDefaults.standard.object(forKey: "strength") as? Int ?? 1 { didSet { UserDefaults.standard.set(strength, forKey: "strength") } }   // 0弱め 1ふつう 2強め
    @Published var buzzSeconds: Int = UserDefaults.standard.object(forKey: "buzzSeconds") as? Int ?? 60 { didSet { UserDefaults.standard.set(buzzSeconds, forKey: "buzzSeconds") } }
    @Published var places: [SafePlace] = [] { didSet { savePlaces() } }

    private var timer: Timer?
    private var buzzTimer: Timer?
    private let health = HKHealthStore()
    private var workout: HKWorkoutSession?
    private let loc = CLLocationManager()
    private var here: CLLocation?
    private var current: LeashEvent?

    override init() {
        super.init()
        if let d = UserDefaults.standard.data(forKey: "places"), let p = try? JSONDecoder().decode([SafePlace].self, from: d) { places = p }
        loc.delegate = self
        loc.desiredAccuracy = kCLLocationAccuracyHundredMeters
        loc.distanceFilter = 30
        if WCSession.isSupported() {
            WCSession.default.delegate = self
            WCSession.default.activate()
        }
        publishStatus()
    }

    // ---------- 見守りの開始・終了 ----------
    func start() {
        guard !watching else { return }
        watching = true; failCount = 0; status = .checking
        startWorkout()                                   // 画面を下ろしてもアプリを動かし続けるため
        loc.requestWhenInUseAuthorization()
        loc.startUpdatingLocation()
        timer?.invalidate()
        timer = Timer.scheduledTimer(withTimeInterval: 5, repeats: true) { [weak self] _ in self?.check() }
        check()
        WKInterfaceDevice.current().play(.start)
    }

    func stop() {
        watching = false; status = .idle
        timer?.invalidate(); timer = nil
        stopBuzz()
        loc.stopUpdatingLocation()
        workout?.end(); workout = nil
        WKInterfaceDevice.current().play(.stop)
    }

    // ---------- つながりの確認 ----------
    private func check() {
        guard watching else { return }
        let s = WCSession.default
        guard s.activationState == .activated, s.isReachable else { fail(); return }
        s.sendMessage(["ping": Date().timeIntervalSince1970], replyHandler: { [weak self] _ in
            DispatchQueue.main.async { self?.ok() }
        }, errorHandler: { [weak self] _ in
            DispatchQueue.main.async { self?.fail() }
        })
    }

    private func ok() {
        let wasLost = status == .lost
        failCount = 0; status = .connected
        if let h = here { lastPlace = h; lastPlaceTime = Date() }
        if wasLost {
            stopBuzz(); WKInterfaceDevice.current().play(.success)
            if var e = current { e.foundAt = Date(); sendEvent(e); current = nil }
        }
    }

    private func fail() {
        failCount += 1
        guard failCount >= needFails else { if status != .lost { status = .checking }; return }
        guard status != .lost else { return }
        // 鳴らさない場所にいるときは、静かに「離れている」とだけ表示する
        quietHere = here.map { h in places.contains { $0.contains(h) } } ?? false
        status = .lost
        current = LeashEvent(lostAt: Date(), lat: lastPlace?.coordinate.latitude, lon: lastPlace?.coordinate.longitude)
        if !quietHere { startBuzz() }
    }

    // ---------- 震わせる ----------
    private func startBuzz() {
        buzz()
        buzzTimer?.invalidate()
        let times = max(1, buzzSeconds / 3)
        var n = 1
        buzzTimer = Timer.scheduledTimer(withTimeInterval: 3, repeats: true) { [weak self] t in
            n += 1; self?.buzz(); if n >= times { t.invalidate() }
        }
    }
    private func buzz() {
        let d = WKInterfaceDevice.current()
        switch strength {
        case 0: d.play(.notification)
        case 2:
            d.play(.notification)
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) { d.play(.failure) }
            DispatchQueue.main.asyncAfter(deadline: .now() + 1.1) { d.play(.retry) }
            DispatchQueue.main.asyncAfter(deadline: .now() + 1.7) { d.play(.failure) }
        default:
            d.play(.notification)
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.6) { d.play(.failure) }
        }
    }
    func stopBuzz() { buzzTimer?.invalidate(); buzzTimer = nil }
    func testBuzz() { buzz() }

    // ---------- 鳴らさない場所 ----------
    func addPlaceHere(name: String) -> Bool {
        guard let h = here ?? loc.location else { loc.requestWhenInUseAuthorization(); loc.requestLocation(); return false }
        places.append(SafePlace(name: name, lat: h.coordinate.latitude, lon: h.coordinate.longitude))
        WKInterfaceDevice.current().play(.click)
        return true
    }
    func prepareLocation() { loc.requestWhenInUseAuthorization(); loc.requestLocation() }
    private func savePlaces() { if let d = try? JSONEncoder().encode(places) { UserDefaults.standard.set(d, forKey: "places") } }

    func locationManager(_ m: CLLocationManager, didUpdateLocations ls: [CLLocation]) {
        guard let l = ls.last else { return }
        DispatchQueue.main.async {
            self.here = l
            if self.status == .connected { self.lastPlace = l; self.lastPlaceTime = Date() }
        }
    }
    func locationManager(_ m: CLLocationManager, didFailWithError error: Error) {}

    // ---------- 記録を iPhone へ（つながり直してから届く） ----------
    private func sendEvent(_ e: LeashEvent) {
        guard WCSession.default.activationState == .activated else { return }
        WCSession.default.transferUserInfo(["event": e.dict])
    }

    // ---------- 文字盤へ知らせる ----------
    private func publishStatus() {
        Shared.defaults.set(status.rawValue, forKey: Shared.keyStatus)
        WidgetCenter.shared.reloadAllTimelines()
    }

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
