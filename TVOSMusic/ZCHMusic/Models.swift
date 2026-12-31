import Foundation

struct Song: Decodable, Identifiable, Hashable {
    let t: String
    let f: String
    let s: String

    // 同时兼容内置曲库短字段 (t/f/s) 与服务端长字段 (title/file/source)
    enum CodingKeys: String, CodingKey {
        case t, f, s
        case title, file, source
    }

    init(t: String, f: String, s: String) {
        self.t = t
        self.f = f
        self.s = s
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        self.t = try c.decodeIfPresent(String.self, forKey: .t)
            ?? (try c.decodeIfPresent(String.self, forKey: .title) ?? "")
        self.f = try c.decodeIfPresent(String.self, forKey: .f)
            ?? (try c.decodeIfPresent(String.self, forKey: .file) ?? "")
        self.s = try c.decodeIfPresent(String.self, forKey: .s)
            ?? (try c.decodeIfPresent(String.self, forKey: .source) ?? "")
    }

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
