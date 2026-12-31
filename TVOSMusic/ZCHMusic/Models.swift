import Foundation

struct Song: Codable, Identifiable, Hashable {
    let t: String
    let f: String
    let s: String

    var id: String { f }
    var title: String { t }
    var source: String { s }

    enum Group: String, CaseIterable, Identifiable {
        case all = "全部"
        case pez = "PEZ 节奏"
        case portal = "门户曲库"
        case single = "单曲"
        var id: String { rawValue }
    }

    var group: Group {
        switch s {
        case "pez_ogg": return .pez
        case "portal": return .portal
        default: return .single
        }
    }

    var groupLabel: String {
        switch s {
        case "pez_ogg": return "PEZ"
        case "portal": return "门户"
        case "downloads": return "单曲"
        default: return "桌面"
        }
    }
}
