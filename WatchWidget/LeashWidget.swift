import WidgetKit
import SwiftUI

// 文字盤のコンプリケーション：見守り中かどうかを表示し、たたくとアプリが開いて見守りを始める
struct LeashEntry: TimelineEntry { let date: Date; let status: String }

struct LeashProvider: TimelineProvider {
    func placeholder(in context: Context) -> LeashEntry { LeashEntry(date: Date(), status: "idle") }
    func getSnapshot(in context: Context, completion: @escaping (LeashEntry) -> Void) { completion(entry()) }
    func getTimeline(in context: Context, completion: @escaping (Timeline<LeashEntry>) -> Void) {
        completion(Timeline(entries: [entry()], policy: .never))   // Watch のアプリが変わるたびに更新する
    }
    private func entry() -> LeashEntry { LeashEntry(date: Date(), status: Shared.defaults.string(forKey: Shared.keyStatus) ?? "idle") }
}

struct LeashWidgetView: View {
    @Environment(\.widgetFamily) var family
    let entry: LeashEntry
    var icon: String { entry.status == "lost" ? "iphone.slash" : entry.status == "idle" ? "iphone" : "iphone.radiowaves.left.and.right" }
    var color: Color { entry.status == "lost" ? .red : entry.status == "idle" ? .gray : .green }
    var text: String { entry.status == "lost" ? "離れています" : entry.status == "idle" ? "見守りオフ" : "見守り中" }
    var body: some View {
        switch family {
        case .accessoryRectangular:
            HStack { Image(systemName: icon).foregroundStyle(color); Text(text) }
        case .accessoryInline:
            Label(text, systemImage: icon)
        default:
            ZStack { AccessoryWidgetBackground(); Image(systemName: icon).font(.title3).foregroundStyle(color) }
        }
    }
}

@main
struct LeashWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "LeashWidget", provider: LeashProvider()) { e in
            LeashWidgetView(entry: e).widgetURL(Shared.startURL).containerBackground(.clear, for: .widget)
        }
        .configurationDisplayName("置き忘れ防止")
        .description("見守り中かどうかを表示します。たたくと見守りを始めます。")
        .supportedFamilies([.accessoryCircular, .accessoryRectangular, .accessoryInline, .accessoryCorner])
    }
}
