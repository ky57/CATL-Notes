import SwiftUI

struct RecordView: View {
    @Environment(AppModel.self) private var model
    @State private var item = ""
    @State private var location = ""
    @State private var qty = 0
    @State private var positionSkipped = false
    @State private var reason = ""
    @State private var composer: ComposerRequest?
    @State private var showAdd = false
    @State private var newItemName = ""
    @State private var pendingDelete: String?
    @State private var pendingRename: String?
    @State private var renameDraft = ""
    @FocusState private var reasonFocused: Bool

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
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                itemSection
                if !item.isEmpty {
                    selectionCard
                }
                reasonSection
                saveSection
            }
            .padding()
        }
        .scrollDismissesKeyboard(.interactively)
        .pageBackdrop()
        .refreshable { await model.reload() }
        .sheet(item: $composer) { request in
            ComposeSheet(request: request) { newLocation, newQty in
                let outcome = LocationRules.composerOutcome(location: newLocation, qty: newQty)
                item = request.itemName
                location = outcome.location
                qty = outcome.qty
                positionSkipped = outcome.skipped
            }
        }
        .alert("添加分类", isPresented: $showAdd) {
            TextField("分类名称", text: $newItemName)
            Button("添加") { Task { await addCustomItem() } }
            Button("取消", role: .cancel) { newItemName = "" }
        } message: {
            Text("最多 24 字")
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
        .onChange(of: model.connectionGeneration) { _, _ in
            item = ""
            location = ""
            qty = 0
            positionSkipped = false
            composer = nil
        }
        .toolbar {
            ToolbarItemGroup(placement: .keyboard) {
                Spacer()
                Button("完成") { reasonFocused = false }
            }
        }
    }

    private var itemSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text("维修物品")
                    .font(.headline)
                Spacer()
                Button("其他") { showAdd = true }
                    .disabled(model.isBusy || model.online != true)
            }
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
                if LocationRules.omitsPositionAndQuantity(name) {
                    item = name
                    location = ""
                    qty = 0
                    positionSkipped = true
                    return
                }
                composer = ComposerRequest(
                    itemName: name,
                    isStacker: name == model.stackerItem,
                    initialLocation: "",
                    initialQty: 0,
                    startsAtQuantity: false
                )
            }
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

    private var selectionCard: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(model.menuTitle(for: item)).font(.headline)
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
                HStack {
                    Button("改位置") { openComposer(quantity: false) }
                    Button("改数量") { openComposer(quantity: true) }
                        .disabled(location.isEmpty)
                }
                .buttonStyle(.bordered)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding()
        .surfaceCard()
    }

    private var reasonSection: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("故障原因")
                .font(.headline)
            TextEditor(text: reasonBinding)
                .focused($reasonFocused)
                .frame(minHeight: 120)
                .padding(8)
                .background(Brand.field, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                .accessibilityLabel("故障原因")
        }
    }

    private var saveSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            Button {
                reasonFocused = false
                Task { await save() }
            } label: {
                Text(model.isBusy ? "正在保存" : "保存记录")
                    .frame(maxWidth: .infinity)
            }
            .buttonStyle(.borderedProminent)
            .controlSize(.large)
            .disabled(!canSave || model.isBusy || model.online != true)
            Button("清空") { clearDraft() }
                .buttonStyle(.bordered)
        }
    }

    private var reasonBinding: Binding<String> {
        Binding(
            get: { reason },
            set: { reason = String($0.prefix(1000)) }
        )
    }

    private func openComposer(quantity: Bool) {
        composer = ComposerRequest(
            itemName: item,
            isStacker: item == model.stackerItem,
            initialLocation: location,
            initialQty: qty,
            startsAtQuantity: quantity
        )
    }

    private func save() async {
        let saved = await model.create(
            item: item,
            location: location,
            qty: qty,
            reason: reason,
            positionSkipped: positionSkipped
        )
        if saved {
            clearDraft()
        }
    }

    private func clearDraft() {
        item = ""
        location = ""
        qty = 0
        positionSkipped = false
        reason = ""
    }

    private func addCustomItem() async {
        let name = newItemName
        newItemName = ""
        guard let created = await model.addItem(name: name) else { return }
        if LocationRules.omitsPositionAndQuantity(created) {
            item = created
            location = ""
            qty = 0
            positionSkipped = true
            return
        }
        try? await Task.sleep(for: .milliseconds(400))
        composer = ComposerRequest(
            itemName: created,
            isStacker: created == model.stackerItem,
            initialLocation: "",
            initialQty: 0,
            startsAtQuantity: false
        )
    }
}
