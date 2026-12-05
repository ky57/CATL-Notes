import Foundation

struct FaultRecord: Decodable, Identifiable, Hashable, Sendable {
    let id: Int
    let workDate: String
    let line: String
    let item: String
    let qty: Int
    let faultReason: String
    let createdAt: String
    let time: String

    enum CodingKeys: String, CodingKey {
        case id, line, item, qty, time
        case workDate = "work_date"
        case faultReason = "fault_reason"
        case createdAt = "created_at"
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        id = try container.decode(Int.self, forKey: .id)
        workDate = try container.decode(String.self, forKey: .workDate)
        line = try container.decode(String.self, forKey: .line)
        item = try container.decode(String.self, forKey: .item)
        qty = try container.decodeIfPresent(Int.self, forKey: .qty) ?? 1
        faultReason = try container.decode(String.self, forKey: .faultReason)
        createdAt = try container.decode(String.self, forKey: .createdAt)
        if let clock = try container.decodeIfPresent(String.self, forKey: .time), !clock.isEmpty {
            time = clock
        } else if createdAt.count >= 16 {
            time = String(createdAt.dropFirst(11).prefix(5))
        } else {
            time = createdAt
        }
    }
}

struct DayStats: Decodable, Sendable {
    var total: Int
    var byLine: [String: Int]
    var byItem: [String: Int]
    var lastUpdated: String

    enum CodingKeys: String, CodingKey {
        case total
        case byLine = "by_line"
        case byItem = "by_item"
        case lastUpdated = "last_updated"
    }

    static let empty = DayStats(total: 0, byLine: [:], byItem: [:], lastUpdated: "")
}

struct DailySummary: Decodable, Sendable {
    var workDate: String
    var summary: String
    var total: Int
    var auto: Bool
    var createdAt: String
    var updatedAt: String

    enum CodingKeys: String, CodingKey {
        case summary, total, auto
        case workDate = "work_date"
        case createdAt = "created_at"
        case updatedAt = "updated_at"
    }
}

struct DayCount: Decodable, Identifiable, Sendable {
    var id: String { date }
    var date: String
    var count: Int
}

struct BootstrapPayload: Decodable, Sendable {
    var ok: Bool
    var today: String
    var lines: [String]
    var sides: [String]
    var temps: [String]
    var stackerItem: String
    var items: [String]
    var date: String
    var stats: DayStats
    var records: [FaultRecord]
    var summary: DailySummary?
    var dates: [DayCount]

    enum CodingKeys: String, CodingKey {
        case ok, today, lines, sides, temps, items, date, stats, records, summary, dates
        case stackerItem = "stacker_item"
    }
}

struct HealthInfo: Decodable, Sendable {
    var ok: Bool
    var app: String?
    var version: String?
    var today: String?
    var serverTime: String?
    var port: Int?
    var todayCount: Int?
    var totalCount: Int?

    enum CodingKeys: String, CodingKey {
        case ok, app, version, today, port
        case serverTime = "server_time"
        case todayCount = "today_count"
        case totalCount = "total_count"
    }
}

struct CountRow: Identifiable, Sendable {
    var id: String { name }
    let name: String
    let count: Int
}

struct DayBar: Identifiable, Sendable {
    var id: String { date }
    let date: String
    let count: Int
}

struct StatusBanner: Equatable, Sendable {
    var text: String
    var isError: Bool
}

enum LocationRules {
    static let warehouseItem = "整理库房"

    /// 整理库房不走拉线和数量。选中这一项就够保存。
    static func omitsPositionAndQuantity(_ item: String) -> Bool {
        item == warehouseItem
    }

    static func isValid(item: String, location: String, stackerItem: String) -> Bool {
        if omitsPositionAndQuantity(item) {
            return true
        }
        let parts = location.split(separator: "-").map(String.init).filter { !$0.isEmpty }
        if item == stackerItem {
            return parts.count == 3
        }
        return parts.count == 2
    }

    /// 跳过把位置和数量都留空。这个草稿可以保存，不能卡在半截位置上。
    static func composerOutcome(location: String, qty: Int) -> (location: String, qty: Int, skipped: Bool) {
        if location.isEmpty && qty == 0 {
            return ("", 0, true)
        }
        return (location, qty, false)
    }

    static func draftCanSave(
        item: String,
        location: String,
        qty: Int,
        reason: String,
        stackerItem: String,
        positionSkipped: Bool
    ) -> Bool {
        guard !item.isEmpty, reason.count <= 1000 else { return false }
        if omitsPositionAndQuantity(item) || positionSkipped {
            return true
        }
        let text = reason.trimmingCharacters(in: .whitespacesAndNewlines)
        return isValid(item: item, location: location, stackerItem: stackerItem)
            && (1...999).contains(qty)
            && !text.isEmpty
    }
}

enum DayMath {
    static func shift(_ iso: String, by days: Int) -> String {
        let parts = iso.split(separator: "-")
        guard parts.count == 3,
              let year = Int(parts[0]),
              let month = Int(parts[1]),
              let day = Int(parts[2])
        else { return iso }
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(secondsFromGMT: 0) ?? .gmt
        var components = DateComponents()
        components.year = year
        components.month = month
        components.day = day
        guard let date = calendar.date(from: components),
              let shifted = calendar.date(byAdding: .day, value: days, to: date)
        else { return iso }
        let output = calendar.dateComponents([.year, .month, .day], from: shifted)
        return String(
            format: "%04d-%02d-%02d",
            output.year ?? year,
            output.month ?? month,
            output.day ?? day
        )
    }

    static func date(from iso: String) -> Date? {
        let parts = iso.split(separator: "-")
        guard parts.count == 3,
              let year = Int(parts[0]),
              let month = Int(parts[1]),
              let day = Int(parts[2])
        else { return nil }
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(secondsFromGMT: 0) ?? .gmt
        return calendar.date(from: DateComponents(year: year, month: month, day: day))
    }

    static func iso(from date: Date) -> String {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(secondsFromGMT: 0) ?? .gmt
        let parts = calendar.dateComponents([.year, .month, .day], from: date)
        return String(
            format: "%04d-%02d-%02d",
            parts.year ?? 0,
            parts.month ?? 0,
            parts.day ?? 0
        )
    }

    static func span(from start: String, through end: String, limit: Int = 62) -> [String] {
        guard !start.isEmpty, !end.isEmpty, start <= end else { return [] }
        var days: [String] = []
        var cursor = start
        while days.count < limit {
            days.append(cursor)
            if cursor == end { break }
            let next = shift(cursor, by: 1)
            if next <= cursor { break }
            cursor = next
        }
        return days
    }
}

enum Display {
    static func location(_ raw: String) -> String {
        let parts = raw.split(separator: "-").map(String.init).filter { !$0.isEmpty }
        if parts.isEmpty {
            return "未选位置"
        }
        return parts.joined(separator: " · ")
    }

    static func longDate(_ iso: String) -> String {
        let parts = iso.split(separator: "-")
        guard parts.count == 3, let month = Int(parts[1]), let day = Int(parts[2]) else {
            return iso.isEmpty ? "—" : iso
        }
        return "\(parts[0])年\(month)月\(day)日"
    }

    static func clock(_ iso: String) -> String {
        guard iso.count >= 16 else { return iso }
        return String(iso.dropFirst(11).prefix(5))
    }
}
