import SwiftUI
import UniformTypeIdentifiers

struct SavingsBoard: View {
    let curve: [SavingsDay]

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("收益看板")
                .font(.headline)
            SavingsLineChart(days: curve)
        }
        .padding()
        .surfaceCard()
        .accessibilityElement(children: .combine)
        .accessibilityLabel(accessibilityText)
    }

    private var accessibilityText: String {
        let curveText = curve.map { "\($0.date) \(String($0.total))" }.joined(separator: "，")
        return "收益看板，\(curveText)"
    }
}

struct SavingsLineChart: View {
    let days: [SavingsDay]

    private var peak: Int {
        max(days.map(\.total).max() ?? 0, 0)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Text("近 14 天")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                Spacer()
                if let last = days.last {
                    Text(String(last.total))
                        .font(.caption.weight(.semibold).monospacedDigit())
                        .foregroundStyle(Brand.blue)
                }
            }
            if days.isEmpty {
                Text("近 14 天还没有数据")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity, minHeight: 112, alignment: .leading)
            } else {
                HStack(alignment: .top, spacing: 4) {
                    VStack {
                        Text(String(peak))
                        Spacer()
                        Text("0")
                    }
                    .font(.caption2.monospacedDigit())
                    .foregroundStyle(.secondary)
                    .frame(width: 40, height: 64, alignment: .trailing)
                    VStack(spacing: 2) {
                        chart
                            .frame(height: 64)
                        HStack {
                            if let first = days.first {
                                Text(String(first.date.suffix(5)))
                            }
                            Spacer()
                            if days.count > 2 {
                                Text(String(days[days.count / 2].date.suffix(5)))
                            }
                            Spacer()
                            if let last = days.last {
                                Text(String(last.date.suffix(5)))
                            }
                        }
                        .font(.caption2.monospacedDigit())
                        .foregroundStyle(.secondary)
                    }
                }
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(days.map { "\($0.date) \(String($0.total))" }.joined(separator: "，"))
    }

    private var chart: some View {
        Canvas { context, size in
            let points = plot(in: size)
            var grid = Path()
            for index in 0..<4 {
                let y = size.height * CGFloat(index) / 3
                grid.move(to: CGPoint(x: 0, y: y))
                grid.addLine(to: CGPoint(x: size.width, y: y))
            }
            context.stroke(grid, with: .color(Brand.hairline), lineWidth: 1)
            var fill = Path()
            if let first = points.first {
                fill.move(to: CGPoint(x: first.x, y: size.height))
                fill.addLine(to: first)
                for point in points.dropFirst() {
                    fill.addLine(to: point)
                }
                if let last = points.last {
                    fill.addLine(to: CGPoint(x: last.x, y: size.height))
                }
                fill.closeSubpath()
            }
            context.fill(
                fill,
                with: .linearGradient(
                    Gradient(colors: [Brand.blue.opacity(0.28), Brand.blue.opacity(0.02)]),
                    startPoint: CGPoint(x: size.width / 2, y: 0),
                    endPoint: CGPoint(x: size.width / 2, y: size.height)
                )
            )
            var line = Path()
            if let first = points.first {
                line.move(to: first)
                for point in points.dropFirst() {
                    line.addLine(to: point)
                }
            }
            context.stroke(
                line,
                with: .color(Brand.blue),
                style: StrokeStyle(lineWidth: 2, lineCap: .round, lineJoin: .round)
            )
            for (index, point) in points.enumerated() {
                let radius: CGFloat = index == points.count - 1 ? 3.5 : 2
                let mark = CGRect(x: point.x - radius, y: point.y - radius, width: radius * 2, height: radius * 2)
                context.fill(Path(ellipseIn: mark), with: .color(Brand.blue))
            }
        }
    }

    private func plot(in size: CGSize) -> [CGPoint] {
        guard !days.isEmpty else { return [] }
        let top: CGFloat = 6
        let plotHeight = max(size.height - 12, 1)
        let slot = size.width / CGFloat(days.count)
        let ceiling = CGFloat(max(peak, 1))
        return days.enumerated().map { index, day in
            let x = slot * CGFloat(index) + slot / 2
            let y = top + (1 - CGFloat(day.total) / ceiling) * plotHeight
            return CGPoint(x: x, y: y)
        }
    }
}

struct ReportDocument: FileDocument {
    static var readableContentTypes: [UTType] { [ReportFile.contentType] }

    var text: String

    init(text: String) {
        self.text = text
    }

    init(configuration: ReadConfiguration) throws {
        guard let data = configuration.file.regularFileContents else {
            throw CocoaError(.fileReadCorruptFile)
        }
        text = String(decoding: data, as: UTF8.self)
    }

    func fileWrapper(configuration: WriteConfiguration) throws -> FileWrapper {
        FileWrapper(regularFileWithContents: Data(text.utf8))
    }
}

enum ReportFile {
    static let contentType: UTType = UTType(filenameExtension: "md") ?? .plainText

    static func filename(from start: String, to end: String) -> String {
        if start.isEmpty || end.isEmpty { return "CATL-CFBC_report" }
        return "CATL-CFBC_\(start)_\(end)"
    }
}

struct ExportRangePicker: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        HStack(spacing: 8) {
            Text("从")
            DatePicker(
                "从",
                selection: dateBinding(\.exportFrom),
                displayedComponents: .date
            )
            .labelsHidden()
            Text("到")
            DatePicker(
                "到",
                selection: dateBinding(\.exportTo),
                displayedComponents: .date
            )
            .labelsHidden()
        }
        .font(.subheadline)
        .datePickerStyle(.compact)
    }

    private func dateBinding(_ keyPath: ReferenceWritableKeyPath<AppModel, String>) -> Binding<Date> {
        Binding(
            get: { DayMath.date(from: model[keyPath: keyPath]) ?? Date() },
            set: { model[keyPath: keyPath] = DayMath.iso(from: $0) }
        )
    }
}

struct SaveReportButton: View {
    @Environment(AppModel.self) private var model
    var text: String?
    var fillsWidth = true

    @State private var document: ReportDocument?
    @State private var presenting = false
    @State private var preparing = false
    @State private var choosingRange = false
    @State private var pendingExport = false

    var body: some View {
        Button {
            if text != nil {
                Task { await prepare() }
            } else {
                choosingRange = true
            }
        } label: {
            Text(preparing ? "正在准备" : "保存到文件")
                .frame(maxWidth: fillsWidth ? .infinity : nil)
        }
        .buttonStyle(.bordered)
        .disabled(preparing || (text == nil && model.viewingDate.isEmpty))
        .sheet(isPresented: $choosingRange, onDismiss: {
            if pendingExport {
                pendingExport = false
                presenting = true
            }
        }) {
            NavigationStack {
                ExportRangePicker()
                    .padding()
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
                    .navigationTitle("导出日期")
                    .navigationBarTitleDisplayMode(.inline)
                    .toolbar {
                        ToolbarItem(placement: .cancellationAction) {
                            Button("取消") { choosingRange = false }
                        }
                        ToolbarItem(placement: .confirmationAction) {
                            Button("保存") { Task { await prepareFromSheet() } }
                                .disabled(preparing)
                        }
                    }
            }
            .presentationDetents([.height(180)])
        }
        .fileExporter(
            isPresented: $presenting,
            document: document,
            contentType: ReportFile.contentType,
            defaultFilename: ReportFile.filename(from: model.exportFrom, to: model.exportTo)
        ) { result in
            switch result {
            case .success:
                model.banner = StatusBanner(text: "报表已保存", isError: false)
            case .failure(let error):
                model.fail(error.localizedDescription)
            }
        }
    }

    private func prepare() async {
        preparing = true
        defer { preparing = false }
        let body: String
        if let text {
            body = text
        } else {
            do {
                body = try await model.reportFile()
            } catch {
                model.fail(error.localizedDescription)
                return
            }
        }
        document = ReportDocument(text: body)
        presenting = true
    }

    private func prepareFromSheet() async {
        preparing = true
        defer { preparing = false }
        do {
            document = ReportDocument(text: try await model.reportFile())
            pendingExport = true
            choosingRange = false
        } catch {
            model.fail(error.localizedDescription)
        }
    }
}
