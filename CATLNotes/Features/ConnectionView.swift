import SwiftUI

struct ConnectionView: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                Text("切换通信")
                    .font(.title2.bold())

                ForEach(ServerEndpoint.allCases) { endpoint in
                    if endpoint == .custom {
                        customCard
                    } else {
                        presetCard(endpoint)
                    }
                }

                Button {
                    Task { await model.testConnection() }
                } label: {
                    Text(model.isLoading ? "正在测试" : "测试连接")
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(.borderedProminent)
                .disabled(model.isLoading)

                if let health = model.health {
                    VStack(alignment: .leading, spacing: 4) {
                        Text("\(health.app ?? "CATL-CFBC") \(health.version ?? "")")
                            .font(.headline)
                        Text("今天 \(health.todayCount ?? 0) 条，累计 \(health.totalCount ?? 0) 条")
                        if let serverTime = health.serverTime, !serverTime.isEmpty {
                        //    Text("服务器时间 \(serverTime)")
                              //  .foregroundStyle(.secondary)
                        }
                    }
                    .font(.subheadline)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding()
                    .surfaceCard()
                }
            }
            .padding()
        }
        .pageBackdrop()
        .refreshable { await model.reload() }
    }

    private func presetCard(_ endpoint: ServerEndpoint) -> some View {
        let selected = model.endpoint == endpoint
        return optionCard(selected: selected) {
            VStack(alignment: .leading, spacing: 10) {
                Button {
                    model.switchTo(endpoint)
                } label: {
                    titleRow(endpoint.title, selected: selected)
                }
                .buttonStyle(.plain)
                .accessibilityLabel(endpoint.title)
                .accessibilityAddTraits(selected ? .isSelected : [])
                HostField(endpoint: endpoint, stored: model.host(for: endpoint))
            }
        }
    }

    private var customCard: some View {
        let selected = model.endpoint == .custom
        return optionCard(selected: selected) {
            VStack(alignment: .leading, spacing: 10) {
                Button {
                    model.switchTo(.custom)
                } label: {
                    titleRow(ServerEndpoint.custom.title, selected: selected)
                }
                .buttonStyle(.plain)
                .accessibilityLabel(ServerEndpoint.custom.title)
                .accessibilityAddTraits(selected ? .isSelected : [])
                CustomIPField()
            }
        }
    }

    private func optionCard<Content: View>(selected: Bool, @ViewBuilder content: () -> Content) -> some View {
        content()
            .padding()
            .frame(maxWidth: .infinity, alignment: .leading)
            .contentShape(Rectangle())
            .surfaceCard(
                cornerRadius: 16,
                stroke: selected ? Brand.blue : Brand.hairline,
                lineWidth: selected ? 2 : 1
            )
    }

    private func titleRow(_ title: String, selected: Bool) -> some View {
        HStack(alignment: .center, spacing: 12) {
            Text(title)
                .font(.title3.bold())
            Spacer()
            if selected {
                Image(systemName: "checkmark.circle.fill")
                    .font(.title2)
                    .foregroundStyle(Brand.blue)
            }
        }
        .contentShape(Rectangle())
    }
}

private struct HostField: View {
    let endpoint: ServerEndpoint
    let stored: String

    @Environment(AppModel.self) private var model
    @State private var draft = ""
    @FocusState private var focused: Bool

    var body: some View {
        HStack(spacing: 8) {
            TextField("地址", text: $draft)
                .textFieldStyle(.roundedBorder)
                .keyboardType(.numbersAndPunctuation)
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()
                .font(.body.monospaced())
                .focused($focused)
                .accessibilityLabel("\(endpoint.title)地址")
                .onSubmit { commit() }
                .onChange(of: draft) { _, newValue in
                    let filtered = String(newValue.filter { $0.isNumber || $0 == "." }.prefix(15))
                    if filtered != newValue {
                        draft = filtered
                    }
                }
            Text(ServerEndpoint.portText)
                .font(.body.monospaced())
                .foregroundStyle(.secondary)
                .accessibilityLabel("端口 \(ServerEndpoint.portText)")
        }
        .onAppear { draft = stored }
        .onChange(of: stored) { _, newValue in
            if !focused {
                draft = newValue
            }
        }
        .onChange(of: focused) { _, isFocused in
            if !isFocused {
                commit()
            }
        }
    }

    private func commit() {
        let current = model.host(for: endpoint)
        guard draft != current else { return }
        if model.updateHost(draft, for: endpoint) {
            draft = model.host(for: endpoint)
        } else {
            draft = current
        }
    }
}

struct CustomIPField: View {
    var compact = false
    @Environment(AppModel.self) private var model
    @State private var draft = ""
    @State private var portDraft = ""
    @FocusState private var focused: Bool
    @FocusState private var portFocused: Bool

    var body: some View {
        HStack(spacing: 8) {
            TextField("输入 IP", text: $draft)
                .textFieldStyle(.roundedBorder)
                .keyboardType(.numbersAndPunctuation)
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()
                .font(compact ? .footnote.monospaced() : .body.monospaced())
                .focused($focused)
                .accessibilityLabel("自定义 IP")
                .onSubmit { apply() }
                .onChange(of: draft) { _, newValue in
                    let filtered = String(newValue.filter { $0.isNumber || $0 == "." }.prefix(15))
                    if filtered != newValue {
                        draft = filtered
                    }
                }
            Text(":")
                .font(compact ? .footnote.monospaced() : .body.monospaced())
                .foregroundStyle(.secondary)
            TextField("端口", text: $portDraft)
                .textFieldStyle(.roundedBorder)
                .keyboardType(.numberPad)
                .font(compact ? .footnote.monospaced() : .body.monospaced())
                .focused($portFocused)
                .frame(width: compact ? 56 : 64)
                .accessibilityLabel("自定义端口")
                .onSubmit { apply() }
                .onChange(of: portDraft) { _, newValue in
                    let filtered = String(newValue.filter(\.isNumber).prefix(5))
                    if filtered != newValue {
                        portDraft = filtered
                    }
                }
            Button("使用") {
                apply()
            }
            .buttonStyle(.borderedProminent)
            .controlSize(compact ? .small : .regular)
        }
        .onAppear {
            draft = model.customHost
            portDraft = String(model.customPort)
        }
        .onChange(of: model.customHost) { _, newValue in
            if !focused {
                draft = newValue
            }
        }
        .onChange(of: model.customPort) { _, newValue in
            if !portFocused {
                portDraft = String(newValue)
            }
        }
        .onChange(of: focused) { _, isFocused in
            if !isFocused {
                applyIfChanged()
            }
        }
        .onChange(of: portFocused) { _, isFocused in
            if !isFocused {
                applyIfChanged()
            }
        }
    }

    private func applyIfChanged() {
        guard draft != model.customHost || portDraft != String(model.customPort) else { return }
        apply()
    }

    private func apply() {
        _ = model.useCustomEndpoint(host: draft, port: portDraft)
        draft = model.customHost
        portDraft = String(model.customPort)
    }
}
