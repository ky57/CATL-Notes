import Foundation

enum SavingsTable {
    struct Line: Identifiable, Sendable {
        var id: String { title }
        let title: String
        let quantity: Int
        let unitPrice: Int
        var amount: Int { quantity * unitPrice }
    }

    static func lines(from byItem: [String: Int]) -> [Line] {
        var totals = ["功率板": 0, "DCDC": 0, "ACDC": 0]
        for (name, qty) in byItem {
            guard let key = canonical(name) else { continue }
            totals[key, default: 0] += qty
        }
        return [
            Line(title: "功率板", quantity: totals["功率板"] ?? 0, unitPrice: 800),
            Line(title: "DC DC", quantity: totals["DCDC"] ?? 0, unitPrice: 2000),
            Line(title: "ACDC", quantity: totals["ACDC"] ?? 0, unitPrice: 5000),
        ]
    }

    static func total(of lines: [Line]) -> Int {
        lines.reduce(0) { $0 + $1.amount }
    }

    static func quantity(_ lines: [Line], title: String) -> Int {
        lines.first { $0.title == title }?.quantity ?? 0
    }

    /// 功率板、DC DC、ACDC 的服务器写法。对不上的名字返回 nil，不进金额。
    static func canonical(_ name: String) -> String? {
        let folded = name
            .uppercased()
            .replacingOccurrences(of: " ", with: "")
            .replacingOccurrences(of: "-", with: "")
            .replacingOccurrences(of: "/", with: "")
            .replacingOccurrences(of: "／", with: "")
        switch folded {
        case "功率板", "POWER", "POWERBOARD":
            return "功率板"
        case "DCDC":
            return "DCDC"
        case "ACDC":
            return "ACDC"
        default:
            return nil
        }
    }

    static func section(from byItem: [String: Int]) -> String {
        let rows = lines(from: byItem)
        var text = [
            "## 收益看板",
            "",
            "| 维修物品 | 数量 | 单价 | 金额 |",
            "| --- | ---: | ---: | ---: |",
        ]
        for row in rows {
            text.append("| \(row.title) | \(row.quantity) | \(row.unitPrice) | \(row.amount) |")
        }
        text.append("| 合计 |  |  | \(total(of: rows)) |")
        return text.joined(separator: "\n")
    }

    static func standalone(
        date: String,
        locations: [CountRow],
        items: [CountRow],
        byItem: [String: Int]
    ) -> String {
        func joined(_ rows: [CountRow]) -> String {
            if rows.isEmpty { return "无" }
            return rows.map { "\($0.name) \($0.count)" }.joined(separator: " · ")
        }
        return [
            "# CATL-CFBC 故障记录 · \(date)",
            "",
            "## 一、当日汇总",
            "",
            "| 维度 | 分布 |",
            "| --- | --- |",
            "| 位置 | \(joined(locations)) |",
            "| 维修物品 | \(joined(items)) |",
            "",
            section(from: byItem),
            "",
        ].joined(separator: "\n")
    }

    static func curveSection(_ days: [SavingsDay]) -> String {
        var text = [
            "## 收益看板 · 近14天",
            "",
            "| 日期 | 功率板 | DC DC | ACDC | 金额 |",
            "| --- | ---: | ---: | ---: | ---: |",
        ]
        for day in days {
            text.append(
                "| \(day.date) | \(quantity(day.lines, title: "功率板")) | \(quantity(day.lines, title: "DC DC")) | \(quantity(day.lines, title: "ACDC")) | \(day.total) |"
            )
        }
        let total = days.reduce(0) { $0 + $1.total }
        text.append("| 合计 |  |  |  | \(total) |")
        return text.joined(separator: "\n")
    }

    /// 所选日期的日报，再附上手机上这条近 14 天曲线。整月文件由服务器另行保存。
    static func exportText(
        serverMarkdown: String?,
        date: String,
        locations: [CountRow],
        items: [CountRow],
        byItem: [String: Int],
        curve: [SavingsDay]
    ) -> String {
        let body: String
        if let serverMarkdown {
            let trimmed = serverMarkdown.trimmingCharacters(in: .newlines)
            if trimmed.contains("## 收益看板") || trimmed.contains("## 节省") {
                body = trimmed
            } else {
                body = trimmed + "\n\n" + section(from: byItem)
            }
        } else {
            body = standalone(date: date, locations: locations, items: items, byItem: byItem)
                .trimmingCharacters(in: .newlines)
        }
        guard !curve.isEmpty, !body.contains("## 收益看板 · 近14天") else {
            return body + "\n"
        }
        return body + "\n\n" + curveSection(curve) + "\n"
    }

    static func rangeReport(
        _ days: [(date: String, stats: DayStats)],
        locations: [String],
        items: [String]
    ) -> String {
        func counted(_ values: [String: Int], preferred: [String]) -> String {
            var parts: [String] = []
            var seen = Set<String>()
            for key in preferred {
                let count = values[key] ?? 0
                if count > 0 {
                    parts.append("\(key) \(count)")
                    seen.insert(key)
                }
            }
            for (key, count) in values where count > 0 && !seen.contains(key) {
                parts.append("\(key) \(count)")
            }
            return parts.isEmpty ? "无" : parts.joined(separator: " · ")
        }
        let start = days.first?.date ?? ""
        let end = days.last?.date ?? ""
        var text = [
            "# CATL-CFBC 故障记录 · \(start) 至 \(end)",
            "",
            "单价：功率板 800，DC DC 2000，ACDC 5000。数量是维修数量合计。",
            "",
            "## 维修数量",
            "",
            "| 日期 | 条数 | 位置 | 维修物品 |",
            "| --- | ---: | --- | --- |",
        ]
        var savings: [String] = []
        var powerTotal = 0
        var dcTotal = 0
        var acTotal = 0
        var amountTotal = 0
        for day in days {
            text.append(
                "| \(day.date) | \(day.stats.total) | \(counted(day.stats.byLine, preferred: locations)) | \(counted(day.stats.byItem, preferred: items)) |"
            )
            let lines = lines(from: day.stats.byItem)
            let power = quantity(lines, title: "功率板")
            let dc = quantity(lines, title: "DC DC")
            let ac = quantity(lines, title: "ACDC")
            let amount = total(of: lines)
            powerTotal += power
            dcTotal += dc
            acTotal += ac
            amountTotal += amount
            savings.append("| \(day.date) | \(power) | \(dc) | \(ac) | \(amount) |")
        }
        text.append("")
        text.append("## 收益看板")
        text.append("")
        text.append("| 日期 | 功率板 | DC DC | ACDC | 金额 |")
        text.append("| --- | ---: | ---: | ---: | ---: |")
        text.append(contentsOf: savings)
        text.append("| 合计 | \(powerTotal) | \(dcTotal) | \(acTotal) | \(amountTotal) |")
        text.append("")
        return text.joined(separator: "\n")
    }
}

struct SavingsDay: Identifiable, Sendable {
    var id: String { date }
    let date: String
    let lines: [SavingsTable.Line]
    var total: Int { SavingsTable.total(of: lines) }
}
