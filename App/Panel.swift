import SwiftUI
import MijiaCore

struct Panel: View {
    @Bindable var model: Model
    @Bindable var settings = PresentationSettings.shared
    var standalone = false
    var openStandalone: (() -> Void)? = nil
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency
    @Environment(\.colorSchemeContrast) private var colorContrast
    @State private var home: String?
    @State private var search = ""
    @FocusState private var searchFocused: Bool
    @State private var filter: DeviceFilter = .all
    @State private var selection: SidebarDestination? = .all
    @State private var expandedDevices: Set<String> = []
    @State private var compactRoom: DeviceRoom?
    @State private var editingIcon: Device?
    @State private var sidebarWidth: CGFloat = 184
    @State private var sidebarDragStart: CGFloat?
    @State private var editingScene: CustomScene?
    @State private var deletingScene: CustomScene?

    private var query: String { (standalone ? settings.windowSearch : search).trimmingCharacters(in: .whitespacesAndNewlines) }
    private struct DeviceSection: Identifiable {
        var id: String
        var title: String
        var devices: [Device]
    }
    private enum SidebarDestination: Hashable {
        case all, favorites, active, room(DeviceRoom), scenes, environment, settings
    }
    private enum DeviceFilter: String, CaseIterable {
        case all = "全部", favorites = "收藏", active = "开启中", scenes = "场景", environment = "环境"
        var icon: String {
            switch self {
            case .all: "square.grid.2x2"
            case .favorites: "star"
            case .active: "power"
            case .scenes: "sparkles"
            case .environment: "thermometer.medium"
            }
        }
    }
    private var homes: [String] { Array(Set(model.snapshot.devices.map(\.home))).sorted() }
    private var allHomeDevices: [Device] { model.snapshot.devices.filter { home == nil || $0.home == home } }
    private var homeDevices: [Device] { allHomeDevices.filter { $0.kind != "environment-sensor" } }
    private var environmentalDevices: [Device] {
        allHomeDevices.filter { device in
            !device.environmentControls.isEmpty && (standalone || compactRoom == nil || device.roomKey == compactRoom)
        }
    }
    private var rooms: [DeviceRoom] {
        Array(Set(allHomeDevices.map(\.roomKey)))
            .sorted { ($0.home, $0.name, $0.identifier ?? "") < ($1.home, $1.name, $1.identifier ?? "") }
    }
    private var activeCount: Int { homeDevices.filter { $0.online && $0.power?.boolean == true }.count }
    private var favoriteCount: Int { homeDevices.filter { model.snapshot.favorites.contains($0.id) }.count }
    private var selectedRoom: String? {
        if case let .room(room) = selection { return room.name }
        return nil
    }
    private var effectiveFilter: DeviceFilter {
        guard standalone else { return filter }
        switch selection {
        case .favorites: return .favorites
        case .active: return .active
        case .scenes: return .scenes
        case .environment: return .environment
        default: return .all
        }
    }
    private var title: String {
        if !standalone { return "Mi Light" }
        switch selection {
        case .all: return "全部设备"
        case .favorites: return "收藏设备"
        case .active: return "开启中的设备"
        case .room(let room): return room.name
        case .scenes: return "场景"
        case .environment: return "家庭环境"
        case .settings: return "设置"
        case nil: return "全部设备"
        }
    }
    private var visible: [Device] {
        return homeDevices.filter { device in
            let matches = query.isEmpty || device.name.localizedCaseInsensitiveContains(query) || device.room.localizedCaseInsensitiveContains(query) || model.snapshot.displayName(device).localizedCaseInsensitiveContains(query) || (device.room + device.name).localizedCaseInsensitiveContains(query)
            guard matches else { return false }
            if standalone, case let .room(room) = selection, device.roomKey != room { return false }
            if !standalone, let compactRoom, device.roomKey != compactRoom { return false }
            switch effectiveFilter {
            case .all: return true
            case .favorites: return model.snapshot.favorites.contains(device.id)
            case .active: return device.online && device.power?.boolean == true
            case .scenes, .environment: return false
            }
        }
    }
    var body: some View {
        Group {
            if standalone {
                HStack(spacing: 0) {
                    sidebar.frame(width: sidebarWidth)
                    sidebarDivider
                    content.frame(maxWidth: .infinity, maxHeight: .infinity)
                }
            } else {
                content
            }
        }
        // The AppKit window supplies the menu background. Keep the hosting content
        // transparent so the glass can sample the desktop behind the window.
        .background {
            if standalone {
                Color(nsColor: .windowBackgroundColor)
            } else if reduceTransparency {
                Color(nsColor: .windowBackgroundColor)
                    .clipShape(RoundedRectangle(cornerRadius: 28))
            }
        }
        .sheet(item: $editingIcon) { device in
            DeviceIconPicker(device: device, current: model.snapshot.deviceIcons?[device.id] ?? "", displayName: model.snapshot.displayName(device)) { symbol in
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
            if case let .room(room) = selection, !values.contains(room) { selection = .all }
        }
        .onChange(of: effectiveFilter) { _, value in
            Diagnostics.event("ui.section.changed", ["surface": standalone ? "window" : "menu", "section": String(describing: value)])
            if value != .scenes { editingScene = nil }
        }
        .onAppear { applyWindowCommand() }
        .onChange(of: settings.windowCommand) { _, _ in applyWindowCommand() }
        .onChange(of: model.signedIn) { _, signedIn in
            if !signedIn { selection = .settings }
            else if selection == .settings { selection = .all }
        }
    }

    private var sidebarDivider: some View {
        Rectangle().fill(Color(nsColor: .separatorColor))
            .frame(width: 1)
            .overlay {
                Color.clear.frame(width: 10).contentShape(Rectangle())
                    .gesture(DragGesture(minimumDistance: 0).onChanged { value in
                        if sidebarDragStart == nil { sidebarDragStart = sidebarWidth }
                        sidebarWidth = min(219, max(160, (sidebarDragStart ?? sidebarWidth) + value.translation.width))
                    }.onEnded { _ in sidebarDragStart = nil })
                    .onHover { hovering in
                        if hovering { NSCursor.resizeLeftRight.set() }
                        else { NSCursor.arrow.set() }
                    }
            }
            .accessibilityLabel("调整侧边栏宽度")
            .accessibilityValue("\(Int(sidebarWidth))")
            .accessibilityAdjustableAction { direction in
                switch direction {
                case .increment: sidebarWidth = min(219, sidebarWidth + 10)
                case .decrement: sidebarWidth = max(160, sidebarWidth - 10)
                @unknown default: break
                }
            }
    }

    private func applyWindowCommand() {
        guard standalone, let command = settings.windowCommand else { return }
        settings.windowCommand = nil
        switch command {
        case .settings:
            selection = .settings
        case .search:
            if selection == .settings { selection = .all }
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
                    if !standalone { filters.padding(.horizontal, 14).padding(.vertical, 8) }
                    if effectiveFilter == .scenes {
                        sceneList
                    } else if effectiveFilter == .environment {
                        EnvironmentPanel(model: model, devices: environmentalDevices, query: query, compact: !standalone)
                    } else if standalone {
                        deviceGrid.padding(.top, 8)
                    } else {
                        compactDeviceList
                    }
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
            Text("Mi Light").font(.headline)
                .padding(.horizontal, 16).padding(.top, 17)
            if model.signedIn && homes.count > 1 {
                homePicker.padding(.horizontal, 12)
            }
            List(selection: $selection) {
                if model.signedIn {
                    Section("设备") {
                        sidebarRow("全部设备", icon: "square.grid.2x2", count: homeDevices.count).tag(SidebarDestination.all)
                        sidebarRow("收藏", icon: "star", count: favoriteCount).tag(SidebarDestination.favorites)
                        sidebarRow("开启中", icon: "power", count: activeCount).tag(SidebarDestination.active)
                        sidebarRow("场景", icon: "sparkles", count: model.scenes.count + model.customScenes.count).tag(SidebarDestination.scenes)
                        sidebarRow("环境", icon: "thermometer.medium", count: environmentalDevices.count).tag(SidebarDestination.environment)
                    }
                    Section("房间") {
                        ForEach(Array(Set(homeDevices.map { $0.home })).sorted(), id: \.self) { homeName in
                            if homes.count > 1 && home == nil {
                                Text(homeName).font(.caption).foregroundStyle(.secondary)
                            }
                            ForEach(rooms.filter { room in room.home == homeName && homeDevices.contains { $0.roomKey == room } }, id: \.self) { room in
                                sidebarRow(room.name, icon: "door.left.hand.open", count: homeDevices.filter { $0.roomKey == room }.count)
                                    .tag(SidebarDestination.room(room))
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
                Button("同步家庭与设备") { Task { await model.sync() } }.disabled(model.busy || !model.deviceOperations.isEmpty || model.runningScene != nil)
                Button("退出米家账号", role: .destructive) { Task { await model.logout() } }.disabled(model.busy)
            }
            Section("菜单栏") {
                Toggle("显示菜单栏图标", isOn: $settings.menuBarVisible)
                Toggle("彩色菜单栏图标（开启设备时亮橙色）", isOn: $settings.coloredMenuBarIcon)
                Toggle("点击菜单栏打开独立面板", isOn: $settings.clickOpensWindow)
                Toggle("紧凑显示设备", isOn: $settings.compactMenuRows)
            }
            Section("诊断") {
                Button("打开诊断日志文件夹") { Diagnostics.revealDirectory() }
                Text("日志保存在本机，记录刷新、控制请求及无响应诊断。").font(.caption).foregroundStyle(.secondary)
            }
        }.formStyle(.grouped)
    }

    private var headerSummary: String {
        switch effectiveFilter {
        case .scenes: "\(visibleScenes.count + visibleCustomScenes.count) 个场景"
        case .environment: "\(environmentalDevices.count) 台环境设备"
        default: "\(visible.count) 台设备 · \(visible.filter { $0.online && $0.power?.boolean == true }.count) 台开启"
        }
    }

    private var header: some View {
        HStack(spacing: 10) {
            if !standalone {
                Image("MiLightMark").resizable().scaledToFit().frame(width: 25, height: 25)
            }
            VStack(alignment: .leading, spacing: 3) {
                Text(model.signedIn ? title : "登录米家").font(standalone ? .title2.weight(.semibold) : .headline.weight(.semibold))
                if model.signedIn && (!standalone || selection != .settings) {
                    Text(headerSummary)
                        .font(.system(size: 12)).foregroundStyle(.secondary)
                }
            }
            Spacer(minLength: 8)
            if model.busy { ProgressView().controlSize(.small).accessibilityLabel("正在同步") }
            if !standalone && model.signedIn {
                panelButton(action: { Task { await model.sync() } }) {
                    Image(systemName: "arrow.clockwise").frame(width: 28, height: 28)
                }.help("同步家庭、房间和设备状态").disabled(model.busy || !model.deviceOperations.isEmpty || model.runningScene != nil)
            }
            if !standalone {
                Menu {
                    if let openStandalone { Button("打开独立面板", action: openStandalone) }
                    Button(settings.menuBarVisible ? "隐藏菜单栏图标" : "显示菜单栏图标") {
                        if settings.menuBarVisible, !standalone { openStandalone?() }
                        settings.menuBarVisible.toggle()
                    }
                    Toggle("点击菜单栏打开独立面板", isOn: $settings.clickOpensWindow)
                    Toggle("紧凑显示设备", isOn: $settings.compactMenuRows)
                    Toggle("彩色菜单栏图标", isOn: $settings.coloredMenuBarIcon)
                    if model.signedIn {
                        Divider()
                        Button("同步家庭与设备") { Task { await model.sync() } }
                            .disabled(model.busy || !model.deviceOperations.isEmpty || model.runningScene != nil)
                        Button("退出米家账号") { Task { await model.logout() } }
                    }
                    Divider()
                    Button("退出 Mi Light") { NSApplication.shared.terminate(nil) }
                } label: {
                    Image(systemName: standalone ? "ellipsis.circle" : "ellipsis")
                        .font(.system(size: 16, weight: .semibold))
                        .frame(minWidth: 28, minHeight: 28)
                }.menuStyle(.borderlessButton).fixedSize().help("更多设置")
            }
        }
    }

    private func panelButton<Label: View>(action: @escaping () -> Void, @ViewBuilder label: () -> Label) -> some View {
        Button(action: action, label: label).buttonStyle(.borderless)
    }

    private var searchField: some View {
        HStack(spacing: 7) {
            Image(systemName: "magnifyingglass").foregroundStyle(.secondary)
            TextField(effectiveFilter == .scenes ? "搜索场景" : effectiveFilter == .environment ? "搜索环境读数" : "搜索设备或房间", text: $search).textFieldStyle(.plain).focused($searchFocused)
            if !search.isEmpty {
                Button { search = "" } label: { Image(systemName: "xmark.circle.fill").foregroundStyle(.secondary) }
                    .buttonStyle(.plain).accessibilityLabel("清除搜索")
            }
        }
        .padding(.horizontal, 11).padding(.vertical, 8)
        .background(Color(nsColor: .controlBackgroundColor).opacity(standalone || reduceTransparency || colorContrast == .increased ? 1 : 0.72),
                    in: RoundedRectangle(cornerRadius: 9))
        .overlay { RoundedRectangle(cornerRadius: 9).strokeBorder(Color.primary.opacity(colorContrast == .increased ? 0.40 : 0.10)) }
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
                if effectiveFilter != .scenes && rooms.count > 1 {
                    Picker("房间", selection: $compactRoom) {
                        Text("全部房间").tag(DeviceRoom?.none)
                        ForEach(rooms, id: \.self) { room in
                            Text(homes.count > 1 && home == nil ? "\(room.home) · \(room.name)" : room.name).tag(Optional(room))
                        }
                    }.labelsHidden().frame(maxWidth: 125)
                }
            }
            HStack(spacing: 5) {
                ForEach(DeviceFilter.allCases, id: \.self) { item in
                    Button { filter = item } label: {
                        Label(item.rawValue, systemImage: item.icon)
                            .font(.system(size: 12, weight: filter == item ? .semibold : .regular))
                            .foregroundStyle(filter == item ? .primary : .secondary)
                            .padding(.horizontal, 7)
                            .frame(height: 28)
                            .background(filter == item ? Color.primary.opacity(0.11) : Color.clear, in: Capsule())
                            .contentShape(Capsule())
                    }
                    .buttonStyle(.plain)
                    .accessibilityAddTraits(filter == item ? .isSelected : [])
                }
                Spacer(minLength: 0)
            }

        }
    }

    private var compactSections: [DeviceSection] {
        let devices = visible
        if filter == .favorites {
            let ordered = model.snapshot.favorites.compactMap { id in devices.first { $0.id == id } }
            return ordered.isEmpty ? [] : [.init(id: "favorites", title: "收藏", devices: ordered)]
        }
        let priority = Dictionary(model.snapshot.favorites.enumerated().map { ($0.element, $0.offset) },
                                  uniquingKeysWith: { first, _ in first })
        func rank(_ devices: [Device]) -> Int {
            devices.compactMap { priority[$0.id] }.min() ?? Int.max
        }
        var sections = rooms.compactMap { room -> DeviceSection? in
            let roomDevices = devices.filter { $0.roomKey == room }
            guard !roomDevices.isEmpty else { return nil }
            let title = homes.count > 1 && home == nil ? "\(room.home) · \(room.name)" : room.name
            let ordered = roomDevices.enumerated().sorted {
                let lhs = priority[$0.element.id] ?? Int.max
                let rhs = priority[$1.element.id] ?? Int.max
                return lhs == rhs ? $0.offset < $1.offset : lhs < rhs
            }.map(\.element)
            return .init(id: "room:\(room.identifier ?? "\(room.home)·\(room.name)")",
                         title: title, devices: ordered)
        }
        if filter == .all {
            sections = sections.enumerated().sorted {
                let lhs = rank($0.element.devices)
                let rhs = rank($1.element.devices)
                return lhs == rhs ? $0.offset < $1.offset : lhs < rhs
            }.map(\.element)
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
                                Text(section.title).font(.system(size: 13, weight: .semibold)).foregroundStyle(.primary)
                                Spacer()
                            }.padding(.horizontal, 3)
                            VStack(spacing: 0) {
                                ForEach(section.devices) { device in
                                    if device.id != section.devices.first?.id { Divider().padding(.leading, 48) }
                                    DeviceCard(device: device, model: model, compact: true,
                                               expanded: expandedDevices.contains(device.id), rowControls: 0,
                                               toggleExpanded: { toggleExpansion(device.id) },
                                               showRoom: section.id == "favorites", dense: settings.compactMenuRows)
                                }
                            }
                            .background(Color(nsColor: .controlBackgroundColor).opacity(reduceTransparency || colorContrast == .increased ? 1 : 0.62),
                                        in: RoundedRectangle(cornerRadius: 15))
                            .clipShape(RoundedRectangle(cornerRadius: 15))
                            .overlay { RoundedRectangle(cornerRadius: 15).strokeBorder(Color.primary.opacity(colorContrast == .increased ? 0.40 : 0.10)) }
                        }
                    }
                }.padding(.horizontal, 14).padding(.top, 3).padding(.bottom, 12)
            }
        }
    }

    private var visibleScenes: [ManualScene] {
        model.scenes.filter { scene in
            (home == nil || scene.home == home)
                && (query.isEmpty || scene.name.localizedCaseInsensitiveContains(query) || scene.home.localizedCaseInsensitiveContains(query))
        }
    }

    private var visibleCustomScenes: [CustomScene] {
        model.customScenes.filter { query.isEmpty || $0.name.localizedCaseInsensitiveContains(query) }
    }

    @ViewBuilder private var sceneList: some View {
        if let editingScene {
            SceneEditor(snapshot: model.snapshot, scene: editingScene, cancel: {
                self.editingScene = nil
            }, save: { scene in
                guard model.saveCustomScene(scene) else { return false }
                self.editingScene = nil
                return true
            }).id(editingScene.id)
        } else {
            ScrollView {
                VStack(alignment: .leading, spacing: 10) {
                    HStack {
                        Text("自定义场景").font(.headline)
                        Spacer()
                        Button {
                            editingScene = CustomScene(name: "", actions: [])
                        } label: {
                            Label("新建", systemImage: "plus")
                        }.buttonStyle(.bordered)
                            .disabled(model.runningScene != nil)
                    }
                    if visibleCustomScenes.isEmpty {
                        Text(query.isEmpty ? "将任意房间的设备组合成一键操作。" : "没有匹配的自定义场景")
                            .font(.caption).foregroundStyle(.secondary).padding(.vertical, 8)
                    }
                    ForEach(visibleCustomScenes) { scene in
                        sceneRow(id: scene.runID, name: scene.name, detail: "\(scene.actions.count) 台设备", edit: {
                            editingScene = scene
                        }, remove: {
                            deletingScene = scene
                        }, run: {
                            Task { await model.runCustomScene(scene) }
                        })
                    }
                    Text("米家场景").font(.headline).padding(.top, 8)
                    if let error = model.sceneDiscoveryError {
                        Label(error, systemImage: "exclamationmark.circle").font(.caption).foregroundStyle(.secondary)
                    }
                    if visibleScenes.isEmpty {
                        Text(query.isEmpty ? "暂无手动场景" : "没有匹配的米家场景")
                            .font(.caption).foregroundStyle(.secondary).padding(.vertical, 8)
                    }
                    ForEach(visibleScenes) { scene in
                        sceneRow(id: scene.id, name: scene.name, detail: scene.home, run: {
                            Task { await model.runScene(scene) }
                        })
                    }
                }.padding(.horizontal, standalone ? 20 : 14).padding(.vertical, 8)
            }
            .confirmationDialog("删除组合场景？", isPresented: Binding(get: { deletingScene != nil }, set: {
                if !$0 { deletingScene = nil }
            }), presenting: deletingScene) { scene in
                Button("删除", role: .destructive) { model.deleteCustomScene(scene); deletingScene = nil }
            } message: { scene in Text(scene.name) }
        }
    }

    private func sceneRow(id: String, name: String, detail: String, edit: (() -> Void)? = nil,
                          remove: (() -> Void)? = nil, run: @escaping () -> Void) -> some View {
        HStack(spacing: 10) {
            Image(systemName: "sparkles").font(.system(size: 18, weight: .medium))
                .foregroundStyle(.secondary).frame(width: 32, height: 32)
            VStack(alignment: .leading, spacing: 3) {
                Text(name).font(.system(size: 13, weight: .semibold)).lineLimit(1)
                if let result = model.sceneResults[id] {
                    Text(result).font(.caption).foregroundStyle(model.sceneFailures.contains(id) ? .red : .secondary)
                        .lineLimit(1).help(result)
                } else {
                    Text(detail).font(.caption).foregroundStyle(.secondary)
                }
            }
            Spacer()
            if model.runningScene == id {
                ProgressView().controlSize(.small)
            } else {
                if let edit, let remove {
                    Menu {
                        Button("编辑", action: edit)
                        Button("删除", role: .destructive, action: remove)
                    } label: { Image(systemName: "ellipsis.circle") }
                        .menuStyle(.borderlessButton).fixedSize()
                        .disabled(model.runningScene != nil)
                        .accessibilityLabel("管理场景 \(name)")
                }
                Button(action: run) { Label("执行", systemImage: "play.fill") }
                    .buttonStyle(.bordered)
                    .disabled(model.busy || !model.deviceOperations.isEmpty || model.runningScene != nil)
                    .accessibilityLabel("执行场景 \(name)")
            }
        }.padding(10)
            .background(Color(nsColor: .controlBackgroundColor).opacity(standalone || reduceTransparency ? 1 : 0.62),
                        in: RoundedRectangle(cornerRadius: 13))
    }

    private func toggleExpansion(_ id: String) {
        if expandedDevices.contains(id) { expandedDevices.remove(id) }
        else { expandedDevices.insert(id) }
    }

    private var standaloneSections: [DeviceSection] {
        if effectiveFilter == .favorites {
            let devices = model.snapshot.favorites.compactMap { id in visible.first { $0.id == id } }
            return devices.isEmpty ? [] : [.init(id: "favorites", title: "收藏", devices: devices)]
        }
        return rooms.compactMap { room in
            let devices = visible.filter { $0.roomKey == room }
            guard !devices.isEmpty else { return nil }
            let title = home == nil && homes.count > 1 ? "\(room.home) · \(room.name)" : room.name
            return .init(id: "room:\(room.identifier ?? "\(room.home)·\(room.name)")", title: title, devices: devices)
        }
    }

    private var deviceGrid: some View {
        GeometryReader { geometry in
            let width = max(1, geometry.size.width - 40)
            let columns = max(1, Int((width + 12) / 302))
            let cardWidth = max(1, (width - CGFloat(columns - 1) * 12) / CGFloat(columns))
            ScrollView {
                if visible.isEmpty {
                    ContentUnavailableView(query.isEmpty && effectiveFilter == .favorites ? "暂无收藏设备" : query.isEmpty && effectiveFilter == .active ? "没有开启的设备" : "没有匹配的设备",
                                           systemImage: effectiveFilter == .favorites ? "star" : "magnifyingglass",
                                           description: Text(query.isEmpty && effectiveFilter == .favorites ? "点击设备卡片上的星标即可收藏。" : "试试其他搜索词或筛选条件。"))
                        .frame(maxWidth: .infinity).padding(.top, 24)
                } else {
                    VStack(alignment: .leading, spacing: 20) {
                        ForEach(standaloneSections) { section in
                            let devices = section.devices
                            VStack(alignment: .leading, spacing: 9) {
                                HStack {
                                    Text(section.title)
                                        .font(.headline.weight(.semibold))
                                    Spacer()
                                }.padding(.horizontal, 2)
                                ForEach(0..<((devices.count + columns - 1) / columns), id: \.self) { row in
                                    let start = row * columns
                                    let end = min(start + columns, devices.count)
                                    let rowDevices = devices[start..<end]
                                    let rowControls = rowDevices.map { $0.presentationControls.count }.max() ?? 0
                                    HStack(alignment: .top, spacing: 12) {
                                        ForEach(rowDevices) { device in
                                            DeviceCard(device: device, model: model,
                                                       compact: false, expanded: true, rowControls: rowControls,
                                                       toggleExpanded: { toggleExpansion(device.id) },
                                                       showRoom: section.id == "favorites",
                                                       editIcon: { editingIcon = device })
                                                .frame(width: cardWidth)
                                        }
                                        Spacer(minLength: 0)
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
            if !standalone, let openStandalone {
                panelButton(action: openStandalone) {
                    Label("打开主窗口", systemImage: "macwindow").padding(.horizontal, 3)
                }.foregroundStyle(.primary)
            }
        }.font(.system(size: 12)).foregroundStyle(.secondary)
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
                Button("扫码登录") { model.login() }.buttonStyle(.borderedProminent).tint(.orange).disabled(model.busy || !model.deviceOperations.isEmpty || model.runningScene != nil)
            }
        }
    }
}
