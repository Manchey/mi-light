import SwiftUI
import WidgetKit
import AppIntents

struct WidgetContent: View {
    var family: WidgetFamily
    var snapshot: Snapshot
    var devices: [Device] {
        snapshot.widgetDevices
    }
    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Image(systemName: "lightbulb.led.fill").foregroundStyle(.orange)
                Text("Mi Light").font(.headline)
                Spacer()
            }
            if devices.isEmpty {
                Text("在 Mi Light 登录米家并星标常用设备")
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
                    Label(message, systemImage: "exclamationmark.circle").font(.caption2).foregroundStyle(.secondary)
                } else {
                    HStack(spacing: 4) {
                        Image(systemName: "clock")
                        Text(snapshot.updated, style: .relative)
                    }.font(.caption2).foregroundStyle(.secondary)
                }
            }
        }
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
                Text(device.name).lineLimit(1).font(.caption.weight(.semibold))
                HStack(spacing: 4) {
                    Circle().fill(accent).frame(width: 5, height: 5)
                    Text(status).font(.caption2.weight(.bold)).foregroundStyle(accent)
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
                        .foregroundStyle(isOn ? .white : .secondary)
                        .frame(width: 27, height: 27)
                        .background(isOn ? Color.orange : Color.primary.opacity(0.09), in: Circle())
                }
                .buttonStyle(.plain)
                .disabled(!device.online)
                .accessibilityLabel("\(on ? "关闭" : "开启") \(device.name)")
            } else {
                Image(systemName: "minus.circle").foregroundStyle(.secondary)
            }
        }
        .padding(.horizontal, 6).padding(.vertical, 6)
        .background(isOn ? Color.orange.opacity(0.14) : Color.primary.opacity(0.045), in: RoundedRectangle(cornerRadius: 10))
        .overlay { RoundedRectangle(cornerRadius: 10).strokeBorder(isOn ? Color.orange.opacity(0.50) : Color.clear, lineWidth: 1) }
    }
}
