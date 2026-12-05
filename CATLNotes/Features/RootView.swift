import SwiftUI

struct RootView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        VStack(spacing: 0) {
            header
            if let banner = model.banner {
                bannerBar(banner)
            }
            TabView {
                Tab("记录", systemImage: "square.and.pencil") {
                    NavigationStack { RecordView() }
                }
                Tab("报表", systemImage: "list.bullet.rectangle") {
                    NavigationStack { TodayView() }
                }
                Tab("汇总", systemImage: "doc.text") {
                    NavigationStack { SummaryView() }
                }
                Tab("连接", systemImage: "antenna.radiowaves.left.and.right") {
                    NavigationStack { ConnectionView() }
                }
            }
            .toolbarBackground(Brand.bar, for: .tabBar)
            .toolbarBackground(.visible, for: .tabBar)
            .toolbarColorScheme(colorScheme == .dark ? .dark : .light, for: .tabBar)
        }
        .task { await model.reload() }
        .onChange(of: scenePhase) { _, phase in
            if phase == .active {
                Task { await model.reload() }
            }
        }
        .sensoryFeedback(.success, trigger: model.feedbackTick)
        .background {
            PageBackground()
        }
    }

    private var header: some View {
        VStack(spacing: 0) {
            VStack(alignment: .leading, spacing: 8) {
                HStack(alignment: .center) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("CATL Notes")
                            .font(.title2.bold())
                        Text("故障记录")
                            .font(.subheadline)
                    }
                    Spacer()
                    HStack(spacing: 6) {
                        Circle()
                            .fill(statusColor)
                            .frame(width: 8, height: 8)
                        Text(statusText)
                            .font(.subheadline.weight(.semibold))
                        if model.online == true, let latency = model.testLatencyMs {
                            Text("\(latency) ms")
                                .font(.subheadline.weight(.medium).monospacedDigit())
                                .foregroundStyle(.white.opacity(0.8))
                                .padding(.leading, 4)
                        }
                        if model.isLoading {
                            ProgressView()
                                .controlSize(.small)
                                .tint(.white)
                        }
                    }
                    .accessibilityElement(children: .combine)
                    .accessibilityLabel(statusAccessibilityLabel)
                }
                headerClock
            }
            .padding(.horizontal)
            .padding(.top, 8)
            .padding(.bottom, 12)
            .foregroundStyle(.white)
            .background {
                PageBackground(style: .header)
            }

            if model.online == false, let lastError = model.lastError {
                Text(lastError)
                    .font(.caption)
                    .foregroundStyle(.red)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.horizontal)
                    .padding(.vertical, 8)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(Brand.bar)
            }
        }
    }

    private var headerClock: some View {
        TimelineView(.periodic(from: .now, by: 1)) { context in
            VStack(alignment: .leading, spacing: 2) {
                Text(clockTime(context.date))
                    .font(.system(size: 32, weight: .heavy))
                    .monospacedDigit()
                    .tracking(-1.2)
                Text(clockDate(context.date))
                    .font(.subheadline.weight(.medium))
                    .foregroundStyle(Color(red: 213.0 / 255.0, green: 232.0 / 255.0, blue: 255.0 / 255.0))
            }
            .accessibilityElement(children: .combine)
            .accessibilityLabel("当前时间 \(clockTime(context.date)) \(clockDate(context.date))")
        }
    }

    private func clockTime(_ date: Date) -> String {
        let calendar = Calendar.current
        let hour = calendar.component(.hour, from: date)
        let minute = calendar.component(.minute, from: date)
        let second = calendar.component(.second, from: date)
        return String(format: "%02d:%02d:%02d", hour, minute, second)
    }

    private func clockDate(_ date: Date) -> String {
        let calendar = Calendar.current
        let year = calendar.component(.year, from: date)
        let month = calendar.component(.month, from: date)
        let day = calendar.component(.day, from: date)
        let weekday = calendar.component(.weekday, from: date)
        let names = ["", "星期日", "星期一", "星期二", "星期三", "星期四", "星期五", "星期六"]
        let name = names.indices.contains(weekday) ? names[weekday] : ""
        return "\(year)年\(month)月\(day)日\(name)"
    }

    private var statusText: String {
        if model.online == true { return "在线" }
        if model.online == false { return "离线" }
        return "检测中"
    }

    private var statusAccessibilityLabel: String {
        if model.online == true, let latency = model.testLatencyMs {
            return "在线 \(latency) 毫秒"
        }
        return statusText
    }

    private var statusColor: Color {
        if model.online == true { return .green }
        if model.online == false { return .red }
        return .white.opacity(0.75)
    }

    private func bannerBar(_ banner: StatusBanner) -> some View {
        HStack(alignment: .top, spacing: 8) {
            Image(systemName: banner.isError ? "exclamationmark.triangle.fill" : "checkmark.circle.fill")
            Text(banner.text)
                .font(.subheadline)
                .frame(maxWidth: .infinity, alignment: .leading)
            Button("关闭") { model.dismissBanner() }
                .font(.subheadline)
        }
        .padding(10)
        .background(banner.isError ? Color.red.opacity(colorScheme == .dark ? 0.28 : 0.12) : Color.green.opacity(colorScheme == .dark ? 0.28 : 0.14))
        .foregroundStyle(colorScheme == .dark ? Color.white : Color.primary)
    }
}
