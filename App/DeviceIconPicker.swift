import SwiftUI

struct DeviceIconPicker: View {
    var device: Device
    var current: String
    var displayName: String? = nil
    var save: (String) -> Void
    @Environment(\.dismiss) private var dismiss
    @State private var selection = ""
    @State private var search = ""

    private var valid: Bool {
        selection.isEmpty || ControlIconStyle.resolve(customName: selection, selected: nil, automatic: "") != ""
    }
    private var symbols: [ControlIconStyle] {
        ControlIconStyle.allCases.filter { style in
            guard let symbol = style.symbol, let title = ControlIconStyle.caseDisplayRepresentations[style]?.title else { return false }
            return search.isEmpty || symbol.localizedCaseInsensitiveContains(search)
                || String(localized: title).localizedCaseInsensitiveContains(search)
        }
    }
    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("更改图标 · \(displayName ?? device.name)").font(.title2.bold())
            HStack {
                Image(systemName: ControlIconStyle.resolve(customName: selection, selected: nil, automatic: device.suggestedControlIcon))
                    .font(.system(size: 30)).foregroundStyle(.orange).frame(width: 48, height: 48)
                TextField("SF Symbol 名称（留空自动识别）", text: $selection)
                Button("自动识别") { selection = "" }
            }
            if !valid { Text("当前系统不支持此图标").font(.caption).foregroundStyle(.red) }
            TextField("搜索图标", text: $search)
            ScrollView {
                LazyVGrid(columns: Array(repeating: GridItem(.flexible()), count: 6), spacing: 8) {
                    ForEach(symbols, id: \.self) { style in
                        if let symbol = style.symbol, let title = ControlIconStyle.caseDisplayRepresentations[style]?.title {
                            Button { selection = symbol } label: {
                                VStack(spacing: 5) {
                                    Image(systemName: symbol).font(.title2)
                                    Text(title).font(.caption2).lineLimit(1)
                                }.frame(maxWidth: .infinity).frame(height: 48)
                                    .background(selection == symbol ? Color.orange.opacity(0.22) : Color.secondary.opacity(0.07), in: RoundedRectangle(cornerRadius: 8))
                            }.buttonStyle(.plain).help(symbol)
                        }
                    }
                }.padding(2)
            }
            Text("应用到菜单栏、通知中心及控制中心的此设备。")
                .font(.caption).foregroundStyle(.secondary)
            HStack {
                Spacer()
                Button("取消") { dismiss() }.keyboardShortcut(.cancelAction)
                Button("保存") { save(selection.trimmingCharacters(in: .whitespacesAndNewlines)); dismiss() }
                    .keyboardShortcut(.defaultAction).disabled(!valid)
            }
        }.padding(20).frame(width: 540, height: 490)
            .onAppear { selection = current }
    }
}
