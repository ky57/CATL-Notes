import SwiftUI

struct TodayView: View {
    @Environment(AppModel.self) private var model
    @State private var showHistory = false
    @State private var editing: FaultRecord?
    @State private var pendingDelete: FaultRecord?

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 12) {
                header
                savings
                chart
                distribution
                records
            }
            .padding()
        }
        .pageBackdrop()
        .refreshable { await model.reload() }
        .sheet(isPresented: $showHistory) {
            HistorySheet()
        }
        .sheet(item: $editing) { record in
            EditRecordSheet(record: record)
        }
        .confirmationDialog(
            "删除这条记录？",
            isPresented: deletePresented,
            titleVisibility: .visible,
            presenting: pendingDelete
        ) { record in
            Button("删除", role: .destructive) {
                Task { await model.delete(id: record.id) }
            }
            Button("取消", role: .cancel) {}
        } message: { _ in
            Text("服务器上这一天的归档会重算。")
        }
    }

    private var deletePresented: Binding<Bool> {
        Binding(
            get: { pendingDelete != nil },
            set: { if !$0 { pendingDelete = nil } }
        )
    }

    private var header: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .firstTextBaseline) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(model.dayTitle)
                        .font(.title2.bold())
                    Text(Display.longDate(model.viewingDate))
                        .foregroundStyle(.secondary)
                }
                Spacer()
                VStack(spacing: 0) {
                    Text("\(model.stats.total)")
                        .font(.largeTitle.bold())
                        .monospacedDigit()
                    Text("条")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                .accessibilityElement(children: .combine)
                .accessibilityLabel("\(model.stats.total) 条")
            }
            HStack {
                Button("以前的记录") { showHistory = true }
                    .buttonStyle(.bordered)
                if !model.isViewingToday {
                    Button("回到今天") { Task { await model.backToToday() } }
                        .buttonStyle(.bordered)
                }
                Spacer()
                if !model.stats.lastUpdated.isEmpty {
                    Text("更新 \(Display.clock(model.stats.lastUpdated))")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                Button {
                    Task { await model.reload() }
                } label: {
                    Image(systemName: "arrow.clockwise")
                }
                .accessibilityLabel("刷新记录")
            }
        }
    }

    private var savings: some View {
        VStack(alignment: .leading, spacing: 6) {
            SavingsBoard(curve: model.savingsCurve)
            SaveReportButton()
        }
    }

    private var chart: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text("近 14 天")
                .font(.headline)
            let days = model.recentDays()
            let peak = days.map(\.count).max() ?? 0
            if days.isEmpty || peak == 0 {
                Text("近 14 天还没有记录")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            } else {
                Text(monthCaption(days))
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                HStack(alignment: .bottom, spacing: 4) {
                    ForEach(days) { day in
                        Button {
                            Task { await model.open(date: day.date) }
                        } label: {
                            VStack(spacing: 2) {
                                Text(day.count > 0 ? "\(day.count)" : " ")
                                    .font(.caption2)
                                    .lineLimit(1)
                                    .monospacedDigit()
                                dayMark(
                                    current: day.date == model.viewingDate,
                                    height: barHeight(day.count, peak: peak)
                                )
                                Text(dayNumber(day.date))
                                    .font(.caption2.monospacedDigit())
                                    .lineLimit(1)
                                    .foregroundStyle(.secondary)
                            }
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel("\(day.date)，\(day.count) 条")
                    }
                }
                .frame(maxWidth: .infinity)
                .frame(height: 78, alignment: .bottom)
            }
        }
    }

    private var distribution: some View {
        VStack(alignment: .leading, spacing: 14) {
            countBlock(title: "按位置", rows: model.locationRows(), caption: "条数")
            countBlock(title: "按维修物品", rows: model.itemRows(), caption: "数量")
        }
    }

    private var records: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("最近记录")
                .font(.headline)
            if model.records.isEmpty {
                if model.isLoading {
                    ProgressView("正在读取")
                        .frame(maxWidth: .infinity)
                        .padding()
                } else {
                    ContentUnavailableView(
                        model.isViewingToday ? "还没有记录" : "这一天没有记录",
                        systemImage: "tray",
                        description: Text(model.isViewingToday ? "先在「记录」里记一笔" : "可以回到今天")
                    )
                }
            } else {
                ForEach(model.records) { record in
                    RecordCard(record: record) {
                        editing = record
                    } onDelete: {
                        pendingDelete = record
                    }
                }
            }
        }
    }

    private func countBlock(title: String, rows: [CountRow], caption: String) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text(title).font(.headline)
                Spacer()
                Text(caption)
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            if rows.isEmpty {
                Text("这一天还没有记录")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            } else {
                CountBars(rows: rows)
            }
        }
    }

    private func dayMark(current: Bool, height: CGFloat) -> some View {
        let fill = LinearGradient(
            colors: current
                ? [
                    Color(red: 6.0 / 255.0, green: 42.0 / 255.0, blue: 92.0 / 255.0),
                    Color(red: 2.0 / 255.0, green: 16.0 / 255.0, blue: 40.0 / 255.0)
                ]
                : [
                    Color(red: 8.0 / 255.0, green: 48.0 / 255.0, blue: 96.0 / 255.0),
                    Color(red: 4.0 / 255.0, green: 26.0 / 255.0, blue: 58.0 / 255.0)
                ],
            startPoint: .top,
            endPoint: .bottom
        )
        let glow = current
            ? Color(red: 10.0 / 255.0, green: 70.0 / 255.0, blue: 150.0 / 255.0).opacity(0.55)
            : Color(red: 8.0 / 255.0, green: 52.0 / 255.0, blue: 120.0 / 255.0).opacity(0.38)
        return RoundedRectangle(cornerRadius: 3)
            .fill(fill)
            .frame(height: height)
            .shadow(color: glow, radius: current ? 6 : 4)
    }

    private func monthCaption(_ days: [DayBar]) -> String {
        var months: [String] = []
        for day in days {
            let parts = day.date.split(separator: "-")
            guard parts.count == 3, let month = Int(parts[1]) else { continue }
            let label = "\(month)月"
            if months.last != label {
                months.append(label)
            }
        }
        return months.joined(separator: "、")
    }

    private func dayNumber(_ iso: String) -> String {
        let parts = iso.split(separator: "-")
        guard parts.count == 3, let day = Int(parts[2]) else { return "" }
        return String(day)
    }

    private func barHeight(_ count: Int, peak: Int) -> CGFloat {
        guard peak > 0, count > 0 else { return 4 }
        return max(6, CGFloat(count) / CGFloat(peak) * 44)
    }
}

struct CountBars: View {
    let rows: [CountRow]

    var body: some View {
        let peak = max(rows.map(\.count).max() ?? 1, 1)
        VStack(alignment: .leading, spacing: 8) {
            ForEach(rows) { row in
                HStack(spacing: 8) {
                    Text(row.name)
                        .font(.subheadline)
                        .lineLimit(1)
                        .frame(width: 88, alignment: .leading)
                    GeometryReader { geo in
                        RoundedRectangle(cornerRadius: 4)
                            .fill(Brand.blue)
                            .frame(width: max(4, geo.size.width * CGFloat(row.count) / CGFloat(peak)))
                    }
                    .frame(height: 8)
                    Text("\(row.count)")
                        .font(.subheadline.monospacedDigit())
                        .frame(width: 36, alignment: .trailing)
                }
                .accessibilityElement(children: .combine)
                .accessibilityLabel("\(row.name) \(row.count)")
            }
        }
    }
}

struct RecordCard: View {
    let record: FaultRecord
    let onEdit: () -> Void
    let onDelete: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .firstTextBaseline) {
                if !record.line.isEmpty {
                    Text(Display.location(record.line))
                        .font(.subheadline.weight(.semibold))
                        .padding(.horizontal, 8)
                        .padding(.vertical, 4)
                        .background(Brand.blue.opacity(0.12), in: Capsule())
                }
                Text(record.qty > 0 ? "\(record.item) ×\(record.qty)" : record.item)
                    .font(.subheadline)
                Spacer()
                Text(record.time)
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            Text(record.faultReason)
                .font(.body)
                .frame(maxWidth: .infinity, alignment: .leading)
            HStack {
                Button("修改", action: onEdit)
                Button("删除", role: .destructive, action: onDelete)
            }
            .buttonStyle(.bordered)
            .controlSize(.small)
        }
        .padding()
        .surfaceCard()
    }
}

struct HistorySheet: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            Group {
                if model.dates.isEmpty {
                    ContentUnavailableView("还没有记录", systemImage: "calendar")
                } else {
                    List(model.dates) { row in
                        Button {
                            dismiss()
                            Task { await model.open(date: row.date) }
                        } label: {
                            HStack {
                                Text(Display.longDate(row.date))
                                Spacer()
                                Text("\(row.count) 条")
                                    .foregroundStyle(.secondary)
                                if row.date == model.viewingDate {
                                    Image(systemName: "checkmark")
                                        .foregroundStyle(Brand.blue)
                                }
                            }
                        }
                    }
                }
            }
            .navigationTitle("以前的记录")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("关闭") { dismiss() }
                }
            }
        }
    }
}

struct EditRecordSheet: View {
    let record: FaultRecord

    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    @State private var item: String
    @State private var location: String
    @State private var qty: Int
    @State private var positionSkipped: Bool
    @State private var reason: String
    @State private var composer: ComposerRequest?
    @State private var pendingDelete: String?
    @State private var pendingRename: String?
    @State private var renameDraft = ""
    @FocusState private var reasonFocused: Bool

    init(record: FaultRecord) {
        self.record = record
        _item = State(initialValue: record.item)
        _location = State(initialValue: record.line)
        _qty = State(initialValue: record.line.isEmpty ? record.qty : max(record.qty, 1))
        _positionSkipped = State(
            initialValue: record.line.isEmpty && !LocationRules.omitsPositionAndQuantity(record.item)
        )
        _reason = State(initialValue: record.faultReason)
    }

    private var canSave: Bool {
        LocationRules.draftCanSave(
            item: item,
            location: location,
            qty: qty,
            reason: reason,
            stackerItem: model.stackerItem,
            positionSkipped: positionSkipped
        )
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    Text("\(Display.longDate(record.workDate)) \(record.time)")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                    Text("维修物品")
                        .font(.headline)
                    ChipGrid(
                        labels: model.items,
                        selected: item,
                        columns: 2,
                        title: { model.menuTitle(for: $0) },
                        onDelete: { pendingDelete = $0 },
                        onRename: { name in
                            pendingRename = name
                            renameDraft = model.menuTitle(for: name)
                        }
                    ) { name in
                        select(name)
                    }
                    positionEditor
                    Text("故障原因")
                        .font(.headline)
                    TextEditor(text: reasonBinding)
                        .focused($reasonFocused)
                        .frame(minHeight: 120)
                        .padding(8)
                        .background(Brand.field, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                    HStack {
                        Spacer()
                        Text("\(reason.count) / 1000")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                            .monospacedDigit()
                    }
                    Button {
                        reasonFocused = false
                        Task { await save() }
                    } label: {
                        Text(model.isBusy ? "正在保存" : "保存修改")
                            .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.borderedProminent)
                    .controlSize(.large)
                    .disabled(!canSave || model.isBusy)
                }
                .padding()
            }
            .navigationTitle("修改记录")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("关闭") { dismiss() }
                }
                ToolbarItemGroup(placement: .keyboard) {
                    Spacer()
                    Button("完成") { reasonFocused = false }
                }
            }
        }
        .sheet(item: $composer) { request in
            ComposeSheet(request: request) { newLocation, newQty in
                let outcome = LocationRules.composerOutcome(location: newLocation, qty: newQty)
                location = outcome.location
                qty = outcome.qty
                positionSkipped = outcome.skipped
            }
        }
        .confirmationDialog(
            "删除这个维修物品？",
            isPresented: deletePresented,
            titleVisibility: .visible,
            presenting: pendingDelete
        ) { name in
            Button("删除", role: .destructive) {
                model.deleteItem(name)
                if item == name {
                    item = ""
                    location = ""
                    qty = 0
                    positionSkipped = false
                }
            }
            Button("取消", role: .cancel) {}
        } message: { name in
            Text("「\(model.menuTitle(for: name))」会从这台手机的列表里去掉，刷新后也不会再出现。")
        }
        .alert("菜单名字", isPresented: renamePresented) {
            TextField("菜单名字", text: $renameDraft)
            Button("确定") {
                if let name = pendingRename {
                    model.setMenuName(renameDraft, for: name)
                }
                renameDraft = ""
            }
            Button("取消", role: .cancel) { renameDraft = "" }
        }
    }

    private var deletePresented: Binding<Bool> {
        Binding(
            get: { pendingDelete != nil },
            set: { if !$0 { pendingDelete = nil } }
        )
    }

    private var renamePresented: Binding<Bool> {
        Binding(
            get: { pendingRename != nil },
            set: { if !$0 { pendingRename = nil } }
        )
    }

    private var reasonBinding: Binding<String> {
        Binding(
            get: { reason },
            set: { reason = String($0.prefix(1000)) }
        )
    }

    private var positionEditor: some View {
        VStack(alignment: .leading, spacing: 8) {
            if LocationRules.omitsPositionAndQuantity(item) {
                Text("不需要拉线和数量")
                    .foregroundStyle(.secondary)
            } else if positionSkipped {
                Text("已跳过拉线和数量")
                    .foregroundStyle(.secondary)
                Button("改位置") { openComposer(quantity: false) }
                    .buttonStyle(.bordered)
            } else {
                Text(Display.location(location))
                Text(qty > 0 ? "×\(qty)" : "还没选数量")
                    .foregroundStyle(.secondary)
                if !item.isEmpty && !LocationRules.isValid(item: item, location: location, stackerItem: model.stackerItem) {
                    Text("按现在的规则重选位置")
                        .font(.footnote)
                        .foregroundStyle(.red)
                }
                HStack {
                    Button("改位置") { openComposer(quantity: false) }
                        .disabled(item.isEmpty)
                    Button("改数量") { openComposer(quantity: true) }
                        .disabled(location.isEmpty)
                }
                .buttonStyle(.bordered)
            }
        }
    }

    private func select(_ name: String) {
        if LocationRules.omitsPositionAndQuantity(name) {
            item = name
            location = ""
            qty = 0
            positionSkipped = true
            return
        }
        let keepLocation = !positionSkipped
            && !LocationRules.omitsPositionAndQuantity(item)
            && (item == model.stackerItem) == (name == model.stackerItem)
        item = name
        positionSkipped = false
        if !keepLocation {
            location = ""
            qty = 0
        }
        openComposer(quantity: false)
    }

    private func openComposer(quantity: Bool) {
        composer = ComposerRequest(
            itemName: item,
            isStacker: item == model.stackerItem,
            initialLocation: location,
            initialQty: qty,
            startsAtQuantity: quantity && !location.isEmpty
        )
    }

    private func save() async {
        let saved = await model.update(
            id: record.id,
            item: item,
            location: location,
            qty: qty,
            reason: reason,
            positionSkipped: positionSkipped
        )
        if saved {
            dismiss()
        }
    }
}
