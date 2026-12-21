import SwiftUI
import WidgetKit
import AppIntents

struct Entry: TimelineEntry {
    var date: Date
    var snapshot: Snapshot
}
struct Provider: TimelineProvider {
    func placeholder(in context: Context) -> Entry { .init(date: Date(), snapshot: .init(devices: [], favorites: [], updated: Date())) }
    func getSnapshot(in context: Context, completion: @escaping (Entry) -> Void) { completion(.init(date: Date(), snapshot: .load())) }
    func getTimeline(in context: Context, completion: @escaping (Timeline<Entry>) -> Void) {
        completion(.init(entries: [.init(date: Date(), snapshot: .load())], policy: .after(Date().addingTimeInterval(900))))
    }
}
struct WidgetView: View {
    @Environment(\.widgetFamily) private var family
    var snapshot: Snapshot
    var body: some View {
        WidgetContent(family: family, snapshot: snapshot)
            .containerBackground(.fill.tertiary, for: .widget)
    }
}
@main
struct MiLightWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "MiLightWidget", provider: Provider()) { WidgetView(snapshot: $0.snapshot) }
            .configurationDisplayName("Mi Light")
            .description("常用米家设备快捷控制")
            .supportedFamilies([.systemSmall, .systemMedium, .systemLarge])
    }
}
