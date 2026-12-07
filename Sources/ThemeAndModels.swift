import SwiftUI

enum ChassisSkin: String, CaseIterable, Codable {
    case oliveField = "OLIVE"
    case matteGraphite = "GRAPHITE"
    case braunSand = "SAND"

    func next() -> ChassisSkin {
        let all = Self.allCases
        guard let i = all.firstIndex(of: self) else { return .oliveField }
        return all[(i + 1) % all.count]
    }

    // 실제 !Camera 수상작 화면의 올리브 그린 바디 및 교체형 스킨 컬러
    var bodyTop: Color {
        switch self {
        case .oliveField: return Color(red: 0.34, green: 0.39, blue: 0.26)
        case .matteGraphite: return Color(red: 0.18, green: 0.19, blue: 0.21)
        case .braunSand: return Color(red: 0.78, green: 0.75, blue: 0.69)
        }
    }

    var bodyBottom: Color {
        switch self {
        case .oliveField: return Color(red: 0.27, green: 0.31, blue: 0.20)
        case .matteGraphite: return Color(red: 0.13, green: 0.14, blue: 0.16)
        case .braunSand: return Color(red: 0.68, green: 0.65, blue: 0.59)
        }
    }

    var socketWell: Color {
        switch self {
        case .oliveField: return Color(red: 0.15, green: 0.18, blue: 0.11)
        case .matteGraphite: return Color(red: 0.07, green: 0.075, blue: 0.085)
        case .braunSand: return Color(red: 0.22, green: 0.21, blue: 0.19)
        }
    }

    var raisedCapTop: Color {
        switch self {
        case .oliveField: return Color(red: 0.39, green: 0.44, blue: 0.30)
        case .matteGraphite: return Color(red: 0.23, green: 0.24, blue: 0.27)
        case .braunSand: return Color(red: 0.84, green: 0.81, blue: 0.76)
        }
    }

    var raisedCapBottom: Color {
        switch self {
        case .oliveField: return Color(red: 0.29, green: 0.33, blue: 0.22)
        case .matteGraphite: return Color(red: 0.16, green: 0.17, blue: 0.19)
        case .braunSand: return Color(red: 0.71, green: 0.68, blue: 0.62)
        }
    }

    var engravingInk: Color {
        switch self {
        case .oliveField, .matteGraphite:
            return Color(red: 0.93, green: 0.92, blue: 0.87)
        case .braunSand:
            return Color(red: 0.16, green: 0.15, blue: 0.14)
        }
    }

    var rimHighlight: Color {
        switch self {
        case .oliveField: return Color.white.opacity(0.18)
        case .matteGraphite: return Color.white.opacity(0.14)
        case .braunSand: return Color.white.opacity(0.45)
        }
    }

    // !Camera 고유 부품 시그니처 컬러 (갈색 상단 롤러 · 노란 + 셔터 · 파란 우측 엄지 롤러 · 주황 스위치)
    static let shutterYellowTop = Color(red: 0.94, green: 0.76, blue: 0.25)
    static let shutterYellowBottom = Color(red: 0.82, green: 0.62, blue: 0.14)
    static let switchOrangeTop = Color(red: 0.96, green: 0.40, blue: 0.18)
    static let switchOrangeBottom = Color(red: 0.80, green: 0.27, blue: 0.10)
    static let brownRollerBase = Color(red: 0.46, green: 0.30, blue: 0.19)
    static let brownRollerRidge = Color(red: 0.60, green: 0.41, blue: 0.27)
    static let brownRollerGroove = Color(red: 0.24, green: 0.14, blue: 0.08)
    static let blueRollerBase = Color(red: 0.17, green: 0.44, blue: 0.78)
    static let blueRollerRidge = Color(red: 0.32, green: 0.60, blue: 0.94)
    static let blueRollerGroove = Color(red: 0.08, green: 0.23, blue: 0.45)
    static let counterCream = Color(red: 0.95, green: 0.93, blue: 0.86)
}

enum AppWorkMode: String, Codable {
    case camera
    case lightMeter
}

enum TopDrumTarget: String, CaseIterable, Identifiable {
    case shutter = "SS"
    case iso = "ISO"
    case wb = "WB"
    case ev = "EV"

    var id: String { rawValue }
}

enum AssistDisplayMode: String, CaseIterable, Codable {
    case auto = "AUTO"
    case always = "ON"
    case off = "OFF"

    func next() -> AssistDisplayMode {
        switch self {
        case .auto: return .always
        case .always: return .off
        case .off: return .auto
        }
    }
}

enum EmulsionType: String, CaseIterable, Identifiable, Codable {
    case colorNegative = "컬러 네거티브 (C-41)"
    case bwNegative = "흑백 필름 (B&W)"
    case colorSlide = "슬라이드 (E-6)"
    case cinemaECN2 = "영화용 필름 (ECN-2)"

    var id: String { rawValue }

    var shortCode: String {
        switch self {
        case .colorNegative: return "C41"
        case .bwNegative: return "B&W"
        case .colorSlide: return "E-6"
        case .cinemaECN2: return "ECN"
        }
    }

    var highlightHeadroomStops: Double {
        switch self {
        case .colorNegative: return 3.0
        case .bwNegative: return 2.5
        case .colorSlide: return 1.2
        case .cinemaECN2: return 3.0
        }
    }

    var shadowLatitudeStops: Double {
        switch self {
        case .colorNegative: return -2.0
        case .bwNegative: return -2.0
        case .colorSlide: return -1.5
        case .cinemaECN2: return -2.5
        }
    }

    var agingStopsPerDecade: Double {
        switch self {
        case .colorNegative: return 1.0
        case .bwNegative: return 0.5
        case .colorSlide: return 0.15
        case .cinemaECN2: return 1.1
        }
    }

    func evaluateExpiry(isExpired: Bool, expiryYear: Int, storage: StorageCondition, boxISO: Int) -> (autoEV: Double, note: String) {
        let currentYear = max(2026, Calendar.current.component(.year, from: Date()))
        guard isExpired, expiryYear < currentYear else {
            return (0.0, "현행 유효 필름 · 정격 ISO 기준")
        }
        let years = currentYear - expiryYear
        let decades = Double(years) / 10.0
        let highISOBoost = (boxISO >= 800) ? 1.25 : 1.0
        var stops = decades * agingStopsPerDecade * storage.multiplier * highISOBoost

        if self == .colorSlide {
            stops = min(0.67, stops)
            let r = (stops * 3.0).rounded() / 3.0
            return (r, "슬라이드 \(years)년 경과 · 하이라이트 보호(+\(String(format: "%.1f", r))EV 제한)")
        }
        stops = min(3.0, max(0.0, stops))
        let r = (stops * 3.0).rounded() / 3.0
        return (r, "\(years)년 경과(\(storage.label)) · 노화 보정 +\(String(format: "%.1f", r))EV 자동 반영")
    }
}

enum StorageCondition: String, CaseIterable, Identifiable, Codable {
    case room = "room"
    case fridge = "fridge"
    case frozen = "frozen"

    var id: String { rawValue }

    var label: String {
        switch self {
        case .room: return "상온"
        case .fridge: return "냉장"
        case .frozen: return "냉동"
        }
    }

    var multiplier: Double {
        switch self {
        case .room: return 1.0
        case .fridge: return 0.45
        case .frozen: return 0.08
        }
    }
}

struct FilmQuickPreset: Identifiable {
    let id = UUID()
    let name: String
    let emulsion: EmulsionType
    let iso: Int

    static let presets: [FilmQuickPreset] = [
        FilmQuickPreset(name: "Portra 400", emulsion: .colorNegative, iso: 400),
        FilmQuickPreset(name: "Gold 200", emulsion: .colorNegative, iso: 200),
        FilmQuickPreset(name: "Tri-X 400", emulsion: .bwNegative, iso: 400),
        FilmQuickPreset(name: "HP5 Plus", emulsion: .bwNegative, iso: 400),
        FilmQuickPreset(name: "Acros II", emulsion: .bwNegative, iso: 100),
        FilmQuickPreset(name: "Provia 100F", emulsion: .colorSlide, iso: 100),
        FilmQuickPreset(name: "Vision3 500T", emulsion: .cinemaECN2, iso: 500),
        FilmQuickPreset(name: "Vision3 250D", emulsion: .cinemaECN2, iso: 250)
    ]
}

enum MeteringPattern: String, CaseIterable, Identifiable, Codable {
    case matrix3D = "3D"
    case spot = "SPOT"
    case multiSpot = "MULTI"
    case center = "CTR"

    var id: String { rawValue }

    var badgeLabel: String {
        switch self {
        case .matrix3D: return "▣ 3D"
        case .spot: return "◎ SPOT"
        case .multiSpot: return "⊕ MULTI"
        case .center: return "⊡ CTR"
        }
    }

    func next() -> MeteringPattern {
        let all = Self.allCases
        guard let i = all.firstIndex(of: self) else { return .matrix3D }
        return all[(i + 1) % all.count]
    }
}

struct MultiSpotPin: Identifiable {
    let id = UUID()
    let index: Int
    let uiPoint: CGPoint
    var ev100: Double
}
