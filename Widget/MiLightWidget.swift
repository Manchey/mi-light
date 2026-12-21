import SwiftUI
import WidgetKit
import AppIntents

struct Entry: TimelineEntry {
    var date: Date
    var snapshot: Snapshot
    var selectedIDs: [String]? = nil
}
struct Provider: TimelineProvider {
    func placeholder(in context: Context) -> Entry { .init(date: Date(), snapshot: .init(devices: [], favorites: [], updated: Date())) }
    func getSnapshot(in context: Context, completion: @escaping (Entry) -> Void) { completion(.init(date: Date(), snapshot: .load())) }
    func getTimeline(in context: Context, completion: @escaping (Timeline<Entry>) -> Void) {
        let snapshot = Snapshot.load()
        Diagnostics.event("widget.timeline.loaded", ["kind": "favorites", "devices": String(snapshot.widgetDevices.count)])
        completion(.init(entries: [.init(date: Date(), snapshot: snapshot)], policy: .after(Date().addingTimeInterval(900))))
    }
}
struct WidgetView: View {
    @Environment(\.widgetFamily) private var family
    var snapshot: Snapshot
    var selectedIDs: [String]? = nil
    var body: some View {
        WidgetContent(family: family, snapshot: snapshot, selectedIDs: selectedIDs)
            .containerBackground(.fill.tertiary, for: .widget)
    }
}
struct MiLightWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "MiLightWidget", provider: Provider()) { WidgetView(snapshot: $0.snapshot) }
            .configurationDisplayName("Mi Light · 收藏设备")
            .description("自动显示收藏的米家设备")
            .supportedFamilies([.systemSmall, .systemMedium, .systemLarge])
    }
}


struct SelectedDevicesConfiguration: WidgetConfigurationIntent {
    static let title: LocalizedStringResource = "自选设备"
    static let description = IntentDescription("为每个小组件选择不同的米家设备。")

    @Parameter(title: "设备")
    var devices: [LightDeviceEntity]?
}

struct SelectedDevicesProvider: AppIntentTimelineProvider {
    func placeholder(in context: Context) -> Entry {
        .init(date: Date(), snapshot: .init(devices: [], favorites: [], updated: Date()))
    }

    func snapshot(for configuration: SelectedDevicesConfiguration, in context: Context) async -> Entry {
        entry(for: configuration)
    }

    func timeline(for configuration: SelectedDevicesConfiguration, in context: Context) async -> Timeline<Entry> {
        let entry = entry(for: configuration)
        Diagnostics.event("widget.timeline.loaded", ["kind": "selected", "devices": String(entry.snapshot.widgetDevices(selectedIDs: entry.selectedIDs ?? []).count)])
        return .init(entries: [entry], policy: .after(Date().addingTimeInterval(900)))
    }

    private func entry(for configuration: SelectedDevicesConfiguration) -> Entry {
        .init(date: Date(), snapshot: .load(), selectedIDs: configuration.devices?.map(\.id) ?? [])
    }
}

struct SelectedDevicesWidget: Widget {
    var body: some WidgetConfiguration {
        AppIntentConfiguration(kind: "MiLightSelectedWidget", intent: SelectedDevicesConfiguration.self,
                               provider: SelectedDevicesProvider()) { entry in
            WidgetView(snapshot: entry.snapshot, selectedIDs: entry.selectedIDs)
        }
        .configurationDisplayName("Mi Light · 自选设备")
        .description("独立选择要控制的设备。")
        .supportedFamilies([.systemSmall, .systemMedium, .systemLarge])
    }
}

@main
struct MiLightWidgets: WidgetBundle {
    var body: some Widget {
        MiLightWidget()
        SelectedDevicesWidget()
    }
}
