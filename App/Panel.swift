import SwiftUI
import MijiaCore

struct Panel: View {
    @Bindable var model: Model
    @Bindable var settings = PresentationSettings.shared
    var standalone = false
    var openStandalone: (() -> Void)? = nil
    @State private var home: String?
    @State private var search = ""
    @State private var filter: DeviceFilter = .all
    @State private var selection: SidebarDestination? = .all
    @State private var expandedDevices: Set<String> = []
    @State private var compactRoom: RoomKey?
    @State private var editingIcon: Device?

    private struct RoomKey: Hashable {
        var home: String
        var name: String
    }
    private struct DeviceSection: Identifiable {
        var id: String
        var title: String
        var devices: [Device]
    }
    private enum SidebarDestination: Hashable {
        case all, favorites, active, room(home: String, name: String), settings
    }
    private enum DeviceFilter: String, CaseIterable {
        case all = "全部", favorites = "收藏", active = "开启中"
    }
    private var homes: [String] { Array(Set(model.snapshot.devices.map(\.home))).sorted() }
    private var homeDevices: [Device] { model.snapshot.devices.filter { home == nil || $0.home == home } }
    private var rooms: [RoomKey] {
        Array(Set(homeDevices.map { RoomKey(home: $0.home, name: $0.room) }))
            .sorted { ($0.home, $0.name) < ($1.home, $1.name) }
    }
    private var activeCount: Int { homeDevices.filter { $0.online && $0.power?.boolean == true }.count }
    private var favoriteCount: Int { homeDevices.filter { model.snapshot.favorites.contains($0.id) }.count }
    private var selectedRoom: String? {
        if case let .room(_, name) = selection { return name }
        return nil
    }
    private var effectiveFilter: DeviceFilter {
        guard standalone else { return filter }
        switch selection {
        case .favorites: return .favorites
        case .active: return .active
        default: return .all
        }
    }
    private var title: String {
        if !standalone { return "Mi Light" }
        switch selection {
        case .all: return "全部设备"
        case .favorites: return "收藏设备"
        case .active: return "开启中的设备"
        case .room(_, let name): return name
        case .settings: return "设置"
        case nil: return "全部设备"
        }
    }
    private var visible: [Device] {
        let query = search.trimmingCharacters(in: .whitespacesAndNewlines)
        return homeDevices.filter { device in
            let matches = query.isEmpty || device.name.localizedCaseInsensitiveContains(query) || device.room.localizedCaseInsensitiveContains(query)
            guard matches else { return false }
            if standalone, case let .room(roomHome, roomName) = selection,
               (device.home != roomHome || device.room != roomName) { return false }
            if !standalone, let compactRoom,
               (device.home != compactRoom.home || device.room != compactRoom.name) { return false }
            switch effectiveFilter {
            case .all: return true
            case .favorites: return model.snapshot.favorites.contains(device.id)
            case .active: return device.online && device.power?.boolean == true
            }
        }
    }
    var body: some View {
        Group {
            if standalone {
                HStack(spacing: 0) {
                    sidebar.frame(width: 184)
                    Divider()
                    content
                }
            } else {
                content
            }
        }
        // NSPopover supplies the platform material. Keep the SwiftUI content
        // transparent so Tahoe can render its native glass behind the menu.
        .background {
            if standalone { Color(nsColor: .windowBackgroundColor) }
        }
        .sheet(item: $editingIcon) { device in
            DeviceIconPicker(device: device, current: model.snapshot.deviceIcons?[device.id] ?? "") { symbol in
                model.setDeviceIcon(device.id, symbol: symbol)
            }
        }
        .frame(minWidth: standalone ? 640 : 440, idealWidth: standalone ? 950 : 440,
               maxWidth: standalone ? .infinity : 440,
               minHeight: standalone ? 480 : 620, idealHeight: standalone ? 690 : 620,
               maxHeight: standalone ? .infinity : 620)
        .onChange(of: homes) { _, values in
            if let home, !values.contains(home) { self.home = nil }
        }
        .onChange(of: home) { _, _ in
            if selectedRoom != nil { selection = .all }
            compactRoom = nil
        }
        .onChange(of: rooms) { _, values in
            if let compactRoom, !values.contains(compactRoom) { self.compactRoom = nil }
        }
        .onChange(of: model.signedIn) { _, signedIn in
            if !signedIn { selection = .settings }
            else if selection == .settings { selection = .all }
        }
    }

    private var content: some View {
        VStack(spacing: 0) {
            header.padding(.horizontal, standalone ? 20 : 14).padding(.vertical, standalone ? 14 : 10)
            if standalone { Divider() }
            if let error = model.error {
                Label(error, systemImage: "exclamationmark.circle")
                    .font(.caption).foregroundStyle(.red).frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.horizontal, 20).padding(.vertical, 8)
            }
            if model.signedIn {
                if standalone && selection == .settings {
                    settingsPage
                } else {
                    filters.padding(.horizontal, standalone ? 20 : 14).padding(.vertical, standalone ? 12 : 9)
                    if standalone { deviceGrid } else { compactDeviceList }
                    if standalone { Divider() }
                    footer.padding(.horizontal, standalone ? 20 : 14).padding(.vertical, standalone ? 10 : 8)
                }
            } else {
                loginView.frame(maxWidth: .infinity, maxHeight: .infinity)
            }
        }.frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private var sidebar: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 8) {
                Image(systemName: "lightbulb.led.fill").foregroundStyle(.orange).font(.system(size: 23, weight: .medium))
                Text("Mi Light").font(.headline)
            }.padding(.horizontal, 16).padding(.top, 17)
            if model.signedIn && homes.count > 1 {
                homePicker.padding(.horizontal, 12)
            }
            List(selection: $selection) {
                if model.signedIn {
                    Section("设备") {
                        sidebarRow("全部设备", icon: "square.grid.2x2", count: homeDevices.count).tag(SidebarDestination.all)
                        sidebarRow("收藏", icon: "star", count: favoriteCount).tag(SidebarDestination.favorites)
                        sidebarRow("开启中", icon: "power", count: activeCount).tag(SidebarDestination.active)
                    }
                    Section("房间") {
                        ForEach(Array(Set(homeDevices.map { $0.home })).sorted(), id: \.self) { homeName in
                            if homes.count > 1 && home == nil {
                                Text(homeName).font(.caption).foregroundStyle(.secondary)
                            }
                            ForEach(Array(Set(homeDevices.filter { $0.home == homeName }.map(\.room))).sorted(), id: \.self) { room in
                                sidebarRow(room, icon: "door.left.hand.open", count: homeDevices.filter { $0.home == homeName && $0.room == room }.count)
                                    .tag(SidebarDestination.room(home: homeName, name: room))
                            }
                        }
                    }
                }
                Section("管理") {
                    sidebarRow(model.signedIn ? "账号与设置" : "登录米家", icon: "gearshape").tag(SidebarDestination.settings)
                }
            }.listStyle(.sidebar).scrollContentBackground(.hidden)
        }.background(.regularMaterial)
    }

    private func sidebarRow(_ name: String, icon: String, count: Int? = nil) -> some View {
        HStack(spacing: 7) {
            Label(name, systemImage: icon).lineLimit(1)
            Spacer(minLength: 3)
            if let count { Text("\(count)").font(.caption).foregroundStyle(.secondary).monospacedDigit() }
        }
    }

    private var settingsPage: some View {
        Form {
            Section("米家账号") {
                LabeledContent("连接状态") { Label("已登录", systemImage: "checkmark.circle.fill").foregroundStyle(.green) }
                LabeledContent("已同步设备", value: "\(model.snapshot.devices.count) 台")
                Button("同步家庭与设备") { Task { await model.sync() } }.disabled(model.busy)
                Button("退出米家账号", role: .destructive) { Task { await model.logout() } }.disabled(model.busy)
            }
            Section("菜单栏") {
                Toggle("显示菜单栏图标", isOn: $settings.menuBarVisible)
                Toggle("点击菜单栏打开独立面板", isOn: $settings.clickOpensWindow)
            }
        }.formStyle(.grouped)
    }

    private var header: some View {
        HStack(spacing: 10) {
            if !standalone {
                Image(systemName: "lightbulb.led.fill").font(.system(size: 25, weight: .medium))
                    .foregroundStyle(.orange).frame(width: 25, height: 25)
            }
            VStack(alignment: .leading, spacing: 3) {
                Text(model.signedIn ? title : "登录米家").font(standalone ? .title2.weight(.semibold) : .headline.weight(.semibold))
                if model.signedIn && (!standalone || selection != .settings) {
                    Text("\(visible.count) 台设备 · \(visible.filter { $0.online && $0.power?.boolean == true }.count) 台开启")
                        .font(.caption).foregroundStyle(.secondary)
                }
            }
            Spacer()
            if model.busy { ProgressView().controlSize(.small).accessibilityLabel("正在同步") }
            if model.signedIn {
                panelButton(action: { Task { await model.refresh() } }) {
                    Image(systemName: "arrow.clockwise").frame(width: 22, height: 24)
                }.help("刷新状态").disabled(model.busy)
            }
            Menu {
                if let openStandalone { Button("打开独立面板", action: openStandalone) }
                Button(settings.menuBarVisible ? "隐藏菜单栏图标" : "显示菜单栏图标") {
                    if settings.menuBarVisible, !standalone { openStandalone?() }
                    settings.menuBarVisible.toggle()
                }
                Toggle("点击菜单栏打开独立面板", isOn: $settings.clickOpensWindow)
                if model.signedIn {
                    Divider()
                    Button("同步家庭与设备") { Task { await model.sync() } }
                    Button("退出米家账号") { Task { await model.logout() } }
                }
                Divider()
                Button("退出 Mi Light") { NSApplication.shared.terminate(nil) }
            } label: {
                Image(systemName: standalone ? "ellipsis.circle" : "ellipsis")
                    .font(.system(size: 16, weight: .semibold))
                    .frame(minWidth: 22, minHeight: 24)
            }.menuStyle(.borderlessButton).fixedSize().help("更多设置")
        }
    }

    /// System glass button styling is available on Tahoe. Earlier releases
    /// retain their native borderless buttons inside the popover material.
    @ViewBuilder private func panelButton<Label: View>(action: @escaping () -> Void, @ViewBuilder label: () -> Label) -> some View {
        if #available(macOS 26.0, *), !standalone {
            Button(action: action, label: label).buttonStyle(.glass).controlSize(.small)
        } else {
            Button(action: action, label: label).buttonStyle(.borderless)
        }
    }

    @ViewBuilder private var searchField: some View {
        let field = HStack(spacing: 7) {
            Image(systemName: "magnifyingglass").foregroundStyle(.secondary)
            TextField("搜索设备或房间", text: $search).textFieldStyle(.plain)
            if !search.isEmpty {
                Button { search = "" } label: { Image(systemName: "xmark.circle.fill").foregroundStyle(.secondary) }
                    .buttonStyle(.plain).accessibilityLabel("清除搜索")
            }
        }.padding(.horizontal, 11).padding(.vertical, 8)
        if #available(macOS 26.0, *), !standalone {
            field.glassEffect(.regular, in: .capsule)
        } else {
            field.background(Color(nsColor: .controlBackgroundColor), in: RoundedRectangle(cornerRadius: 8))
                .overlay { RoundedRectangle(cornerRadius: 8).strokeBorder(Color.primary.opacity(0.09)) }
        }
    }

    private var homePicker: some View {
        Picker("家庭", selection: $home) {
            Text("全部家庭").tag(String?.none)
            ForEach(homes, id: \.self) { Text($0).tag(Optional($0)) }
        }.labelsHidden()
    }

    private var filters: some View {
        VStack(spacing: 10) {
            HStack(spacing: 10) {
                if !standalone && homes.count > 1 { homePicker.frame(maxWidth: 115) }
                searchField
                if !standalone && rooms.count > 1 {
                    Picker("房间", selection: $compactRoom) {
                        Text("全部房间").tag(RoomKey?.none)
                        ForEach(rooms, id: \.self) { room in
                            Text(homes.count > 1 && home == nil ? "\(room.home) · \(room.name)" : room.name).tag(Optional(room))
                        }
                    }.labelsHidden().frame(maxWidth: 125)
                }
            }
            if !standalone {
                Picker("筛选设备", selection: $filter) {
                    ForEach(DeviceFilter.allCases, id: \.self) { Text($0.rawValue).tag($0) }
                }.pickerStyle(.segmented).labelsHidden().frame(maxWidth: .infinity)
            }
        }
    }

    private var compactSections: [DeviceSection] {
        var remaining = visible
        var sections: [DeviceSection] = []
        if filter == .all && search.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty && compactRoom == nil {
            let favorites = model.snapshot.favorites.compactMap { id in remaining.first { $0.id == id } }
            if !favorites.isEmpty {
                sections.append(.init(id: "favorites", title: "收藏", devices: favorites))
                let ids = Set(favorites.map(\.id))
                remaining.removeAll { ids.contains($0.id) }
            }
        }
        for room in rooms {
            let devices = remaining.filter { $0.home == room.home && $0.room == room.name }
            if !devices.isEmpty {
                let title = homes.count > 1 && home == nil ? "\(room.home) · \(room.name)" : room.name
                sections.append(.init(id: "room:\(room.home)·\(room.name)", title: title, devices: devices))
            }
        }
        return sections
    }

    private var compactDeviceList: some View {
        ScrollView {
            if visible.isEmpty {
                ContentUnavailableView(filter == .favorites ? "暂无匹配的收藏设备" : filter == .active ? "没有开启的设备" : "没有匹配的设备",
                                       systemImage: filter == .favorites ? "star" : "magnifyingglass")
                    .frame(maxWidth: .infinity).padding(.top, 24)
            } else {
                LazyVStack(alignment: .leading, spacing: 12) {
                    ForEach(compactSections) { section in
                        VStack(alignment: .leading, spacing: 5) {
                            HStack {
                                Text(section.title).font(.caption.weight(.semibold)).foregroundStyle(.secondary)
                                Spacer()
                                Text("\(section.devices.count)").font(.caption2).foregroundStyle(.secondary)
                            }.padding(.horizontal, 3)
                            VStack(spacing: 0) {
                                ForEach(section.devices) { device in
                                    if device.id != section.devices.first?.id { Divider().padding(.leading, 48) }
                                    DeviceCard(device: device, model: model, compact: true,
                                               expanded: expandedDevices.contains(device.id), rowControls: 0,
                                               toggleExpanded: { toggleExpansion(device.id) },
                                               showRoom: section.id == "favorites")
                                }
                            }
                            .background(Color.primary.opacity(0.045), in: RoundedRectangle(cornerRadius: 15))
                            .clipShape(RoundedRectangle(cornerRadius: 15))
                            .overlay { RoundedRectangle(cornerRadius: 15).strokeBorder(Color.primary.opacity(0.085)) }
                        }
                    }
                }.padding(.horizontal, 14).padding(.top, 3).padding(.bottom, 12)
            }
        }
    }

    private func toggleExpansion(_ id: String) {
        if expandedDevices.contains(id) { expandedDevices.remove(id) }
        else { expandedDevices.insert(id) }
    }

    private var deviceGrid: some View {
        GeometryReader { geometry in
            let columns = max(1, Int((max(0, geometry.size.width - 40) + 12) / 302))
            ScrollView {
                if visible.isEmpty {
                    ContentUnavailableView(search.isEmpty && effectiveFilter == .favorites ? "暂无收藏设备" : search.isEmpty && effectiveFilter == .active ? "没有开启的设备" : "没有匹配的设备",
                                           systemImage: effectiveFilter == .favorites ? "star" : "magnifyingglass",
                                           description: Text(search.isEmpty && effectiveFilter == .favorites ? "点击设备卡片上的星标即可收藏。" : "试试其他搜索词或筛选条件。"))
                        .frame(maxWidth: .infinity).padding(.top, 24)
                } else {
                    VStack(alignment: .leading, spacing: 20) {
                        ForEach(Array(Set(visible.map { $0.home + " · " + $0.room })).sorted(), id: \.self) { room in
                            let devices = visible.filter { $0.home + " · " + $0.room == room }
                            VStack(alignment: .leading, spacing: 9) {
                                HStack {
                                    Text(home == nil && homes.count > 1 ? room : devices.first?.room ?? room)
                                        .font(.headline.weight(.semibold))
                                    Text("\(devices.count)").font(.caption).foregroundStyle(.secondary)
                                    Spacer()
                                }.padding(.horizontal, 2)
                                LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 12, alignment: .top), count: columns), alignment: .leading, spacing: 10) {
                                    ForEach(Array(devices.enumerated()), id: \.element.id) { index, device in
                                        let rowStart = (index / columns) * columns
                                        let rowEnd = min(rowStart + columns, devices.count)
                                        let rowControls = devices[rowStart..<rowEnd].map { item in item.controls.filter { $0.id != item.power?.id }.count }.max() ?? 0
                                        DeviceCard(device: device, model: model,
                                                   compact: !standalone,
                                                   expanded: standalone || expandedDevices.contains(device.id),
                                                   rowControls: standalone ? rowControls : 0,
                                                   toggleExpanded: { toggleExpansion(device.id) },
                                                   editIcon: standalone ? { editingIcon = device } : nil)
                                    }
                                }
                            }
                        }
                    }.padding(.horizontal, 20).padding(.top, 4).padding(.bottom, 20)
                }
            }
        }
    }

    private var footer: some View {
        HStack(spacing: 5) {
            Image(systemName: model.snapshot.statusMessage == nil ? "checkmark.circle" : "exclamationmark.circle")
                .foregroundStyle(model.snapshot.statusMessage == nil ? Color.secondary : .orange)
            Text(model.snapshot.statusMessage == nil ? "更新于 \(model.snapshot.updated.formatted(date: .omitted, time: .shortened))" : "设备状态可能已过期")
            Spacer()
            if standalone {
                Text("收藏设备显示在小组件中")
            } else if let openStandalone {
                panelButton(action: openStandalone) {
                    Label("打开主窗口", systemImage: "macwindow").padding(.horizontal, 3)
                }.foregroundStyle(.primary)
            }
        }.font(.caption2).foregroundStyle(.secondary)
    }

    private var loginView: some View {
        VStack(spacing: 16) {
            if let qr = model.qr {
                Image(nsImage: qr).interpolation(.none).resizable().scaledToFit().frame(width: 230, height: 230).padding(12).background(.white, in: RoundedRectangle(cornerRadius: 12))
                Text("用米家 App 扫码并确认登录")
                Button("取消") { model.cancelLogin() }
            } else {
                Image(systemName: "qrcode.viewfinder").font(.system(size: 55)).foregroundStyle(.orange)
                Text("登录米家").font(.title2.weight(.semibold))
                Text("同步家庭和设备，在 Mac 上快速控制。").foregroundStyle(.secondary)
                Picker("服务器地区", selection: $model.region) {
                    ForEach(["cn", "sg", "tw", "de", "us", "ru", "in"], id: \.self) { Text($0.uppercased()).tag($0) }
                }.frame(width: 220)
                Button("扫码登录") { model.login() }.buttonStyle(.borderedProminent).tint(.orange).disabled(model.busy)
            }
        }
    }
}
