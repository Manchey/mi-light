import SwiftUI

struct SceneEditor: View {
    var snapshot: Snapshot
    var scene: CustomScene
    var cancel: () -> Void
    var save: (CustomScene) -> Bool
    @State private var name: String
    @State private var actions: [String: Bool]
    @State private var didFail = false

    init(snapshot: Snapshot, scene: CustomScene, cancel: @escaping () -> Void,
         save: @escaping (CustomScene) -> Bool) {
        self.snapshot = snapshot
        self.scene = scene
        self.cancel = cancel
        self.save = save
        _name = State(initialValue: scene.name)
        _actions = State(initialValue: Dictionary(scene.actions.map { ($0.deviceID, $0.on) },
                                                  uniquingKeysWith: { first, _ in first }))
    }

    private var availableDevices: [Device] {
        snapshot.devices.filter { $0.power?.writable == true || $0.shutdownAction != nil }
            .sorted { ($0.home, $0.room, $0.name, $0.id) < ($1.home, $1.room, $1.name, $1.id) }
    }

    private var missingIDs: [String] {
        actions.keys.filter { id in !availableDevices.contains { $0.id == id } }.sorted()
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text(scene.name.isEmpty ? "新建组合场景" : "编辑组合场景").font(.headline)
                Spacer()
                Button("取消", action: cancel).buttonStyle(.borderless)
            }
            TextField("场景名称，例如：离家模式", text: $name)
                .textFieldStyle(.roundedBorder)
            HStack {
                Text("选择设备并指定电源状态").font(.caption).foregroundStyle(.secondary)
                Spacer()
                Text("已选 \(actions.count) 台").font(.caption).foregroundStyle(.secondary)
            }
            ScrollView {
                LazyVStack(spacing: 0) {
                    ForEach(availableDevices) { device in
                        HStack(spacing: 8) {
                            Image(systemName: snapshot.deviceIcon(device))
                                .font(.system(size: 16)).foregroundStyle(.secondary)
                                .frame(width: 28)
                            VStack(alignment: .leading, spacing: 3) {
                                Text(snapshot.displayName(device)).font(.system(size: 13, weight: .medium)).lineLimit(1)
                                if device.name == snapshot.displayName(device) {
                                    Text(device.room).font(.caption).foregroundStyle(.secondary)
                                }
                            }
                            Spacer()
                            actionPicker(device.id, canTurnOn: device.power?.writable == true)
                        }.padding(.vertical, 6)
                        Divider()
                    }
                    ForEach(missingIDs, id: \.self) { id in
                        HStack {
                            Label("设备不可用", systemImage: "exclamationmark.circle").foregroundStyle(.secondary)
                            Spacer()
                            actionPicker(id)
                        }.padding(.vertical, 6)
                    }
                }
            }
            if didFail { Text("保存失败，请重试").font(.caption).foregroundStyle(.red) }
            HStack {
                Spacer()
                Button("保存场景") {
                    var updated = scene
                    updated.name = name.trimmingCharacters(in: .whitespacesAndNewlines)
                    let orderedIDs = availableDevices.map(\.id) + missingIDs
                    updated.actions = orderedIDs.compactMap { id in
                        actions[id].map { .init(deviceID: id, on: $0) }
                    }
                    didFail = !save(updated)
                }.buttonStyle(.borderedProminent)
                    .disabled(name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || actions.isEmpty)
            }
        }.padding(14)
    }

    private func actionPicker(_ id: String, canTurnOn: Bool = true) -> some View {
        Picker("电源操作", selection: Binding<Bool?>(get: { actions[id] }, set: { actions[id] = $0 })) {
            Text("不加入").tag(Bool?.none)
            if canTurnOn { Text("开启").tag(Optional(true)) }
            Text("关闭").tag(Optional(false))
        }.labelsHidden().frame(width: 90)
            .accessibilityLabel("选择电源操作")
    }
}
