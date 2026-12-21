import SwiftUI
import Charts

struct EnvironmentPanel: View {
    var model: Model
    var devices: [Device]
    var query: String
    var compact: Bool

    private struct Reading: Identifiable {
        var device: Device
        var control: Control
        var metric: EnvironmentMetric
        var id: String { EnvironmentHistory.key(device: device, control: control) }
    }

    private var readings: [Reading] {
        devices.sorted { ($0.home, $0.room, $0.name) < ($1.home, $1.room, $1.name) }.flatMap { device in
            device.environmentControls.compactMap { control in
                guard let metric = control.environmentMetric,
                      query.isEmpty || model.snapshot.displayName(device).localizedCaseInsensitiveContains(query)
                        || device.room.localizedCaseInsensitiveContains(query)
                        || metric.title().localizedCaseInsensitiveContains(query) else { return nil }
                return Reading(device: device, control: control, metric: metric)
            }
        }
    }

    var body: some View {
        GeometryReader { geometry in
            let padding: CGFloat = compact ? 14 : 20
            let width = max(1, geometry.size.width - 2 * padding)
            let columns = compact ? 1 : max(1, Int((width + 12) / 292))
            let cardWidth = max(1, (width - CGFloat(columns - 1) * 12) / CGFloat(columns))
            let items = readings
            ScrollView {
                VStack(alignment: .leading, spacing: 12) {
                    if let message = model.environmentHistoryError {
                        Label(message, systemImage: "exclamationmark.circle").font(.caption).foregroundStyle(.secondary)
                    }
                    if items.isEmpty {
                        ContentUnavailableView(query.isEmpty ? "暂无环境数据" : "没有匹配的环境数据",
                                               systemImage: "sensor.fill",
                                               description: Text("同步支持环境读数的米家设备后自动显示。"))
                            .frame(maxWidth: .infinity).padding(.top, 24)
                    } else {
                        HStack {
                            Text("近 24 小时").font(.headline)
                            Spacer()
                            Text("每 5 分钟采样").font(.caption).foregroundStyle(.secondary)
                        }
                        ForEach(0..<((items.count + columns - 1) / columns), id: \.self) { row in
                            let start = row * columns
                            let end = min(start + columns, items.count)
                            HStack(alignment: .top, spacing: 12) {
                                ForEach(items[start..<end]) { reading in
                                    card(reading).frame(width: cardWidth)
                                }
                                Spacer(minLength: 0)
                            }
                        }
                    }
                }.padding(.horizontal, padding).padding(.vertical, 8)
            }
        }
    }

    private func card(_ reading: Reading) -> some View {
        let samples = model.environmentHistory.samples(device: reading.device, control: reading.control,
                                                       since: Date().addingTimeInterval(-24 * 3600))
        let current = reading.device.online ? reading.control.number : nil
        return VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .center, spacing: 8) {
                Image(systemName: reading.metric.symbol)
                    .font(.system(size: 18, weight: .medium))
                    .foregroundStyle(.secondary).frame(width: 28)
                VStack(alignment: .leading, spacing: 3) {
                    Text(reading.metric.title()).font(.system(size: 13, weight: .semibold))
                    Text(model.snapshot.displayName(reading.device) == reading.device.name
                         ? "\(reading.device.room) · \(reading.device.name)" : model.snapshot.displayName(reading.device))
                        .font(.caption).foregroundStyle(.secondary).lineLimit(1)
                }
                Spacer()
                if let current {
                    Text(current.formatted(.number.precision(.fractionLength(0...1)).grouping(.never)))
                        .font(.system(size: compact ? 22 : 27, weight: .semibold))
                        .monospacedDigit()
                    Text(reading.control.environmentUnit.trimmingCharacters(in: .whitespaces))
                        .font(.caption).foregroundStyle(.secondary)
                } else {
                    Text(reading.device.online ? "暂不可用" : "离线").font(.caption).foregroundStyle(.secondary)
                }
            }
            if samples.count >= 2 {
                Chart {
                    ForEach(Array(EnvironmentHistory.segments(samples).enumerated()), id: \.offset) { index, segment in
                        ForEach(segment) { sample in
                            if segment.count == 1 {
                                PointMark(x: .value("时间", sample.date), y: .value("读数", sample.value))
                                    .foregroundStyle(.orange)
                            } else {
                                LineMark(x: .value("时间", sample.date), y: .value("读数", sample.value),
                                         series: .value("连续采样", index))
                                    .interpolationMethod(.linear)
                                    .foregroundStyle(.orange)
                            }
                        }
                    }
                }
                .chartYScale(domain: .automatic(includesZero: false))
                .chartXAxis { AxisMarks(values: .automatic(desiredCount: 3)) { _ in AxisGridLine(); AxisValueLabel(format: .dateTime.hour().minute()) } }
                .chartYAxis { AxisMarks(values: .automatic(desiredCount: compact ? 2 : 3)) }
                .frame(height: compact ? 62 : 108)
                .accessibilityLabel("\(reading.metric.title()) 最近 24 小时趋势")
            } else {
                Text("正在积累历史数据")
                    .font(.caption).foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity, minHeight: compact ? 35 : 65, alignment: .center)
            }
        }
        .padding(12)
        .background(Color(nsColor: .controlBackgroundColor).opacity(compact ? 0.72 : 1),
                    in: RoundedRectangle(cornerRadius: 13))
    }
}
