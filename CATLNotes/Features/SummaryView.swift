import SwiftUI
import UIKit

struct SummaryView: View {
    @Environment(AppModel.self) private var model
    @State private var archive: String?
    @State private var loadingArchive = false

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                VStack(alignment: .leading, spacing: 4) {
                    Text("每日汇总")
                        .font(.title2.bold())
                    Text(Display.longDate(model.viewingDate))
                        .foregroundStyle(.secondary)
                    Text("18:15 自动出，18:20 前能用")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                }

                SavingsBoard(curve: model.savingsCurve)

                if let summary = model.summary {
                    Text(summary.summary)
                        .font(.callout.monospaced())
                        .textSelection(.enabled)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding()
                        .surfaceCard()
                    Text(summary.auto ? "自动生成 · \(Display.clock(summary.updatedAt))" : "手动生成 · \(Display.clock(summary.updatedAt))")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                } else {
                    ContentUnavailableView(
                        "还没汇总",
                        systemImage: "doc.text",
                        description: Text("有记录就可以点「立即汇总」。")
                    )
                }

                Button {
                    Task { await model.generateSummary() }
                } label: {
                    Text(model.isBusy ? "正在汇总" : "立即汇总")
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(.borderedProminent)
                .disabled(model.stats.total == 0 || model.isBusy || model.online != true)

                Button("复制汇总") {
                    guard let text = model.summary?.summary, !text.isEmpty else { return }
                    UIPasteboard.general.string = text
                    model.banner = StatusBanner(text: "汇总已复制", isError: false)
                }
                .buttonStyle(.bordered)
                .disabled(model.summary == nil)

                Divider()

                Text("归档")
                    .font(.headline)
                Button {
                    Task { await loadArchive() }
                } label: {
                    Text(loadingArchive ? "正在取归档" : "查看归档")
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(.bordered)
                .disabled(model.online != true || loadingArchive || model.viewingDate.isEmpty)
            }
            .padding()
        }
        .pageBackdrop()
        .refreshable { await model.reload() }
        .sheet(isPresented: archivePresented) {
            NavigationStack {
                ScrollView {
                    Text(archive ?? "")
                        .font(.footnote.monospaced())
                        .textSelection(.enabled)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding()
                }
                .navigationTitle(model.viewingDate.isEmpty ? "归档" : model.viewingDate)
                .navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    ToolbarItem(placement: .cancellationAction) {
                        Button("关闭") { archive = nil }
                    }
                    ToolbarItem(placement: .primaryAction) {
                        Button("复制") {
                            UIPasteboard.general.string = archive
                            model.banner = StatusBanner(text: "归档已复制", isError: false)
                        }
                    }
                    ToolbarItem(placement: .bottomBar) {
                        SaveReportButton(fillsWidth: false)
                    }
                    if let archive {
                        ToolbarItem(placement: .confirmationAction) {
                            ShareLink(item: archive, subject: Text(model.viewingDate)) {
                                Image(systemName: "square.and.arrow.up")
                            }
                            .accessibilityLabel("分享归档")
                        }
                    }
                }
            }
        }
    }

    private var archivePresented: Binding<Bool> {
        Binding(
            get: { archive != nil },
            set: { if !$0 { archive = nil } }
        )
    }

    private func loadArchive() async {
        loadingArchive = true
        defer { loadingArchive = false }
        do {
            archive = try await model.reportFile()
        } catch {
            model.fail(error.localizedDescription)
        }
    }
}
