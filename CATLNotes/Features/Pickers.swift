import SwiftUI

struct ComposerRequest: Identifiable {
    let id = UUID()
    let itemName: String
    let isStacker: Bool
    let initialLocation: String
    let initialQty: Int
    let startsAtQuantity: Bool
}

struct ComposeSheet: View {
    let request: ComposerRequest
    let onDone: (String, Int) -> Void

    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    @State private var line: String
    @State private var side: String
    @State private var temp: String
    @State private var showingQuantity: Bool
    @State private var customQty = ""
    @State private var qtyError = ""

    init(request: ComposerRequest, onDone: @escaping (String, Int) -> Void) {
        self.request = request
        self.onDone = onDone
        let parts = request.initialLocation.split(separator: "-").map(String.init)
        _line = State(initialValue: parts.count > 0 ? parts[0] : "")
        _side = State(initialValue: parts.count > 1 ? parts[1] : "")
        _temp = State(initialValue: parts.count > 2 ? parts[2] : "")
        _showingQuantity = State(initialValue: request.startsAtQuantity && !request.initialLocation.isEmpty)
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    Text(model.menuTitle(for: request.itemName))
                        .font(.headline)
                    if showingQuantity {
                        quantitySection
                    } else {
                        locationSection
                    }
                }
                .padding()
            }
            .navigationTitle(showingQuantity ? "选择数量" : "选择位置")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("关闭") { dismiss() }
                }
            }
        }
        .presentationDetents([.large])
        .presentationDragIndicator(.visible)
    }

    private var locationSection: some View {
        VStack(alignment: .leading, spacing: 16) {
            sectionTitle("L23–L26")
            ChipGrid(labels: model.lines, selected: line, columns: 3) { value in
                line = value
                confirmIfComplete()
            }
            sectionTitle("A/B 面")
            ChipGrid(labels: model.sides, selected: side, columns: 2) { value in
                side = value
                confirmIfComplete()
            }
            if request.isStacker {
                sectionTitle("温度")
                ChipGrid(labels: model.temps, selected: temp, columns: 2) { value in
                    temp = value
                    confirmIfComplete()
                }
            }
            Button("跳过") { skipSecondLevel() }
                .buttonStyle(.bordered)
        }
    }

    private var quantitySection: some View {
        VStack(alignment: .leading, spacing: 16) {
            if let code = locationCode {
                Text(Display.location(code))
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            }
            Button("返回改位置") { showingQuantity = false }
                .font(.subheadline)
            sectionTitle("1–5")
            ChipGrid(labels: ["1", "2", "3", "4", "5"], selected: presetSelection, columns: 5) { label in
                if let value = Int(label) {
                    finish(value)
                }
            }
            HStack {
                TextField("自定义", text: $customQty)
                    .keyboardType(.numberPad)
                    .textFieldStyle(.roundedBorder)
                    .onChange(of: customQty) { _, newValue in
                        let digits = newValue.filter(\.isNumber)
                        customQty = String(digits.prefix(3))
                    }
                    .accessibilityLabel("自定义数量")
                Button("确定") {
                    finish(Int(customQty) ?? 0)
                }
                .buttonStyle(.borderedProminent)
            }
            if !qtyError.isEmpty {
                Text(qtyError)
                    .font(.footnote)
                    .foregroundStyle(.red)
            }
        }
    }

    private var presetSelection: String {
        (1...5).contains(request.initialQty) ? String(request.initialQty) : ""
    }

    private var locationCode: String? {
        guard model.lines.contains(line), model.sides.contains(side) else { return nil }
        if request.isStacker {
            guard model.temps.contains(temp) else { return nil }
            return "\(line)-\(side)-\(temp)"
        }
        return "\(line)-\(side)"
    }

    private func confirmIfComplete() {
        guard locationCode != nil else { return }
        showingQuantity = true
    }

    private func skipSecondLevel() {
        onDone("", 0)
        dismiss()
    }

    private func finish(_ value: Int) {
        guard let code = locationCode else {
            qtyError = "请先选位置"
            showingQuantity = false
            return
        }
        guard (1...999).contains(value) else {
            qtyError = "数量请填 1 到 999 的整数"
            return
        }
        onDone(code, value)
        dismiss()
    }

    private func sectionTitle(_ text: String) -> some View {
        Text(text)
            .font(.subheadline.weight(.semibold))
            .foregroundStyle(.secondary)
    }
}

struct ChipGrid: View {
    let labels: [String]
    let selected: String
    let columns: Int
    var title: (String) -> String = { $0 }
    var onDelete: ((String) -> Void)? = nil
    var onRename: ((String) -> Void)? = nil
    let onSelect: (String) -> Void

    var body: some View {
        LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 8), count: columns), spacing: 8) {
            ForEach(labels, id: \.self) { label in
                chip(label)
            }
        }
    }

    @ViewBuilder
    private func chip(_ label: String) -> some View {
        if onDelete != nil || onRename != nil {
            chipButton(label)
                .contextMenu {
                    if onRename != nil {
                        Button("自定义菜单名字") {
                            onRename?(label)
                        }
                    }
                    if let onDelete {
                        Button("删除", role: .destructive) {
                            onDelete(label)
                        }
                    }
                }
                .accessibilityHint(menuHint)
        } else {
            chipButton(label)
        }
    }

    private var menuHint: String {
        switch (onRename != nil, onDelete != nil) {
        case (true, true):
            return "长按后可以改菜单名字或删除"
        case (true, false):
            return "长按后可以改菜单名字"
        case (false, true):
            return "长按后可以删除"
        case (false, false):
            return ""
        }
    }

    private func chipButton(_ label: String) -> some View {
        let isSelected = label == selected
        return Button {
            onSelect(label)
        } label: {
            Text(title(label))
                .font(.body.weight(.semibold))
                .frame(maxWidth: .infinity)
                .padding(.vertical, 12)
                .background(
                    isSelected ? Brand.blue : Brand.field,
                    in: RoundedRectangle(cornerRadius: 12)
                )
                .foregroundStyle(isSelected ? Color.white : Color.primary)
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }
}
