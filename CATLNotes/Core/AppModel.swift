import Foundation
import Observation

@MainActor
@Observable
final class AppModel {
    private(set) var endpoint: ServerEndpoint
    private(set) var dormHost: String
    private(set) var companyHost: String
    private(set) var customHost: String
    private(set) var customPort: Int
    private(set) var menuNames: [String: String]
    private(set) var online: Bool?
    private(set) var testLatencyMs: Int?
    private(set) var isLoading = false
    private(set) var isBusy = false
    private(set) var lastError: String?
    var banner: StatusBanner?
    private(set) var connectionGeneration = 0
    private(set) var feedbackTick = 0

    private(set) var serverToday = ""
    private(set) var viewingDate = ""
    private var selectedDate = ""

    private(set) var lines = ["L1", "L2", "L3", "L4", "L5", "L6"]
    private(set) var sides = ["A面", "B面"]
    private(set) var temps = ["高温", "常温"]
    private(set) var stackerItem = "堆垛机维修"
    private(set) var items = ["堆垛机维修", "功率板", "ACDC", "DCDC", "中位机", "整理库房"]
    private var hiddenItems = Set<String>()
    private(set) var records: [FaultRecord] = []
    private(set) var stats = DayStats.empty
    private(set) var savingsCurve: [SavingsDay] = []
    var exportFrom = ""
    var exportTo = ""
    private(set) var summary: DailySummary?
    private(set) var dates: [DayCount] = []
    private(set) var health: HealthInfo?

    private var loadToken = UUID()
    private static let endpointKey = "catl.notes.endpoint"
    private static let dormHostKey = "catl.notes.dormHost"
    private static let companyHostKey = "catl.notes.companyHost"
    private static let customHostKey = "catl.notes.customHost"
    private static let customPortKey = "catl.notes.customPort"
    private static let menuNamesKey = "catl.notes.menuNames"
    private static let hiddenItemsKey = "catl.notes.hiddenItems"
    private static let defaultItems = ["堆垛机维修", "功率板", "ACDC", "DCDC", "中位机", "整理库房"]

    var displayAddress: String {
        let host = endpoint.resolvedHost(dorm: dormHost, company: companyHost, custom: customHost)
        guard ServerEndpoint.isValidIPv4(host) else { return "尚未填写" }
        let port = endpoint.resolvedPort(customPort: customPort)
        return "\(host):\(port)"
    }

    func host(for endpoint: ServerEndpoint) -> String {
        switch endpoint {
        case .dorm:
            return dormHost
        case .company:
            return companyHost
        case .custom:
            return customHost
        }
    }

    func menuTitle(for item: String) -> String {
        let custom = menuNames[item]?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        return custom.isEmpty ? item : custom
    }

    var isViewingToday: Bool {
        viewingDate.isEmpty || viewingDate == serverToday
    }

    var dayTitle: String {
        isViewingToday ? "今日记录" : "历史记录"
    }

    init() {
        dormHost = Self.storedHost(Self.dormHostKey, fallback: ServerEndpoint.dormHostDefault)
        companyHost = Self.storedHost(Self.companyHostKey, fallback: ServerEndpoint.companyHostDefault)
        customHost = Self.storedHost(Self.customHostKey, fallback: "")
        let storedPort = UserDefaults.standard.integer(forKey: Self.customPortKey)
        customPort = (1...65535).contains(storedPort) ? storedPort : ServerEndpoint.defaultPort
        let stored = UserDefaults.standard.string(forKey: Self.endpointKey)
        if let stored, let saved = ServerEndpoint(rawValue: stored) {
            endpoint = saved
        } else {
            endpoint = .dorm
        }
        let hidden = UserDefaults.standard.stringArray(forKey: Self.hiddenItemsKey) ?? []
        hiddenItems = Set(hidden)
        let storedNames = UserDefaults.standard.dictionary(forKey: Self.menuNamesKey) as? [String: String] ?? [:]
        var names: [String: String] = [:]
        for (key, value) in storedNames {
            let trimmed = value.trimmingCharacters(in: .whitespacesAndNewlines)
            if !trimmed.isEmpty {
                names[key] = trimmed
            }
        }
        menuNames = names
        items = Self.defaultItems.filter { !hiddenItems.contains($0) }
    }

    private static func storedHost(_ key: String, fallback: String) -> String {
        let stored = UserDefaults.standard.string(forKey: key) ?? ""
        return ServerEndpoint.isValidIPv4(stored) ? stored : fallback
    }

    func switchTo(_ next: ServerEndpoint) {
        if next != endpoint {
            endpoint = next
            UserDefaults.standard.set(next.rawValue, forKey: Self.endpointKey)
        }
        // Tapping the already-selected endpoint should re-test instead of doing nothing.
        beginConnectionChange()
    }

    @discardableResult
    func updateHost(_ raw: String, for endpoint: ServerEndpoint) -> Bool {
        let host = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard ServerEndpoint.isValidIPv4(host) else {
            fail(host.isEmpty ? "请输入 IP 地址" : "请输入有效的 IPv4 地址，不要带端口")
            return false
        }
        switch endpoint {
        case .dorm:
            guard host != dormHost else { return true }
            dormHost = host
            UserDefaults.standard.set(host, forKey: Self.dormHostKey)
        case .company:
            guard host != companyHost else { return true }
            companyHost = host
            UserDefaults.standard.set(host, forKey: Self.companyHostKey)
        case .custom:
            guard host != customHost else { return true }
            customHost = host
            UserDefaults.standard.set(host, forKey: Self.customHostKey)
        }
        if self.endpoint == endpoint {
            beginConnectionChange()
        }
        return true
    }

    @discardableResult
    func useCustomHost(_ raw: String) -> Bool {
        useCustomEndpoint(host: raw, port: String(customPort))
    }

    @discardableResult
    func useCustomEndpoint(host rawHost: String, port rawPort: String) -> Bool {
        let host = rawHost.trimmingCharacters(in: .whitespacesAndNewlines)
        guard ServerEndpoint.isValidIPv4(host) else {
            fail(host.isEmpty ? "请输入 IP 地址" : "请输入有效的 IPv4 地址，不要带端口")
            return false
        }
        let portText = rawPort.trimmingCharacters(in: .whitespacesAndNewlines)
        guard let port = Int(portText), (1...65535).contains(port) else {
            fail(portText.isEmpty ? "请输入端口" : "端口需在 1–65535 之间")
            return false
        }
        if endpoint == .custom, customHost == host, customPort == port {
            return true
        }
        if customHost != host {
            customHost = host
            UserDefaults.standard.set(host, forKey: Self.customHostKey)
        }
        if customPort != port {
            customPort = port
            UserDefaults.standard.set(port, forKey: Self.customPortKey)
        }
        if endpoint != .custom {
            endpoint = .custom
            UserDefaults.standard.set(ServerEndpoint.custom.rawValue, forKey: Self.endpointKey)
        }
        beginConnectionChange()
        return true
    }

    func setMenuName(_ raw: String, for item: String) {
        let name = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        var names = menuNames
        if name.isEmpty || name == item {
            names.removeValue(forKey: item)
            menuNames = names
            persistMenuNames()
            return
        }
        if name.count > 24 {
            fail("菜单名字不能超过 24 字")
            return
        }
        if name.contains("/") || name.contains("\\") || name.contains("\n") {
            fail("菜单名字不要换行或斜杠")
            return
        }
        names[item] = name
        menuNames = names
        persistMenuNames()
    }

    func testConnection() async {
        await reload(measure: true)
    }

    func reload() async {
        await reload(measure: false)
    }

    private func reload(measure: Bool) async {
        let token = UUID()
        loadToken = token
        isLoading = true
        defer {
            if loadToken == token {
                isLoading = false
            }
        }
        let query = selectedDate.isEmpty ? nil : selectedDate
        do {
            let client = try makeClient()
            let started = ContinuousClock.now
            let page = try await client.bootstrap(date: query)
            guard loadToken == token else { return }
            let status = try? await client.health()
            guard loadToken == token else { return }
            let elapsed = measure ? milliseconds(since: started) : nil
            apply(page)
            if let status, status.ok {
                health = status
            }
            online = true
            lastError = nil
            if let elapsed {
                testLatencyMs = elapsed
            }
            await loadSavingsCurve(client: client, today: page.today, token: token)
        } catch {
            guard loadToken == token else { return }
            online = false
            health = nil
            testLatencyMs = nil
            lastError = error.localizedDescription
        }
    }

    private func milliseconds(since start: ContinuousClock.Instant) -> Int {
        let parts = start.duration(to: .now).components
        let ms = parts.seconds * 1000 + parts.attoseconds / 1_000_000_000_000_000
        return Int(max(0, ms))
    }

    func open(date: String) async {
        selectedDate = date
        await reload()
    }

    func backToToday() async {
        selectedDate = ""
        await reload()
    }

    func create(
        item: String,
        location: String,
        qty: Int,
        reason: String,
        positionSkipped: Bool = false
    ) async -> Bool {
        let text = reason.trimmingCharacters(in: .whitespacesAndNewlines)
        let fields = storedFields(
            item: item,
            location: location,
            qty: qty,
            positionSkipped: positionSkipped
        )
        guard validate(
            item: item,
            location: fields.location,
            qty: fields.qty,
            reason: text,
            positionSkipped: fields.positionSkipped
        ) else { return false }
        isBusy = true
        defer { isBusy = false }
        do {
            try await makeClient().createRecord(
                location: fields.location,
                item: item,
                reason: text,
                qty: fields.qty
            )
            selectedDate = ""
            feedbackTick += 1
            banner = StatusBanner(text: "已记到今天", isError: false)
            await reload()
            if online != true {
                banner = StatusBanner(text: "已保存，但刷新失败。\(lastError ?? "")", isError: true)
            }
            return true
        } catch {
            fail(error.localizedDescription)
            return false
        }
    }

    func update(
        id: Int,
        item: String,
        location: String,
        qty: Int,
        reason: String,
        positionSkipped: Bool = false
    ) async -> Bool {
        let text = reason.trimmingCharacters(in: .whitespacesAndNewlines)
        let fields = storedFields(
            item: item,
            location: location,
            qty: qty,
            positionSkipped: positionSkipped
        )
        guard validate(
            item: item,
            location: fields.location,
            qty: fields.qty,
            reason: text,
            positionSkipped: fields.positionSkipped
        ) else { return false }
        return await perform(success: "记录已修改") {
            try await self.makeClient().updateRecord(
                id: id,
                location: fields.location,
                item: item,
                reason: text,
                qty: fields.qty
            )
        }
    }

    func delete(id: Int) async -> Bool {
        await perform(success: "记录已删除") {
            try await self.makeClient().deleteRecord(id: id)
        }
    }

    func generateSummary() async -> Bool {
        let date = viewingDate.isEmpty ? serverToday : viewingDate
        guard !date.isEmpty else {
            fail("还没有日期")
            return false
        }
        guard stats.total > 0 else {
            fail("当日暂无记录，无法汇总")
            return false
        }
        return await perform(success: "汇总已生成") {
            try await self.makeClient().summarize(date: date)
        }
    }

    func addItem(name raw: String) async -> String? {
        let name = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        if name.isEmpty {
            fail("请填写分类名称")
            return nil
        }
        if name.count > 24 {
            fail("分类名称不能超过 24 字")
            return nil
        }
        if name.contains("/") || name.contains("\\") || name.contains("\n") {
            fail("分类名称不要换行或斜杠")
            return nil
        }
        isBusy = true
        defer { isBusy = false }
        do {
            let created = try await makeClient().addItem(name: name)
            hiddenItems.remove(created.name)
            persistHiddenItems()
            var returned = created.items.isEmpty ? items : created.items
            if !returned.contains(created.name) {
                returned.append(created.name)
            }
            items = returned.filter { !hiddenItems.contains($0) }
            banner = StatusBanner(text: "已添加 \(created.name)", isError: false)
            return created.name
        } catch {
            fail(error.localizedDescription)
            return nil
        }
    }

    func markdown() async throws -> String {
        let date = viewingDate.isEmpty ? serverToday : viewingDate
        guard !date.isEmpty else { throw APIError.server("还没有日期") }
        return try await makeClient().markdown(date: date)
    }

    /// 导出从 exportFrom 到 exportTo：每天的维修数量和收益看板。服务器能写就用那一份。
    func reportFile() async throws -> String {
        let start = exportFrom
        let end = exportTo
        guard !start.isEmpty, !end.isEmpty else { throw APIError.server("请选择导出日期") }
        guard start <= end else { throw APIError.server("开始日期要早于结束日期") }
        let dates = DayMath.span(from: start, through: end)
        guard let last = dates.last, last == end else {
            throw APIError.server("日期范围不要超过 62 天")
        }
        let client = try makeClient()
        if let remote = try? await client.rangeExport(from: start, to: end),
           remote.contains("## 维修数量"),
           remote.contains("## 收益看板") {
            return remote.hasSuffix("\n") ? remote : remote + "\n"
        }
        let days = await loadRange(client: client, dates: dates)
        return SavingsTable.rangeReport(days, locations: lines + sides, items: items)
    }

    private func loadRange(client: APIClient, dates: [String]) async -> [(date: String, stats: DayStats)] {
        var ordered = Array(repeating: (date: "", stats: DayStats.empty), count: dates.count)
        await withTaskGroup(of: (Int, String, DayStats).self) { group in
            for (index, day) in dates.enumerated() {
                group.addTask {
                    let stats = (try? await client.stats(date: day)) ?? .empty
                    return (index, day, stats)
                }
            }
            for await (index, day, stats) in group {
                ordered[index] = (date: day, stats: stats)
            }
        }
        return ordered
    }

    private func loadSavingsCurve(client: APIClient, today: String, token: UUID) async {
        guard !today.isEmpty else { return }
        let days = (0..<14).reversed().map { DayMath.shift(today, by: -$0) }
        var ordered = Array(repeating: SavingsDay(date: "", lines: []), count: days.count)
        await withTaskGroup(of: (Int, SavingsDay).self) { group in
            for (index, day) in days.enumerated() {
                group.addTask {
                    let byItem = (try? await client.stats(date: day))?.byItem ?? [:]
                    return (index, SavingsDay(date: day, lines: SavingsTable.lines(from: byItem)))
                }
            }
            for await (index, day) in group {
                ordered[index] = day
            }
        }
        guard loadToken == token else { return }
        savingsCurve = ordered
    }

    func dismissBanner() {
        banner = nil
    }

    func deleteItem(_ raw: String) {
        let name = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !name.isEmpty else { return }
        hiddenItems.insert(name)
        persistHiddenItems()
        items.removeAll { $0 == name }
        banner = StatusBanner(text: "已删除 \(name)", isError: false)
    }

    private func persistHiddenItems() {
        UserDefaults.standard.set(hiddenItems.sorted(), forKey: Self.hiddenItemsKey)
    }

    private func persistMenuNames() {
        UserDefaults.standard.set(menuNames, forKey: Self.menuNamesKey)
    }

    private func beginConnectionChange() {
        connectionGeneration += 1
        selectedDate = ""
        records = []
        summary = nil
        stats = .empty
        online = nil
        testLatencyMs = nil
        lastError = nil
        health = nil
        Task { await reload() }
    }

    private func makeClient() throws -> APIClient {
        guard let url = endpoint.baseURL(
            dorm: dormHost,
            company: companyHost,
            custom: customHost,
            customPort: customPort
        ) else {
            throw APIError.server("请输入有效的 IP 地址")
        }
        return APIClient(baseURL: url)
    }

    func fail(_ text: String) {
        banner = StatusBanner(text: text, isError: true)
    }

    func locationRows() -> [CountRow] {
        ordered(preferred: lines + sides, values: stats.byLine)
    }

    func itemRows() -> [CountRow] {
        ordered(preferred: items, values: stats.byItem)
    }

    func recentDays() -> [DayBar] {
        let end = serverToday
        guard !end.isEmpty else { return [] }
        let lookup = Dictionary(dates.map { ($0.date, $0.count) }, uniquingKeysWith: { first, _ in first })
        return (0..<14).reversed().map { offset in
            let date = DayMath.shift(end, by: -offset)
            return DayBar(date: date, count: lookup[date] ?? 0)
        }
    }

    private func perform(success: String, work: () async throws -> Void) async -> Bool {
        isBusy = true
        defer { isBusy = false }
        do {
            try await work()
            feedbackTick += 1
            banner = StatusBanner(text: success, isError: false)
            await reload()
            if online != true {
                banner = StatusBanner(text: "已提交，但刷新失败。\(lastError ?? "")", isError: true)
            }
            return true
        } catch {
            fail(error.localizedDescription)
            return false
        }
    }

    private func storedFields(
        item: String,
        location: String,
        qty: Int,
        positionSkipped: Bool
    ) -> (location: String, qty: Int, positionSkipped: Bool) {
        if LocationRules.omitsPositionAndQuantity(item) || positionSkipped {
            return ("", 0, true)
        }
        return (location, qty, false)
    }

    private func validate(
        item: String,
        location: String,
        qty: Int,
        reason: String,
        positionSkipped: Bool = false
    ) -> Bool {
        if item.isEmpty || !items.contains(item) {
            fail("请选择维修物品")
            return false
        }
        if reason.count > 1000 {
            fail("故障原因不能超过 1000 字")
            return false
        }
        if LocationRules.omitsPositionAndQuantity(item) || positionSkipped {
            return true
        }
        if !LocationRules.isValid(item: item, location: location, stackerItem: stackerItem) {
            if item == stackerItem {
                fail("请选择堆垛机位置（拉线 + A/B面 + 高温/常温）")
            } else {
                fail("请选择位置（拉线 + A/B面）")
            }
            return false
        }
        if !(1...999).contains(qty) {
            fail("数量请填 1 到 999 的整数")
            return false
        }
        if reason.isEmpty {
            fail("请填写故障原因")
            return false
        }
        return true
    }

    private func apply(_ page: BootstrapPayload) {
        if !page.lines.isEmpty { lines = page.lines }
        if !page.sides.isEmpty { sides = page.sides }
        if !page.temps.isEmpty { temps = page.temps }
        if !page.stackerItem.isEmpty { stackerItem = page.stackerItem }
        if !page.items.isEmpty {
            items = page.items.filter { !hiddenItems.contains($0) }
        }
        stats = page.stats
        records = page.records
        summary = page.summary
        dates = page.dates
        serverToday = page.today
        viewingDate = page.date
        if exportFrom.isEmpty || exportTo.isEmpty, !page.today.isEmpty {
            exportTo = page.today
            exportFrom = DayMath.shift(page.today, by: -13)
        }
    }

    private func ordered(preferred: [String], values: [String: Int]) -> [CountRow] {
        var rows: [CountRow] = []
        var seen = Set<String>()
        for key in preferred {
            let count = values[key] ?? 0
            if count > 0 {
                rows.append(CountRow(name: key, count: count))
                seen.insert(key)
            }
        }
        for (key, count) in values where count > 0 && !seen.contains(key) {
            rows.append(CountRow(name: key, count: count))
        }
        return rows
    }
}
