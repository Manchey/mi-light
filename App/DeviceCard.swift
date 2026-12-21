import SwiftUI
import MijiaCore

private extension Device {
    var isOn: Bool { online && power?.boolean == true }
    var stateTitle: String {
        if !online { return "离线" }
        if power?.boolean == true { return "开启" }
        if power?.boolean == false { return "关闭" }
        return "在线"
    }
    var summary: String {
        let preferred = ["brightness", "target-temperature", "pm2.5-density", "electric-power"]
        for name in preferred {
            if let control = controls.first(where: { $0.name == name }), let number = control.number {
                return "\(control.displayTitle) \(control.displayValue(number))"
            }
        }
        return ""
    }
}

private struct DeviceGlyph: View {
    var device: Device
    var model: Model
    var compact = false
    var body: some View {
        Image(systemName: model.snapshot.deviceIcon(device))
            .font(.system(size: compact ? 17 : 22, weight: .medium))
            .foregroundStyle(device.isOn ? Color.orange : .secondary)
            .frame(width: compact ? 32 : 42, height: compact ? 32 : 42)
            .background(device.isOn ? Color.orange.opacity(0.14) : Color.primary.opacity(0.065), in: RoundedRectangle(cornerRadius: compact ? 8 : 11))
    }
}

private struct DevicePowerToggle: View {
    var device: Device
    var model: Model
    var body: some View {
        if let control = device.power, control.writable, let on = control.boolean {
            Toggle("\(device.name) 电源", isOn: Binding(get: { on }, set: { value in
                Task { try? await model.set(deviceID: device.id, controlID: control.id, value: .bool(value)) }
            }))
            .toggleStyle(.switch).labelsHidden().tint(.orange)
            .disabled(model.busy || !device.online)
            .help(on ? "关闭设备" : "开启设备")
        } else {
            Image(systemName: "minus.circle").foregroundStyle(.tertiary).help("电源不可用")
        }
    }
}

private struct FavoriteButton: View {
    var device: Device
    var model: Model
    var body: some View {
        let favorite = model.snapshot.favorites.contains(device.id)
        Button { model.favorite(device.id) } label: {
            Image(systemName: favorite ? "star.fill" : "star")
                .foregroundStyle(favorite ? Color.orange : .secondary).frame(width: 25, height: 24)
        }.buttonStyle(.borderless).help(favorite ? "取消收藏" : "收藏到小组件")
            .accessibilityLabel("\(favorite ? "取消收藏" : "收藏") \(device.name)")
    }
}

struct DeviceCard: View {
    var device: Device
    var model: Model
    var compact: Bool
    var expanded: Bool
    var rowControls: Int
    var toggleExpanded: () -> Void
    var showRoom = false
    var editIcon: (() -> Void)? = nil

    private var controls: [Control] { device.controls.filter { $0.id != device.power?.id } }
    private var canExpand: Bool { compact && !controls.isEmpty }
    private var visibleControls: Int { compact ? (expanded ? controls.count : 0) : rowControls }

    private var glyph: some View {
        Group {
            if let editIcon {
                Button(action: editIcon) { DeviceGlyph(device: device, model: model, compact: compact) }
                    .buttonStyle(.plain).help("更改设备图标").accessibilityLabel("更改图标 \(device.name)")
            } else {
                DeviceGlyph(device: device, model: model, compact: compact)
            }
        }
    }

    private var title: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(device.name).font(.system(size: compact ? 13 : 14, weight: .semibold)).lineLimit(1)
            HStack(spacing: 5) {
                Circle().fill(device.isOn ? Color.orange : Color.secondary).frame(width: 6, height: 6)
                Text(device.stateTitle).font(.caption).foregroundStyle(device.isOn ? Color.orange : .secondary)
                if showRoom {
                    Text("· \(device.room)").font(.caption2).foregroundStyle(.secondary).lineLimit(1)
                }
                if compact && !expanded && !device.summary.isEmpty && device.online {
                    Text("· \(device.summary)").font(.caption2).foregroundStyle(.secondary).lineLimit(1)
                }
            }
        }.frame(maxWidth: .infinity, alignment: .leading).contentShape(Rectangle())
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 9) {
                glyph
                if canExpand {
                    Button(action: toggleExpanded) { title }.buttonStyle(.plain)
                        .help(expanded ? "收起设备控制" : "展开设备控制")
                } else { title }
                FavoriteButton(device: device, model: model)
                DevicePowerToggle(device: device, model: model).controlSize(compact ? .small : .regular)
                if canExpand {
                    Button(action: toggleExpanded) {
                        Image(systemName: expanded ? "chevron.up" : "chevron.down")
                            .font(.system(size: 11, weight: .semibold)).frame(width: 16, height: 24)
                    }.buttonStyle(.plain).foregroundStyle(.secondary)
                        .accessibilityLabel("\(expanded ? "收起" : "展开") \(device.name) 控制")
                } else if compact {
                    Color.clear.frame(width: 16, height: 24)
                }
            }.frame(height: compact ? 34 : 42)
            if expanded && !controls.isEmpty {
                Divider().padding(.vertical, 7)
                ForEach(controls) { control in
                    propertyRow(control).frame(height: 31)
                }
            }
            Spacer(minLength: 0)
        }
        .padding(compact ? 9 : 12)
        .frame(maxWidth: .infinity)
        .frame(height: (compact ? 54 : 70) + (visibleControls > 0 ? 15 + CGFloat(visibleControls) * 31 : 0), alignment: .top)
        .background {
            if compact {
                device.isOn ? Color.orange.opacity(0.065) : Color.clear
            } else {
                RoundedRectangle(cornerRadius: 13).fill(Color(nsColor: .controlBackgroundColor))
            }
        }
        .overlay {
            if !compact {
                RoundedRectangle(cornerRadius: 13).strokeBorder(device.isOn ? Color.orange.opacity(0.45) : Color.primary.opacity(0.09))
            }
        }
    }

    @ViewBuilder private func propertyRow(_ control: Control) -> some View {
        HStack(spacing: 12) {
            Text(control.displayTitle).font(.caption).foregroundStyle(.secondary).lineLimit(1)
            Spacer(minLength: 8)
            if let on = control.boolean, control.writable {
                Toggle(control.displayTitle, isOn: Binding(get: { on }, set: { value in
                    Task { try? await model.set(deviceID: device.id, controlID: control.id, value: .bool(value)) }
                })).toggleStyle(.switch).labelsHidden().disabled(model.busy || !device.online)
            } else if let n = control.number {
                if let options = control.options, control.writable {
                    Picker(control.displayTitle, selection: Binding(get: { Int(n) }, set: { value in
                        Task { try? await model.set(deviceID: device.id, controlID: control.id, value: .number(Double(value))) }
                    })) {
                        ForEach(options, id: \.value) { Text($0.title).tag($0.value) }
                    }.labelsHidden().frame(maxWidth: 130).disabled(model.busy || !device.online)
                } else if let range = control.range, range.count >= 3, control.writable, range[2] > 0 {
                    Stepper(value: Binding(get: { n }, set: { value in
                        Task { try? await model.set(deviceID: device.id, controlID: control.id, value: .number(min(range[1], max(range[0], value)))) }
                    }), in: min(range[0], n)...max(range[1], n), step: control.name == "brightness" ? max(range[2], 10) : control.name == "color-temperature" ? max(range[2], 100) : range[2]) {
                        Text(control.displayValue(n)).font(.caption).monospacedDigit()
                    }.fixedSize().disabled(model.busy || !device.online)
                } else {
                    Text(control.displayValue(n)).font(.caption).monospacedDigit().foregroundStyle(.secondary)
                }
            } else if let on = control.boolean {
                Text(on ? "开启" : "关闭").foregroundStyle(.secondary)
            } else {
                Text("不可用").foregroundStyle(.secondary)
            }
        }
    }
}
