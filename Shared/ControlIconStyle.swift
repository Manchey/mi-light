import AppIntents
import AppKit

/// Per-control symbol choice. An absent preference uses the inferred icon,
/// including for controls configured in earlier app versions.
enum ControlIconStyle: String, AppEnum {
    case automatic, deskLamp, screenLamp, tableLamp, ceilingLamp, floorLamp, lightStrip
    case bulb, airConditioner, airPurifier, plug, fan, livingRoom, bedroom, kitchen
    case one, two, three, four, five, six, seven, eight, nine
    case recessedLight, panelLight, chandelier, ledBulb, multipleLights
    case beacon, flashlight, sun, moon, airQuality
    case humidity, humidifier, heater, temperature, cooling
    case heating, washer, dryer, dishwasher, refrigerator
    case oven, microwave, cooktop, leaf, water
    case speaker, television, desktopComputer, laptop, router
    case camera, videoCamera, bell, lock, door
    case garage, window, blinds, curtains, wallSwitch
    case outlet, bathroom, shower, study, home
    case building, stairs, garden, car, star
    case heart, bolt, letterA, letterB, letterC
    case letterD, letterE, letterF, letterG, letterH
    case letterI, letterJ, letterK, letterL, letterM
    case letterN, letterO, letterP, letterQ, letterR
    case letterS, letterT, letterU, letterV, letterW
    case letterX, letterY, letterZ

    static let typeDisplayRepresentation: TypeDisplayRepresentation = "开关图标"
    static let caseDisplayRepresentations: [Self: DisplayRepresentation] = [
        .automatic: .init(title: "自动识别"),
        .deskLamp: .init(title: "台灯", image: .init(systemName: "lamp.desk.fill")),
        .screenLamp: .init(title: "屏幕灯", image: .init(systemName: "display")),
        .tableLamp: .init(title: "床头灯", image: .init(systemName: "lamp.table.fill")),
        .ceilingLamp: .init(title: "吸顶灯", image: .init(systemName: "lamp.ceiling.fill")),
        .floorLamp: .init(title: "落地灯", image: .init(systemName: "lamp.floor.fill")),
        .lightStrip: .init(title: "灯带", image: .init(systemName: "light.strip.2.fill")),
        .bulb: .init(title: "灯泡", image: .init(systemName: "lightbulb.fill")),
        .airConditioner: .init(title: "空调", image: .init(systemName: "air.conditioner.horizontal.fill")),
        .airPurifier: .init(title: "净化器", image: .init(systemName: "air.purifier.fill")),
        .plug: .init(title: "插座", image: .init(systemName: "powerplug.fill")),
        .fan: .init(title: "风扇", image: .init(systemName: "fan.fill")),
        .livingRoom: .init(title: "客厅", image: .init(systemName: "sofa.fill")),
        .bedroom: .init(title: "卧室", image: .init(systemName: "bed.double.fill")),
        .kitchen: .init(title: "厨房", image: .init(systemName: "fork.knife")),
        .one: .init(title: "编号 1", image: .init(systemName: "1.circle.fill")),
        .two: .init(title: "编号 2", image: .init(systemName: "2.circle.fill")),
        .three: .init(title: "编号 3", image: .init(systemName: "3.circle.fill")),
        .four: .init(title: "编号 4", image: .init(systemName: "4.circle.fill")),
        .five: .init(title: "编号 5", image: .init(systemName: "5.circle.fill")),
        .six: .init(title: "编号 6", image: .init(systemName: "6.circle.fill")),
        .seven: .init(title: "编号 7", image: .init(systemName: "7.circle.fill")),
        .eight: .init(title: "编号 8", image: .init(systemName: "8.circle.fill")),
        .nine: .init(title: "编号 9", image: .init(systemName: "9.circle.fill")),
        .recessedLight: .init(title: "筒灯", image: .init(systemName: "light.recessed.fill")),
        .panelLight: .init(title: "面板灯", image: .init(systemName: "light.panel.fill")),
        .chandelier: .init(title: "吊灯", image: .init(systemName: "chandelier.fill")),
        .ledBulb: .init(title: "LED 灯", image: .init(systemName: "lightbulb.led.fill")),
        .multipleLights: .init(title: "多盏灯", image: .init(systemName: "lightbulb.2.fill")),
        .beacon: .init(title: "氛围灯", image: .init(systemName: "light.beacon.max.fill")),
        .flashlight: .init(title: "手电筒", image: .init(systemName: "flashlight.on.fill")),
        .sun: .init(title: "日光", image: .init(systemName: "sun.max.fill")),
        .moon: .init(title: "夜灯", image: .init(systemName: "moon.stars.fill")),
        .airQuality: .init(title: "空气质量", image: .init(systemName: "aqi.medium")),
        .humidity: .init(title: "湿度", image: .init(systemName: "humidity.fill")),
        .humidifier: .init(title: "加湿器", image: .init(systemName: "humidifier.fill")),
        .heater: .init(title: "暖风机", image: .init(systemName: "heater.vertical.fill")),
        .temperature: .init(title: "温度", image: .init(systemName: "thermometer")),
        .cooling: .init(title: "制冷", image: .init(systemName: "snowflake")),
        .heating: .init(title: "制热", image: .init(systemName: "flame.fill")),
        .washer: .init(title: "洗衣机", image: .init(systemName: "washer.fill")),
        .dryer: .init(title: "烘干机", image: .init(systemName: "dryer.fill")),
        .dishwasher: .init(title: "洗碗机", image: .init(systemName: "dishwasher.fill")),
        .refrigerator: .init(title: "冰箱", image: .init(systemName: "refrigerator.fill")),
        .oven: .init(title: "烤箱", image: .init(systemName: "oven.fill")),
        .microwave: .init(title: "微波炉", image: .init(systemName: "microwave.fill")),
        .cooktop: .init(title: "灶台", image: .init(systemName: "cooktop.fill")),
        .leaf: .init(title: "植物", image: .init(systemName: "leaf.fill")),
        .water: .init(title: "水", image: .init(systemName: "water.waves")),
        .speaker: .init(title: "音响", image: .init(systemName: "speaker.wave.2.fill")),
        .television: .init(title: "电视", image: .init(systemName: "tv.fill")),
        .desktopComputer: .init(title: "电脑", image: .init(systemName: "desktopcomputer")),
        .laptop: .init(title: "笔记本", image: .init(systemName: "laptopcomputer")),
        .router: .init(title: "路由器", image: .init(systemName: "wifi.router.fill")),
        .camera: .init(title: "相机", image: .init(systemName: "camera.fill")),
        .videoCamera: .init(title: "摄像头", image: .init(systemName: "video.fill")),
        .bell: .init(title: "门铃", image: .init(systemName: "bell.fill")),
        .lock: .init(title: "门锁", image: .init(systemName: "lock.fill")),
        .door: .init(title: "门", image: .init(systemName: "door.left.hand.closed")),
        .garage: .init(title: "车库", image: .init(systemName: "door.garage.closed")),
        .window: .init(title: "窗户", image: .init(systemName: "window.casement.closed")),
        .blinds: .init(title: "百叶窗", image: .init(systemName: "blinds.horizontal.closed")),
        .curtains: .init(title: "窗帘", image: .init(systemName: "curtains.closed")),
        .wallSwitch: .init(title: "墙壁开关", image: .init(systemName: "switch.2")),
        .outlet: .init(title: "墙壁插座", image: .init(systemName: "poweroutlet.type.a.fill")),
        .bathroom: .init(title: "浴室", image: .init(systemName: "bathtub.fill")),
        .shower: .init(title: "淋浴", image: .init(systemName: "shower.fill")),
        .study: .init(title: "书房", image: .init(systemName: "books.vertical.fill")),
        .home: .init(title: "全屋", image: .init(systemName: "house.fill")),
        .building: .init(title: "楼宇", image: .init(systemName: "building.2.fill")),
        .stairs: .init(title: "楼梯", image: .init(systemName: "stairs")),
        .garden: .init(title: "花园", image: .init(systemName: "tree.fill")),
        .car: .init(title: "汽车", image: .init(systemName: "car.fill")),
        .star: .init(title: "星标", image: .init(systemName: "star.fill")),
        .heart: .init(title: "爱心", image: .init(systemName: "heart.fill")),
        .bolt: .init(title: "闪电", image: .init(systemName: "bolt.fill")),
        .letterA: .init(title: "字母 A", image: .init(systemName: "a.circle.fill")),
        .letterB: .init(title: "字母 B", image: .init(systemName: "b.circle.fill")),
        .letterC: .init(title: "字母 C", image: .init(systemName: "c.circle.fill")),
        .letterD: .init(title: "字母 D", image: .init(systemName: "d.circle.fill")),
        .letterE: .init(title: "字母 E", image: .init(systemName: "e.circle.fill")),
        .letterF: .init(title: "字母 F", image: .init(systemName: "f.circle.fill")),
        .letterG: .init(title: "字母 G", image: .init(systemName: "g.circle.fill")),
        .letterH: .init(title: "字母 H", image: .init(systemName: "h.circle.fill")),
        .letterI: .init(title: "字母 I", image: .init(systemName: "i.circle.fill")),
        .letterJ: .init(title: "字母 J", image: .init(systemName: "j.circle.fill")),
        .letterK: .init(title: "字母 K", image: .init(systemName: "k.circle.fill")),
        .letterL: .init(title: "字母 L", image: .init(systemName: "l.circle.fill")),
        .letterM: .init(title: "字母 M", image: .init(systemName: "m.circle.fill")),
        .letterN: .init(title: "字母 N", image: .init(systemName: "n.circle.fill")),
        .letterO: .init(title: "字母 O", image: .init(systemName: "o.circle.fill")),
        .letterP: .init(title: "字母 P", image: .init(systemName: "p.circle.fill")),
        .letterQ: .init(title: "字母 Q", image: .init(systemName: "q.circle.fill")),
        .letterR: .init(title: "字母 R", image: .init(systemName: "r.circle.fill")),
        .letterS: .init(title: "字母 S", image: .init(systemName: "s.circle.fill")),
        .letterT: .init(title: "字母 T", image: .init(systemName: "t.circle.fill")),
        .letterU: .init(title: "字母 U", image: .init(systemName: "u.circle.fill")),
        .letterV: .init(title: "字母 V", image: .init(systemName: "v.circle.fill")),
        .letterW: .init(title: "字母 W", image: .init(systemName: "w.circle.fill")),
        .letterX: .init(title: "字母 X", image: .init(systemName: "x.circle.fill")),
        .letterY: .init(title: "字母 Y", image: .init(systemName: "y.circle.fill")),
        .letterZ: .init(title: "字母 Z", image: .init(systemName: "z.circle.fill")),
    ]

    var symbol: String? {
        switch self {
        case .automatic: nil
        case .deskLamp: "lamp.desk.fill"
        case .screenLamp: "display"
        case .tableLamp: "lamp.table.fill"
        case .ceilingLamp: "lamp.ceiling.fill"
        case .floorLamp: "lamp.floor.fill"
        case .lightStrip: "light.strip.2.fill"
        case .bulb: "lightbulb.fill"
        case .airConditioner: "air.conditioner.horizontal.fill"
        case .airPurifier: "air.purifier.fill"
        case .plug: "powerplug.fill"
        case .fan: "fan.fill"
        case .livingRoom: "sofa.fill"
        case .bedroom: "bed.double.fill"
        case .kitchen: "fork.knife"
        case .one: "1.circle.fill"
        case .two: "2.circle.fill"
        case .three: "3.circle.fill"
        case .four: "4.circle.fill"
        case .five: "5.circle.fill"
        case .six: "6.circle.fill"
        case .seven: "7.circle.fill"
        case .eight: "8.circle.fill"
        case .nine: "9.circle.fill"
        case .recessedLight: "light.recessed.fill"
        case .panelLight: "light.panel.fill"
        case .chandelier: "chandelier.fill"
        case .ledBulb: "lightbulb.led.fill"
        case .multipleLights: "lightbulb.2.fill"
        case .beacon: "light.beacon.max.fill"
        case .flashlight: "flashlight.on.fill"
        case .sun: "sun.max.fill"
        case .moon: "moon.stars.fill"
        case .airQuality: "aqi.medium"
        case .humidity: "humidity.fill"
        case .humidifier: "humidifier.fill"
        case .heater: "heater.vertical.fill"
        case .temperature: "thermometer"
        case .cooling: "snowflake"
        case .heating: "flame.fill"
        case .washer: "washer.fill"
        case .dryer: "dryer.fill"
        case .dishwasher: "dishwasher.fill"
        case .refrigerator: "refrigerator.fill"
        case .oven: "oven.fill"
        case .microwave: "microwave.fill"
        case .cooktop: "cooktop.fill"
        case .leaf: "leaf.fill"
        case .water: "water.waves"
        case .speaker: "speaker.wave.2.fill"
        case .television: "tv.fill"
        case .desktopComputer: "desktopcomputer"
        case .laptop: "laptopcomputer"
        case .router: "wifi.router.fill"
        case .camera: "camera.fill"
        case .videoCamera: "video.fill"
        case .bell: "bell.fill"
        case .lock: "lock.fill"
        case .door: "door.left.hand.closed"
        case .garage: "door.garage.closed"
        case .window: "window.casement.closed"
        case .blinds: "blinds.horizontal.closed"
        case .curtains: "curtains.closed"
        case .wallSwitch: "switch.2"
        case .outlet: "poweroutlet.type.a.fill"
        case .bathroom: "bathtub.fill"
        case .shower: "shower.fill"
        case .study: "books.vertical.fill"
        case .home: "house.fill"
        case .building: "building.2.fill"
        case .stairs: "stairs"
        case .garden: "tree.fill"
        case .car: "car.fill"
        case .star: "star.fill"
        case .heart: "heart.fill"
        case .bolt: "bolt.fill"
        case .letterA: "a.circle.fill"
        case .letterB: "b.circle.fill"
        case .letterC: "c.circle.fill"
        case .letterD: "d.circle.fill"
        case .letterE: "e.circle.fill"
        case .letterF: "f.circle.fill"
        case .letterG: "g.circle.fill"
        case .letterH: "h.circle.fill"
        case .letterI: "i.circle.fill"
        case .letterJ: "j.circle.fill"
        case .letterK: "k.circle.fill"
        case .letterL: "l.circle.fill"
        case .letterM: "m.circle.fill"
        case .letterN: "n.circle.fill"
        case .letterO: "o.circle.fill"
        case .letterP: "p.circle.fill"
        case .letterQ: "q.circle.fill"
        case .letterR: "r.circle.fill"
        case .letterS: "s.circle.fill"
        case .letterT: "t.circle.fill"
        case .letterU: "u.circle.fill"
        case .letterV: "v.circle.fill"
        case .letterW: "w.circle.fill"
        case .letterX: "x.circle.fill"
        case .letterY: "y.circle.fill"
        case .letterZ: "z.circle.fill"
        }
    }

    /// A native SF Symbol name can override the curated selection. An invalid
    /// or unavailable system symbol falls back to the chosen or inferred icon.
    static func resolve(customName: String?, selected: Self?, automatic: String) -> String {
        if let name = customName?.trimmingCharacters(in: .whitespacesAndNewlines),
           !name.isEmpty, name.count <= 128,
           NSImage(systemSymbolName: name, accessibilityDescription: nil) != nil {
            return name
        }
        return selected?.symbol ?? automatic
    }
}
