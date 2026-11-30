//
//  ClaudeCodeStatsWidgetView.swift
//  boringNotch
//
import SwiftUI

/// Deduplicated local transcript usage, grouped by provider and UTC day.
/// `estimated` is the part of the Claude numbers recovered from Claude Code's
/// stats-cache.json for sessions whose transcripts were deleted.
struct ClaudeCodeStats: Decodable, Equatable {
    let total: Double
    let last7: Double
    let days: [String: [String: Double]]
    let totals: [String: Double]
    let estimated: Double?
    let updated: String
    let readErrors: Int
}

/// One provider of the token statistics: its key in the stats file, name and color.
struct TokenProvider {
    let key: String
    let name: String
    let rgb: (red: Double, green: Double, blue: Double)

    var color: Color { Color(red: rgb.red, green: rgb.green, blue: rgb.blue) }

    static let all = [
        TokenProvider(key: "claude", name: "Claude", rgb: (0.85, 0.47, 0.34)),
        TokenProvider(key: "codex", name: "Codex", rgb: (0.64, 0.42, 0.92)),
        TokenProvider(key: "antigravity", name: "AGY", rgb: (0.21, 0.74, 0.84)),
    ]
}

/// Local Claude, Codex and Antigravity totals with a daily heat map. Each day
/// takes the color of the provider with the most tokens; a legend entry, when
/// clicked, narrows the card to that provider.
struct ClaudeCodeStatsWidgetView: View {
    static let tint = TokenProvider.all[0].color

    let size: CGSize

    @State private var stats: ClaudeCodeStats?
    /// The provider the card is narrowed to, or nil for all of them.
    @State private var focus: String?

    init(size: CGSize) {
        self.size = size
        // Read once up front so the first frame already has numbers.
        _stats = State(initialValue: Self.load())
    }

    private var isStrip: Bool { size.height < 90 }
    private var title: String { String(localized: "AI Tokens") }

    private static let fileURL: URL = {
        let path = getpwuid(getuid()).flatMap { String(cString: $0.pointee.pw_dir) } ?? NSHomeDirectory()
        return URL(fileURLWithPath: path, isDirectory: true)
            .appendingPathComponent("Library/Application Support/NekoNotch/ai-token-stats.json")
    }()

    private static func load() -> ClaudeCodeStats? {
        guard let data = try? Data(contentsOf: fileURL) else { return nil }
        return try? JSONDecoder().decode(ClaudeCodeStats.self, from: data)
    }

    /// 6 840 000 000 → "6.8b", like the terminal screen.
    static func compact(_ value: Double) -> String {
        switch value {
        case 1_000_000_000...: return String(format: "%.1fb", value / 1_000_000_000)
        case 1_000_000...: return String(format: "%.1fm", value / 1_000_000)
        case 1_000...: return String(format: "%.1fk", value / 1_000)
        default: return String(format: "%.0f", value)
        }
    }

    var body: some View {
        Group {
            if isStrip {
                strip
            } else {
                card
            }
        }
        .frame(width: size.width, height: size.height)
        .help(details)
        .task {
            // Only while the dashboard is on screen; the file is a few kilobytes.
            while !Task.isCancelled {
                let loaded = Self.load()
                if loaded != stats { stats = loaded }
                try? await Task.sleep(for: .seconds(10))
            }
        }
    }

    private var details: String {
        guard let stats else { return String(localized: "No usage data yet") }
        let summary = shownProviders.map { "\($0.name): \(Self.compact(stats.totals[$0.key] ?? 0))" }
            .joined(separator: "\n")
        let estimate = (stats.estimated ?? 0) > 0
            ? "\n" + String(localized: "Includes \(Self.compact(stats.estimated ?? 0)) estimated from Claude Code's statistics for sessions whose transcripts were deleted.")
            : ""
        return summary + estimate + "\n" + String(localized: "Local transcripts only; includes cache tokens. Claude chats without token records are excluded. Days use UTC.")
            + "\n" + String(localized: "Updated") + ": " + stats.updated
            + (stats.readErrors > 0 ? "\n" + String(localized: "Some usage files could not be read") : "")
    }

    /// Claude and Codex always; other providers once they have usage.
    private var shownProviders: [TokenProvider] {
        TokenProvider.all.filter { $0.key == "claude" || $0.key == "codex" || (stats?.totals[$0.key] ?? 0) > 0 }
    }

    private var focused: TokenProvider? { shownProviders.first { $0.key == focus } }

    /// The tokens of the last seven UTC days (today included) of one provider.
    private func last7(of key: String, in stats: ClaudeCodeStats) -> Double {
        let cutoff = HeatMap.dayString(Date().addingTimeInterval(-6 * 86_400))
        return stats.days.filter { $0.key >= cutoff }.values.reduce(0) { $0 + ($1[key] ?? 0) }
    }

    private var legend: some View {
        HStack(spacing: 9) {
            ForEach(shownProviders, id: \.key) { provider in
                Button {
                    withAnimation(.easeInOut(duration: 0.2)) { focus = focus == provider.key ? nil : provider.key }
                } label: {
                    Label(provider.name, systemImage: "circle.fill")
                        .foregroundStyle(provider.color)
                        .opacity(focus == nil || focus == provider.key ? 1 : 0.35)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .help(focus == provider.key ? String(localized: "Show all providers")
                                            : String(localized: "Show only \(provider.name)"))
            }
        }
        .font(.system(size: 8, weight: .medium))
        .lineLimit(1)
        .fixedSize()
    }

    // MARK: Two rows tall

    private var card: some View {
        DashboardCard(icon: "square.grid.3x3.fill", tint: Self.tint, title: title) {
            if let stats {
                Text(verbatim: String(localized: "7d") + " " + Self.compact(focused.map { last7(of: $0.key, in: stats) } ?? stats.last7))
                    .font(.system(size: 10, weight: .semibold, design: .rounded))
                    .foregroundStyle(.secondary)
                    .monospacedDigit()
                    .lineLimit(1)
                    .minimumScaleFactor(0.65)
            }
        } content: {
            if let stats {
                Spacer(minLength: 4)
                HStack(alignment: .center, spacing: 8) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(verbatim: Self.compact(focused.map { stats.totals[$0.key] ?? 0 } ?? stats.total))
                            .font(.system(size: 24, weight: .bold, design: .rounded))
                            .foregroundStyle(focused?.color ?? Self.tint)
                            .lineLimit(1)
                            .minimumScaleFactor(0.6)
                        Text(verbatim: focused?.name ?? String(localized: "Total tokens"))
                            .font(.system(size: 10, weight: .semibold))
                            .foregroundStyle(.secondary)
                            .lineLimit(1)
                            .minimumScaleFactor(0.8)
                    }
                    .frame(width: size.width < 220 ? 62 : 74, alignment: .leading)
                    HeatMap(days: stats.days, providers: shownProviders, focus: focused)
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                }
                .padding(.top, 2)
                legend.padding(.top, 5)
            } else {
                emptyState
            }
        }
    }

    // MARK: One row tall

    private var strip: some View {
        DashboardCardChrome(tint: Self.tint) {
            if let stats {
                ViewThatFits(in: .horizontal) {
                    HStack(spacing: 14) {
                        DashboardCardTitle(icon: "square.grid.3x3.fill", tint: Self.tint, title: title)
                        Text(verbatim: Self.compact(stats.total))
                            .font(.system(size: 15, weight: .bold, design: .rounded))
                            .foregroundStyle(Self.tint)
                            .lineLimit(1)
                            .fixedSize()
                        Text(verbatim: String(localized: "7d") + " " + Self.compact(stats.last7))
                            .font(.system(size: 10, weight: .semibold, design: .rounded))
                            .foregroundStyle(.secondary)
                            .lineLimit(1)
                            .fixedSize()
                    }
                    .frame(maxHeight: .infinity)

                    // Narrow: the numbers go under the title.
                    VStack(alignment: .leading, spacing: 7) {
                        DashboardCardTitle(icon: "square.grid.3x3.fill", tint: Self.tint, title: title)
                        HStack(spacing: 8) {
                            Text(verbatim: Self.compact(stats.total))
                                .font(.system(size: 11, weight: .bold, design: .rounded))
                                .foregroundStyle(Self.tint)
                            Text(verbatim: String(localized: "7d") + " " + Self.compact(stats.last7))
                                .font(.system(size: 10, weight: .semibold, design: .rounded))
                                .foregroundStyle(.secondary)
                        }
                        .lineLimit(1)
                        .fixedSize()
                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
                }
                .frame(maxHeight: .infinity)
            } else {
                emptyState
            }
        }
    }

    private var emptyState: some View {
        Text("No usage data yet")
            .font(.system(size: 11))
            .foregroundStyle(.secondary)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}

/// Weeks as columns, Monday to Sunday as rows, newest week on the right. The
/// shade follows the day's tokens against the 95th percentile of the visible
/// days, see reference(of:in:). Hovering a day
/// shows its date and each provider's tokens and share.
private struct HeatMap: View {
    let days: [String: [String: Double]]
    let providers: [TokenProvider]
    /// When set, only this provider's tokens are drawn, in its color.
    let focus: TokenProvider?

    static func dayString(_ date: Date) -> String { formatter.string(from: date) }

    @State private var hovered: Cell?

    private static let gap: CGFloat = 2.5
    private static let utc: Calendar = {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "UTC") ?? .gmt
        return calendar
    }()
    private static let formatter: DateFormatter = {
        let formatter = DateFormatter()
        formatter.dateFormat = "yyyy-MM-dd"
        formatter.timeZone = TimeZone(identifier: "UTC")
        formatter.locale = Locale(identifier: "en_US_POSIX")
        return formatter
    }()
    /// Days are UTC, so the label is formatted in UTC too.
    private static let labelFormatter: DateFormatter = {
        let formatter = DateFormatter()
        formatter.timeZone = TimeZone(identifier: "UTC")
        formatter.setLocalizedDateFormatFromTemplate("MMMd EEE")
        return formatter
    }()

    private struct Cell: Equatable {
        let date: Date
        let rect: CGRect
        let row: Int
    }

    /// Where every day sits; drawing and hovering share it.
    private struct Grid {
        let side: CGFloat
        let columns: Int
        let originX: CGFloat
        let firstMonday: Date
        let today: Date

        func rect(column: Int, row: Int) -> CGRect {
            CGRect(x: originX + CGFloat(column) * (side + HeatMap.gap), y: CGFloat(row) * (side + HeatMap.gap),
                   width: side, height: side)
        }

        func date(column: Int, row: Int) -> Date? {
            guard let date = HeatMap.utc.date(byAdding: .day, value: column * 7 + row, to: firstMonday),
                  date <= today else { return nil }
            return date
        }
    }

    private static func grid(in size: CGSize) -> Grid? {
        let side = floor((size.height - gap * 6) / 7)
        guard side > 2 else { return nil }
        let columns = max(1, min(26, Int((size.width + gap) / (side + gap))))
        let calendar = utc
        let today = calendar.startOfDay(for: Date())
        // Monday of the current week, then back to the first visible week.
        let sinceMonday = (calendar.component(.weekday, from: today) + 5) % 7  // weekday: 1 = Sunday
        guard let thisMonday = calendar.date(byAdding: .day, value: -sinceMonday, to: today),
              let firstMonday = calendar.date(byAdding: .weekOfYear, value: -(columns - 1), to: thisMonday)
        else { return nil }
        let gridWidth = CGFloat(columns) * (side + gap) - gap
        return Grid(side: side, columns: columns, originX: size.width - gridWidth,
                    firstMonday: firstMonday, today: today)
    }

    private static func cell(at point: CGPoint, in size: CGSize) -> Cell? {
        guard let grid = grid(in: size) else { return nil }
        let step = grid.side + gap
        let column = Int(floor((point.x - grid.originX) / step))
        let row = Int(floor(point.y / step))
        guard (0..<grid.columns).contains(column), (0..<7).contains(row) else { return nil }
        let rect = grid.rect(column: column, row: row)
        // The gaps between squares count as nothing.
        guard rect.insetBy(dx: -0.5, dy: -0.5).contains(point),
              let date = grid.date(column: column, row: row) else { return nil }
        return Cell(date: date, rect: rect, row: row)
    }

    var body: some View {
        GeometryReader { proxy in
            Canvas { context, canvasSize in
                guard let grid = Self.grid(in: canvasSize) else { return }
                let reference = Self.reference(of: grid, in: days)

                for column in 0..<grid.columns {
                    for row in 0..<7 {
                        guard let date = grid.date(column: column, row: row) else { continue }
                        let usage = days[Self.formatter.string(from: date)] ?? [:]
                        let tokens = tokens(of: usage)
                        let color: Color
                        if tokens <= 0 {
                            color = Color.white.opacity(0.08)
                        } else {
                            let level = min(4, Int(min(1, (tokens / reference).squareRoot()) * 5))
                            color = (focus ?? Self.leader(of: usage)).color.opacity(Self.shades[level])
                        }
                        let rect = grid.rect(column: column, row: row)
                        context.fill(Path(roundedRect: rect, cornerRadius: grid.side * 0.25), with: .color(color))
                    }
                }
            }
            .contentShape(Rectangle())
            .onContinuousHover { phase in
                switch phase {
                case .active(let point): hovered = Self.cell(at: point, in: proxy.size)
                case .ended: hovered = nil
                }
            }
            .overlay(alignment: .topLeading) {
                if let hovered {
                    // A view, not a Canvas stroke: the Canvas clips at its bounds,
                    // which cut the ring of the top row and the right column.
                    // The explicit top-leading stack matters: an implicit one
                    // centres the small ring in the bubble's width first.
                    let ring = hovered.rect.insetBy(dx: -1, dy: -1)
                    ZStack(alignment: .topLeading) {
                        RoundedRectangle(cornerRadius: hovered.rect.width * 0.3)
                            .stroke(Color.white.opacity(0.85), lineWidth: 1)
                            .frame(width: ring.width, height: ring.height)
                            .offset(x: ring.minX, y: ring.minY)
                        bubble(for: hovered, in: proxy.size)
                    }
                    .allowsHitTesting(false)
                }
            }
        }
        // The card's own tooltip would cover the bubble.
        .help("")
    }

    /// Five shades, from a light day to a heavy one.
    private static let shades = [0.4, 0.55, 0.7, 0.85, 1.0]

    /// The 95th percentile of the visible days' totals (days without usage
    /// left out). A day's shade is the square root of its tokens over this
    /// value: the logarithm put nearly every day in the top shade, since daily
    /// use spans three orders of magnitude, and the maximum lets one huge day
    /// dim all others. The focused view keeps the reference of all providers,
    /// so a shade means the same number of tokens in both views.
    private static func reference(of grid: Grid, in days: [String: [String: Double]]) -> Double {
        var totals: [Double] = []
        for column in 0..<grid.columns {
            for row in 0..<7 {
                guard let date = grid.date(column: column, row: row) else { continue }
                let total = (days[formatter.string(from: date)] ?? [:]).values.reduce(0, +)
                if total > 0 { totals.append(total) }
            }
        }
        guard !totals.isEmpty else { return 1 }
        totals.sort()
        return max(1, totals[Int(0.95 * Double(totals.count - 1))])
    }

    /// The day's tokens: all providers, or only the focused one.
    private func tokens(of usage: [String: Double]) -> Double {
        focus.map { usage[$0.key] ?? 0 } ?? usage.values.reduce(0, +)
    }

    /// The provider with the most tokens that day. Colors are not blended: a
    /// blend of two legend colors reads as a fourth provider. The hover bubble
    /// shows every provider's share.
    private static func leader(of usage: [String: Double]) -> TokenProvider {
        TokenProvider.all.max { (usage[$0.key] ?? 0) < (usage[$1.key] ?? 0) } ?? TokenProvider.all[0]
    }

    private func bubble(for cell: Cell, in size: CGSize) -> some View {
        let usage = days[Self.formatter.string(from: cell.date)] ?? [:]
        let width: CGFloat = 150
        let total = usage.values.reduce(0, +)
        // Providers without usage that day are left out.
        let used = providers.filter { (usage[$0.key] ?? 0) > 0 }
        let height: CGFloat = 33 + 11 * CGFloat(max(1, used.count))
        // Beside the square, flipped to stay inside the heat map.
        let x = min(max(cell.rect.midX - width / 2, 0), max(size.width - width, 0))
        let below = cell.rect.maxY + 4
        let y = cell.row < 4 && below + height <= size.height + 12 ? below : max(cell.rect.minY - height - 4, -12)
        return VStack(alignment: .leading, spacing: 2) {
            Text(verbatim: Self.labelFormatter.string(from: cell.date))
                .font(.system(size: 9, weight: .semibold))
                .foregroundStyle(.secondary)
            ForEach(used, id: \.key) { provider in
                providerLine(provider.name, usage[provider.key] ?? 0, total, provider.color)
                    .opacity(focus == nil || focus?.key == provider.key ? 1 : 0.45)
            }
            if used.isEmpty {
                Text("No usage")
                    .font(.system(size: 9, weight: .semibold))
                    .foregroundStyle(.secondary)
            }
        }
        .padding(.horizontal, 7)
        .padding(.vertical, 5)
        .frame(width: width, alignment: .leading)
        .background(RoundedRectangle(cornerRadius: 7).fill(Color.black.opacity(0.88)))
        .overlay(RoundedRectangle(cornerRadius: 7).stroke(Color.white.opacity(0.12), lineWidth: 1))
        .fixedSize(horizontal: false, vertical: true)
        .offset(x: x, y: y)
        .allowsHitTesting(false)
    }

    private func providerLine(_ name: String, _ tokens: Double, _ total: Double, _ color: Color) -> some View {
        HStack(spacing: 4) {
            Circle().fill(color).frame(width: 5, height: 5)
            Text(verbatim: name).foregroundStyle(color)
            Spacer(minLength: 4)
            // The numbers keep their full width; only the name may shorten.
            Text(verbatim: ClaudeCodeStatsWidgetView.compact(tokens)).monospacedDigit()
                .fixedSize()
            Text(verbatim: total > 0 ? "\(Int((tokens / total * 100).rounded()))%" : "–")
                .monospacedDigit()
                .foregroundStyle(.secondary)
                .fixedSize()
                .frame(minWidth: 30, alignment: .trailing)
        }
        .font(.system(size: 9, weight: .semibold, design: .rounded))
        .lineLimit(1)
    }
}
