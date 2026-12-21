import SwiftUI
import WidgetKit
import AppIntents

struct WidgetContent: View {
    var family: WidgetFamily
    var snapshot: Snapshot
    var selectedIDs: [String]? = nil
    var devices: [Device] {
        if let selectedIDs { return snapshot.widgetDevices(selectedIDs: selectedIDs) }
        return snapshot.widgetDevices
    }
    private var heading: String {
        guard selectedIDs != nil, !devices.isEmpty else { return "Mi Light" }
        let rooms = Set(devices.map(\.room))
        return rooms.count == 1 ? devices[0].room : "自选设备"
    }
    var body: some View {
        if selectedIDs != nil, devices.count == 1, let device = devices.first {
            singleDevice(device)
        } else {
            groupedDevices
        }
    }

    private var groupedDevices: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Image("MiLightMark").resizable().scaledToFit().frame(width: 19, height: 19)
                Text(heading).font(.headline)
                Spacer()
            }
            if devices.isEmpty {
                Text(selectedIDs?.isEmpty == false ? "已选设备不可用，请编辑小组件" : "在 Mi Light 登录米家并选择常用设备")
                    .font(.caption).foregroundStyle(.secondary)
                Spacer(minLength: 0)
            } else {
                let columns = family == .systemSmall ? 1 : 2
                let count = family == .systemSmall ? 2 : family == .systemMedium ? 4 : 8
                LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 12), count: columns), alignment: .leading, spacing: 6) {
                    ForEach(Array(devices.prefix(count))) { device in
                        row(device)
                    }
                }
                Spacer(minLength: 0)
                if let message = snapshot.statusMessage {
                    Label(statusMessage(message), systemImage: "exclamationmark.circle").font(.caption2).foregroundStyle(.secondary)
                } else {
                    HStack(spacing: 4) {
                        Image(systemName: "clock")
                        Text(snapshot.updated, style: .relative)
                    }.font(.caption2).foregroundStyle(.secondary)
                }
            }
        }
    }
    private func statusMessage(_ message: String) -> String {
        switch message {
        case "Sign in again": "请重新登录"
        case "Refresh failed": "状态可能已过期"
        case "Control failed": "控制失败"
        default: message
        }
    }

    private func singleDevice(_ device: Device) -> some View {
        let isOn = device.online && device.power?.boolean == true
        let status = !device.online ? "离线" : device.power?.boolean == true ? "开启" : device.power?.boolean == false ? "关闭" : "未知"
        return VStack(alignment: .leading, spacing: 5) {
            HStack {
                Image(systemName: snapshot.deviceIcon(device))
                    .font(.system(size: 30, weight: .medium))
                    .foregroundStyle(isOn ? Color.orange : .secondary)
                    .frame(width: 38, height: 38)
                Spacer()
                if let power = device.power, power.writable, let on = power.boolean {
                    Button(intent: SetDevicePowerIntent(device: device, on: !on)) {
                        Image(systemName: "power").font(.system(size: 19, weight: .semibold))
                            .foregroundStyle(isOn ? Color.primary : .secondary)
                            .frame(width: 40, height: 40)
                            .background(isOn ? Color.orange.opacity(0.70) : Color.primary.opacity(0.09), in: Circle())
                    }
                    .buttonStyle(.plain).disabled(!device.online)
                    .accessibilityLabel("\(on ? "关闭" : "开启") \(snapshot.displayName(device))")
                }
            }
            Spacer(minLength: 0)
            Text(snapshot.displayName(device)).font(.headline).lineLimit(2)
            HStack(spacing: 5) {
                Circle().fill(isOn ? Color.orange : Color.secondary).frame(width: 6, height: 6)
                Text(status).font(.subheadline.weight(.semibold))
                if isOn, let control = device.presentationControls.first, let value = control.number {
                    Text(control.displayValue(value)).font(.caption).foregroundStyle(.secondary).lineLimit(1)
                }
            }
            if let message = snapshot.statusMessage {
                Text(statusMessage(message)).font(.caption2).foregroundStyle(.secondary)
            } else if snapshot.displayName(device) == device.name {
                Text(device.room).font(.caption).foregroundStyle(.secondary).lineLimit(1)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
    }

    private func row(_ device: Device) -> some View {
        let isOn = device.online && device.power?.boolean == true
        let status = !device.online ? "离线" : device.power?.boolean == true ? "开启" : device.power?.boolean == false ? "关闭" : "未知"
        let accent = isOn ? Color.orange : Color.secondary
        return HStack(spacing: 6) {
            Image(systemName: snapshot.deviceIcon(device))
                .foregroundStyle(accent)
                .frame(width: 16)
            VStack(alignment: .leading, spacing: 3) {
                Text(snapshot.displayName(device)).font(.caption.weight(.semibold)).lineLimit(1).minimumScaleFactor(0.8)
                HStack(spacing: 4) {
                    Circle().fill(accent).frame(width: 5, height: 5)
                    Text(status).font(.caption2.weight(.semibold)).foregroundStyle(.primary)
                    if isOn,
                       let control = device.controls.first(where: { $0.name == "brightness" || $0.name == "target-temperature" }),
                       let value = control.number {
                        Text(control.displayValue(value)).font(.caption2).foregroundStyle(.secondary).lineLimit(1)
                    }
                }
            }
            Spacer(minLength: 0)
            if let power = device.power, power.writable, let on = power.boolean {
                Button(intent: SetDevicePowerIntent(device: device, on: !on)) {
                    Image(systemName: "power")
                        .font(.system(size: 13, weight: .bold))
                        .foregroundStyle(isOn ? Color.primary : .secondary)
                        .frame(width: 28, height: 28)
                        .background(isOn ? Color.orange.opacity(0.70) : Color.primary.opacity(0.09), in: Circle())
                }
                .buttonStyle(.plain)
                .disabled(!device.online)
                .accessibilityLabel("\(on ? "关闭" : "开启") \(snapshot.displayName(device))")
            } else {
                Image(systemName: "minus.circle").foregroundStyle(.secondary)
            }
        }
        .padding(.horizontal, 6).padding(.vertical, 6)
        .background(isOn ? Color.orange.opacity(0.14) : Color.primary.opacity(0.045), in: RoundedRectangle(cornerRadius: 10))
        .overlay { RoundedRectangle(cornerRadius: 10).strokeBorder(isOn ? Color.orange.opacity(0.50) : Color.clear, lineWidth: 1) }
    }
}
