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
        let preferred = ["brightness", "target-temperature", "pm2.5-density", "volume", "electric-power"]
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
    var dense = false
    var body: some View {
        Image(systemName: model.snapshot.deviceIcon(device))
            .font(.system(size: compact ? (dense ? 15 : 17) : 22, weight: .medium))
            .foregroundStyle(device.isOn ? Color.orange : .secondary)
            .frame(width: compact ? (dense ? 28 : 32) : 42, height: compact ? (dense ? 28 : 32) : 42)
            .background(device.isOn ? Color.orange.opacity(0.14) : Color.primary.opacity(0.065), in: RoundedRectangle(cornerRadius: compact ? 8 : 11))
    }
}

private struct DevicePowerSwitchStyle: ToggleStyle {
    @Environment(\.isEnabled) private var isEnabled
    var compact: Bool

    func makeBody(configuration: Configuration) -> some View {
        Button {
            configuration.isOn.toggle()
        } label: {
            Capsule()
                .fill(configuration.isOn ? Color.orange : Color.secondary.opacity(0.26))
                .overlay(alignment: configuration.isOn ? .trailing : .leading) {
                    Circle()
                        .fill(.white)
                        .frame(width: compact ? 16 : 19, height: compact ? 16 : 19)
                        .padding(3)
                        .shadow(color: .black.opacity(0.12), radius: 1, y: 1)
                }
                .frame(width: compact ? 38 : 44, height: compact ? 22 : 25)
                .contentShape(Capsule())
        }
        .buttonStyle(.plain)
        .accessibilityRepresentation {
            Toggle(isOn: configuration.$isOn) { configuration.label }
                .toggleStyle(.switch)
        }
        .opacity(isEnabled ? 1 : 0.85)
    }
}

private struct DevicePowerToggle: View {
    var device: Device
    var model: Model
    var compact: Bool

    var body: some View {
        Group {
            if let control = device.power, control.writable, let on = control.boolean {
                Toggle("\(model.snapshot.displayName(device)) 电源", isOn: Binding(get: { on }, set: { value in
                    Task { try? await model.set(deviceID: device.id, controlID: control.id, value: .bool(value)) }
                }))
                .toggleStyle(DevicePowerSwitchStyle(compact: compact))
                .help(on ? "关闭设备" : "开启设备")
            } else if device.shutdownAction != nil {
                Button {
                    Task { try? await model.shutdown(device.id) }
                } label: {
                    Image(systemName: "power")
                        .font(.system(size: 13, weight: .medium))
                        .frame(width: compact ? 38 : 44, height: compact ? 22 : 25)
                        .background(Color.secondary.opacity(0.12), in: Capsule())
                }
                .buttonStyle(.plain)
                .help("关机").accessibilityLabel("关闭 \(model.snapshot.displayName(device))")
            } else {
                Image(systemName: "minus.circle").foregroundStyle(.tertiary).help("电源不可用")
            }
        }
        .frame(width: compact ? 44 : 50)
        .disabled(model.isDeviceBusy(device) || !device.online)
    }
}

private struct FavoriteButton: View {
    var device: Device
    var model: Model
    var body: some View {
        let favorite = model.snapshot.favorites.contains(device.id)
        Button { model.favorite(device.id) } label: {
            Image(systemName: favorite ? "star.fill" : "star")
                .foregroundStyle(favorite ? Color.primary : .secondary).frame(width: 28, height: 28)
        }.buttonStyle(.borderless).help(favorite ? "取消收藏" : "收藏到小组件")
            .accessibilityLabel("\(favorite ? "取消收藏" : "收藏") \(model.snapshot.displayName(device))")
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
    var dense = false
    var editIcon: (() -> Void)? = nil

    private var controls: [Control] { device.presentationControls }
    private var canExpand: Bool { compact && !controls.isEmpty }
    private var visibleControls: Int { compact ? (expanded ? controls.count : 0) : rowControls }

    private var glyph: some View {
        Group {
            if let editIcon {
                Button(action: editIcon) { DeviceGlyph(device: device, model: model, compact: compact, dense: dense) }
                    .buttonStyle(.plain).help("更改设备图标").accessibilityLabel("更改图标 \(model.snapshot.displayName(device))")
            } else {
                DeviceGlyph(device: device, model: model, compact: compact, dense: dense)
            }
        }
    }

    private var secondaryDetails: [String] {
        var details: [String] = []
        if !device.online || device.power?.boolean == nil {
            details.append(device.stateTitle)
        }
        if showRoom && model.snapshot.displayName(device) == device.name && !device.room.isEmpty {
            details.append(device.room)
        }
        if compact && !expanded && device.isOn && !device.summary.isEmpty {
            details.append(device.summary)
        }
        return details
    }

    private var title: some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(model.snapshot.displayName(device))
                .font(.system(size: compact ? 13 : 14, weight: .semibold))
                .lineLimit(1)
                .help(model.snapshot.displayName(device))
            if model.isDeviceBusy(device) {
                HStack(spacing: 5) {
                    ProgressView().controlSize(.mini)
                    Text(model.deviceOperations[device.id] ?? "场景执行中")
                        .font(.system(size: 11)).foregroundStyle(.secondary)
                }
            } else if let failure = model.deviceErrors[device.id] {
                Label("操作失败", systemImage: "exclamationmark.circle.fill")
                    .font(.system(size: 11)).foregroundStyle(.red)
                    .help(failure)
                    .accessibilityLabel("操作失败：\(failure)")
            } else if !secondaryDetails.isEmpty {
                Text(secondaryDetails.joined(separator: " · "))
                    .font(.system(size: 11)).foregroundStyle(.secondary).lineLimit(1)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .contentShape(Rectangle())
        .accessibilityValue(device.stateTitle)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: dense ? 7 : 9) {
                glyph
                if canExpand {
                    Button(action: toggleExpanded) { title }.buttonStyle(.plain)
                        .help(expanded ? "收起设备控制" : "展开设备控制")
                } else { title }
                FavoriteButton(device: device, model: model)
                DevicePowerToggle(device: device, model: model, compact: compact)
                if canExpand {
                    Button(action: toggleExpanded) {
                        Image(systemName: expanded ? "chevron.up" : "chevron.down")
                            .font(.system(size: 11, weight: .semibold)).frame(width: 24, height: 28)
                    }.buttonStyle(.plain).foregroundStyle(.secondary)
                        .accessibilityLabel("\(expanded ? "收起" : "展开") \(model.snapshot.displayName(device)) 控制")
                } else if compact {
                    Color.clear.frame(width: 24, height: 28)
                }
            }.frame(height: compact ? (dense ? 30 : 34) : 42)
            if expanded && !controls.isEmpty {
                Divider().padding(.vertical, 7)
                ForEach(controls) { control in
                    propertyRow(control).frame(height: 31)
                }
            }
            Spacer(minLength: 0)
        }
        .padding(compact ? (dense ? 7 : 9) : 12)
        .frame(maxWidth: .infinity)
        .frame(height: (compact ? (dense ? 46 : 54) : 70) + (visibleControls > 0 ? 15 + CGFloat(visibleControls) * 31 : 0), alignment: .top)
        .background {
            if !compact {
                RoundedRectangle(cornerRadius: 13).fill(Color(nsColor: .controlBackgroundColor))
            }
        }
        .overlay {
            if !compact {
                RoundedRectangle(cornerRadius: 13).strokeBorder(device.isOn ? Color.orange.opacity(0.45) : Color.primary.opacity(0.09))
            }
        }
        .contextMenu {
            if let editIcon { Button("更改图标", action: editIcon) }
            if model.snapshot.favorites.contains(device.id), model.snapshot.favorites.first != device.id {
                Button("置顶收藏") { model.prioritizeFavorite(device.id) }
            }
            Button(model.snapshot.favorites.contains(device.id) ? "取消收藏" : "收藏设备") {
                model.favorite(device.id)
            }
        }
    }

    @ViewBuilder private func propertyRow(_ control: Control) -> some View {
        HStack(spacing: 12) {
            Text(control.displayTitle).font(.system(size: 12)).foregroundStyle(.secondary).lineLimit(1)
            Spacer(minLength: 4)
            propertyValue(control)
                .frame(width: compact ? 205 : 170, alignment: .trailing)
        }
    }

    @ViewBuilder private func propertyValue(_ control: Control) -> some View {
        if let on = control.boolean, control.writable {
            Toggle(control.displayTitle, isOn: Binding(get: { on }, set: { value in
                Task { try? await model.set(deviceID: device.id, controlID: control.id, value: .bool(value)) }
            })).toggleStyle(.switch).labelsHidden().disabled(model.isDeviceBusy(device) || !device.online)
        } else if let n = control.number {
            if control.name == "pm2.5-density" {
                Text(control.displayValue(n))
                    .font(.system(size: compact ? 14 : 17, weight: .semibold))
                    .monospacedDigit()
            } else if let options = control.options, control.writable {
                Picker(control.displayTitle, selection: Binding(get: { Int(n) }, set: { value in
                    Task { try? await model.set(deviceID: device.id, controlID: control.id, value: .number(Double(value))) }
                })) {
                    ForEach(options, id: \.value) { Text($0.title).tag($0.value) }
                }.labelsHidden().fixedSize().frame(width: 170, alignment: .trailing).disabled(model.isDeviceBusy(device) || !device.online)
            } else if let range = control.range, range.count >= 3, control.writable, range[2] > 0 {
                if ["brightness", "color-temperature", "volume"].contains(control.name), range[0] < range[1] {
                    DeviceValueSlider(device: device, control: control, model: model, value: n,
                                      range: range[0]...range[1], step: range[2])
                } else if control.name == "target-temperature", range[0] <= range[1] {
                    temperatureControl(control, value: n, range: range)
                } else {
                    Stepper(value: Binding(get: { n }, set: { value in
                        Task { try? await model.set(deviceID: device.id, controlID: control.id, value: .number(min(range[1], max(range[0], value)))) }
                    }), in: min(range[0], n)...max(range[1], n), step: range[2]) {
                        Text(control.displayValue(n)).font(.system(size: 12)).monospacedDigit()
                    }.fixedSize().disabled(model.isDeviceBusy(device) || !device.online)
                }
            } else {
                Text(control.displayValue(n)).font(.caption).monospacedDigit().foregroundStyle(.secondary)
            }
        } else if let on = control.boolean {
            Text(on ? "开启" : "关闭").foregroundStyle(.secondary)
        } else {
            Text("不可用").foregroundStyle(.secondary)
        }
    }

    private func temperatureControl(_ control: Control, value: Double, range: [Double]) -> some View {
        HStack(spacing: 6) {
            Button {
                changeTemperature(control, to: max(range[0], value - range[2]))
            } label: {
                Image(systemName: "minus").frame(width: 20, height: 22)
            }.buttonStyle(.bordered).disabled(value <= range[0])
                .accessibilityLabel("降低温度")
            Text(control.displayValue(value))
                .font(.system(size: compact ? 14 : 18, weight: .semibold))
                .monospacedDigit().lineLimit(1).minimumScaleFactor(0.8).frame(maxWidth: .infinity)
            Button {
                changeTemperature(control, to: min(range[1], value + range[2]))
            } label: {
                Image(systemName: "plus").frame(width: 20, height: 22)
            }.buttonStyle(.bordered).disabled(value >= range[1])
                .accessibilityLabel("提高温度")
        }.frame(width: 170).disabled(model.isDeviceBusy(device) || !device.online)
    }

    private func changeTemperature(_ control: Control, to value: Double) {
        Task { try? await model.set(deviceID: device.id, controlID: control.id, value: .number(value)) }
    }

}


// Keep a local drag value and submit once the pointer is released. A short
// delay also coalesces keyboard adjustments into a single cloud write.
private struct DeviceValueSlider: View {
    var device: Device
    var control: Control
    var model: Model
    var value: Double
    var range: ClosedRange<Double>
    var step: Double
    @State private var draft: Double?
    @State private var editing = false
    @State private var submitting = false

    var body: some View {
        HStack(spacing: 8) {
            Slider(value: Binding(get: {
                min(range.upperBound, max(range.lowerBound, draft ?? value))
            }, set: { newValue in
                let snapped = range.lowerBound + ((newValue - range.lowerBound) / step).rounded() * step
                draft = min(range.upperBound, max(range.lowerBound, snapped))
            }), in: range, label: {
                Text(control.displayTitle)
            }, onEditingChanged: { editing = $0 })
            .labelsHidden()
            .frame(minWidth: 65, maxWidth: 150)
            Text(control.displayValue(draft ?? value))
                .font(.system(size: 12)).monospacedDigit()
                .frame(width: 55, alignment: .trailing)
        }
        .disabled(model.isDeviceBusy(device) || !device.online || submitting)
        .task(id: editing ? nil : draft) {
            guard let draft, !editing, !submitting else { return }
            do { try await Task.sleep(for: .milliseconds(250)) } catch { return }
            guard !Task.isCancelled, draft != value else { self.draft = nil; return }
            submitting = true
            Task { @MainActor in
                try? await model.set(deviceID: device.id, controlID: control.id, value: .number(draft))
                self.draft = nil
                submitting = false
            }
        }
    }
}
