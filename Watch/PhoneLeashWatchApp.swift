import SwiftUI
import MapKit

struct ContentView: View {
    @EnvironmentObject var leash: Leash
    var color: Color {
        switch leash.status {
        case .idle: return .gray
        case .connected: return .green
        case .checking: return .yellow
        case .lost: return leash.quietHere ? .orange : .red
        }
    }
    var label: String {
        switch leash.status {
        case .idle: return "見守りは止まっています"
        case .connected: return "iPhone とつながっています"
        case .checking: return "確かめています…"
        case .lost: return leash.quietHere ? "iPhone から離れています（鳴らさない場所）" : "iPhone から離れています！"
        }
    }
    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 10) {
                    Image(systemName: leash.status == .lost ? "iphone.slash" : "iphone")
                        .font(.system(size: 40)).foregroundStyle(color)
                    Text(label).font(.headline).multilineTextAlignment(.center).foregroundStyle(color)
                    if leash.watching {
                        if leash.status == .lost {
                            Button("震えを止める") { leash.stopBuzz() }.tint(.red)
                            if leash.lastPlace != nil {
                                NavigationLink("最後につながっていた場所") { LastPlaceView() }
                            }
                            Text("iPhone を鳴らすには「デバイスを探す」アプリを開きます。").font(.footnote).foregroundStyle(.secondary)
                        }
                        Button("見守りを終える") { leash.stop() }
                    } else {
                        Button("見守りを始める") { leash.start() }.tint(.green)
                    }
                    NavigationLink("鳴らさない場所") { PlacesView() }
                    NavigationLink("設定") { SettingsView() }
                    Text("見守り中は電池の減りが早くなります。").font(.footnote).foregroundStyle(.secondary)
                }
            }
            .navigationTitle("置き忘れ防止")
        }
    }
}

struct LastPlaceView: View {
    @EnvironmentObject var leash: Leash
    var body: some View {
        if let p = leash.lastPlace {
            VStack {
                Map(initialPosition: .region(MKCoordinateRegion(center: p.coordinate, latitudinalMeters: 300, longitudinalMeters: 300))) {
                    Marker("iPhone", systemImage: "iphone", coordinate: p.coordinate)
                }
                if let t = leash.lastPlaceTime { Text(t.formatted(date: .omitted, time: .shortened) + " ごろ").font(.footnote) }
            }
        } else {
            Text("場所が分かりません")
        }
    }
}

struct PlacesView: View {
    @EnvironmentObject var leash: Leash
    @State private var msg = ""
    var body: some View {
        List {
            Section {
                ForEach(["家", "職場", "その他"], id: \.self) { name in
                    Button("いる場所を「\(name)」に登録") {
                        msg = leash.addPlaceHere(name: name) ? "「\(name)」を登録しました" : "場所を調べています。少し待ってからもう一度押してください"
                    }
                }
                if !msg.isEmpty { Text(msg).font(.footnote).foregroundStyle(.secondary) }
            } footer: {
                Text("登録した場所（半径200m）では、離れても震えません。")
            }
            Section("登録した場所") {
                if leash.places.isEmpty { Text("まだありません").foregroundStyle(.secondary) }
                ForEach(leash.places) { p in Text(p.name) }
                    .onDelete { leash.places.remove(atOffsets: $0) }
            }
        }
        .navigationTitle("鳴らさない場所")
        .onAppear { leash.prepareLocation() }
    }
}

struct SettingsView: View {
    @EnvironmentObject var leash: Leash
    var body: some View {
        List {
            Picker("知らせるまで", selection: $leash.needFails) {
                Text("約10秒").tag(2)
                Text("約15秒").tag(3)
                Text("約30秒").tag(6)
            }
            Picker("震えの強さ", selection: $leash.strength) {
                Text("弱め").tag(0)
                Text("ふつう").tag(1)
                Text("強め").tag(2)
            }
            Picker("震える長さ", selection: $leash.buzzSeconds) {
                Text("30秒").tag(30)
                Text("1分").tag(60)
                Text("3分").tag(180)
            }
            Button("震えをためす") { leash.testBuzz() }
        }
        .navigationTitle("設定")
    }
}

@main
struct PhoneLeashWatchApp: App {
    @StateObject private var leash = Leash()
    var body: some Scene {
        WindowGroup {
            ContentView().environmentObject(leash)
                .onOpenURL { url in if url.host == "start" { leash.start() } }   // 文字盤からたたいたとき
        }
    }
}
