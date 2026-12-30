//
//  UsageWidgetView.swift
//  boringNotch
//
import Defaults
import SwiftUI

/// A Claude or Codex usage card that adapts to the cells it is given:
/// two rows tall draws a ring per rate-limit window, one row tall becomes a
/// horizontal strip that degrades gracefully as it gets narrower.
struct UsageWidgetView: View {
    let source: UsageSource
    let size: CGSize

    @ObservedObject private var store = UsageStore.shared
    @AppStorage("claudeQuotaClient") private var claudeClient = "app"
    @Default(.claudeMergeSameAccount) private var mergeSameAccount

    /// The quota card: Claude (App / CLI, or both merged), Codex and the
    /// Antigravity context behind one switch.
    private var isClaude: Bool { source.id == "claude" }
    /// One account behind both Claude clients: one Claude tab, the fresher sample wins.
    private var isMerged: Bool { isClaude && mergeSameAccount && store.snapshots["claude"]?.sameAccount == true }
    private var showsCodex: Bool { isClaude && claudeClient == "codex" }
    /// Antigravity has no quota file; its tab shows the newest conversation's context.
    private var showsAgy: Bool { isClaude && claudeClient == "agy" }
    /// The source on screen: its tint, icon and fallback title.
    private var shown: UsageSource { showsCodex ? .codex : showsAgy ? .antigravity : source }
    /// The sources behind the switch. Only the chosen one's icon sits beside
    /// the title; the names are in its menu, as four icons crowded the title
    /// out at 4 columns.
    private var tabs: [(label: String, icon: String, value: String)] {
        let others = [("Codex", UsageSource.codex.icon, "codex"),
                      ("Antigravity", UsageSource.antigravity.icon, "agy")]
        return isMerged
            ? [("Claude", UsageSource.claude.icon, "app")] + others
            : [("Claude App", UsageSource.claude.icon, "app"), ("Claude CLI", "terminal", "cli")] + others
    }
    private func isSelected(_ value: String) -> Bool {
        // Merged, the CLI choice is part of the single Claude tab.
        isMerged && value == "app" ? !showsCodex && !showsAgy : claudeClient == value
    }
    private var snapshot: UsageSnapshot? {
        guard isClaude else { return store.snapshots[source.id] }
        if showsCodex { return store.snapshots["codex"]?.codexDisplay(at: Date()) }
        if showsAgy { return store.snapshots["antigravity"] }
        if isMerged {
            return UsageSnapshot.fresher(store.snapshots["claude"], store.snapshots["claudeCLI"], at: Date())
        }
        return store.snapshots[claudeClient == "cli" ? "claudeCLI" : "claude"]
    }
    private var isStrip: Bool { size.height < 90 }
    private var title: String { isClaude ? shown.displayName : snapshot?.title ?? source.displayName }
    private var icon: String { snapshot?.symbol ?? shown.icon }
    private var tint: Color { shown.tint }

    var body: some View {
        Group {
            if isStrip {
                if isClaude { claudeStrip } else { strip }
            } else {
                card
            }
        }
        .frame(width: size.width, height: size.height)
        .onAppear { store.beginWatching() }
        .onDisappear { store.endWatching() }
    }

    private var clientSelector: some View {
        let current = tabs.first { isSelected($0.value) } ?? tabs[0]
        // An inline picker: the menu draws its own checkmark, so each item
        // keeps one icon. Swapping an item's icon for a checkmark left the
        // menu showing stale icons.
        let selection = Binding(get: { current.value }, set: { claudeClient = $0 })
        return Menu {
            Picker(selection: selection) {
                ForEach(tabs, id: \.value) { tab in
                    Label(tab.label, systemImage: tab.icon).tag(tab.value)
                }
            } label: {
                EmptyView()
            }
            .pickerStyle(.inline)
            .labelsHidden()
        } label: {
            HStack(spacing: 3) {
                Image(systemName: current.icon)
                    .font(.system(size: 9, weight: .semibold))
                Image(systemName: "chevron.up.chevron.down")
                    .font(.system(size: 6, weight: .semibold))
                    .foregroundStyle(.secondary)
            }
            .foregroundStyle(Color.white)
            .padding(.horizontal, 7)
            .frame(height: 18)
            .background(Capsule().fill(tint.opacity(0.40)))
            .contentShape(Capsule())
        }
        // The borderless style draws only the label's icon; a plain button
        // keeps the capsule and the chevron.
        .menuStyle(.button)
        .buttonStyle(.plain)
        .menuIndicator(.hidden)
        .fixedSize()
        .help(current.label)
        .accessibilityLabel(current.label)
    }

    private func sampleDescription(at now: Date) -> String {
        guard let snapshot else { return String(localized: "No usage data yet") }
        if showsAgy, let model = snapshot.model {
            let date = snapshot.lastUpdatedDate?.formatted(date: .abbreviated, time: .standard) ?? "—"
            return snapshot.title + "\n" + model + " · " + compactionText(snapshot)
                + "\n" + String(localized: "Last step") + ": " + date
        }
        let age = Freshness.text(of: snapshot.lastUpdatedDate, at: now) ?? "—"
        let date = snapshot.lastUpdatedDate?.formatted(date: .abbreviated, time: .standard) ?? "—"
        return snapshot.title + " · " + age + "\n" + String(localized: "Updated") + ": " + date
    }

    private var claudeStrip: some View {
        TimelineView(.periodic(from: .now, by: 30)) { context in
            DashboardCardChrome(tint: tint) {
                VStack(alignment: .leading, spacing: 4) {
                    HStack(spacing: 4) {
                        Text(verbatim: title).font(.system(size: 12, weight: .semibold))
                        Spacer(minLength: 0)
                        clientSelector
                    }
                    HStack(spacing: 6) {
                        if showsAgy, let snapshot, let context = snapshot.context {
                            Text(verbatim: String(localized: "Context") + " "
                                 + percentText(context) + " · " + context.formattedValue)
                                .font(.system(size: 10, weight: .semibold, design: .rounded))
                            Spacer(minLength: 0)
                        } else if !showsAgy, let snapshot {
                            ForEach(snapshot.windows, id: \.title) { metric in
                                Text(verbatim: metric.title + " " + metric.formattedValue)
                                    .font(.system(size: 10, weight: .semibold, design: .rounded))
                            }
                            Spacer(minLength: 0)
                        } else {
                            Text("No usage data yet").font(.system(size: 10)).foregroundStyle(.secondary)
                        }
                    }
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
                }
            }
            .help(sampleDescription(at: context.date))
        }
    }

    // MARK: Two rows tall

    /// The age goes under the title, where it has room; a pill beside the
    /// title was cut down to a digit, most of all in Chinese.
    private var card: some View {
        TimelineView(.periodic(from: .now, by: 30)) { context in
            let date = snapshot?.lastUpdatedDate
            let age = Freshness.text(of: date, at: context.date)
            // Only the age, as on the Claude tab; the model name crowded the header.
            let subtitle = [isClaude ? nil : snapshot?.model, age].compactMap { $0 }.joined(separator: " · ")
            DashboardCard(icon: icon, tint: tint, title: title, subtitle: subtitle.isEmpty ? nil : subtitle) {
                if isClaude { clientSelector } else { FreshnessDot(date: date, now: context.date) }
            } content: {
                if showsAgy, let snapshot, let context = snapshot.context {
                    agyContext(snapshot, context: context)
                } else if !showsAgy, let snapshot {
                    rings(snapshot)
                } else {
                    emptyState
                }
            }
            .help(isClaude ? sampleDescription(at: context.date) : "")
        }
    }

    @ViewBuilder
    private func rings(_ snapshot: UsageSnapshot) -> some View {
        let windows = snapshot.windows
        let bars = snapshot.bars
        let hasSubtitle = snapshot.model != nil || snapshot.lastUpdatedDate != nil
        let headerHeight: CGFloat = hasSubtitle ? 26 : 22
        // Padding, header, the bar rows, and the minimum gaps between them.
        let reserved: CGFloat = 18 + headerHeight + CGFloat(bars.count) * 14 + 22
        let byHeight = size.height - reserved
        let byWidth = (size.width - 18) / CGFloat(max(windows.count, 1)) - 8
        let diameter = min(max(min(byHeight, byWidth), 40), 64)

        Spacer(minLength: 4)
        HStack(spacing: 0) {
            ForEach(windows, id: \.title) { metric in
                GaugeRing(
                    fraction: metric.normalizedValue ?? 0,
                    valueText: metric.formattedValue,
                    label: metric.title,
                    tint: tint,
                    diameter: diameter
                )
                .frame(maxWidth: .infinity)
            }
        }
        // Spare height becomes equal gaps between the title, the rings and
        // the bars, with the last row sitting on the card's bottom padding.
        // With no bars the rings are centred under the title instead.
        Spacer(minLength: 6)
        ForEach(bars, id: \.title) { metric in
            GaugeBar(
                fraction: metric.normalizedValue ?? 0,
                valueText: metric.formattedValue,
                label: metric.title,
                tint: tint
            )        }
    }

    // MARK: Antigravity context

    private func percentText(_ metric: UsageMetric) -> String {
        "\(Int(((metric.normalizedValue ?? 0) * 100).rounded()))%"
    }

    private func compactionText(_ snapshot: UsageSnapshot) -> String {
        snapshot.compactions == 0
            ? String(localized: "Not compacted")
            : String(localized: "Compacted \(snapshot.compactions) times")
    }

    /// The ring and the token count lead, the model and the compaction state
    /// follow. The conversation title, a name Antigravity makes up, sits on
    /// one line at the bottom; the whole title is in the tooltip.
    @ViewBuilder
    private func agyContext(_ snapshot: UsageSnapshot, context: UsageMetric) -> some View {
        let diameter = min(max(min(size.height - 74, (size.width - 18) * 0.44), 44), 72)
        let parts = context.formattedValue.components(separatedBy: " / ")
        Spacer(minLength: 4)
        HStack(spacing: 10) {
            GaugeRing(
                fraction: context.normalizedValue ?? 0,
                valueText: percentText(context),
                label: String(localized: "Context"),
                tint: tint,
                diameter: diameter
            )
            VStack(alignment: .leading, spacing: 2) {
                HStack(alignment: .firstTextBaseline, spacing: 3) {
                    Text(verbatim: parts[0])
                        .font(.system(size: 17, weight: .bold, design: .rounded))
                    if parts.count > 1 {
                        Text(verbatim: "/ " + parts[1])
                            .font(.system(size: 10, weight: .semibold, design: .rounded))
                            .foregroundStyle(.secondary)
                    }
                }
                .monospacedDigit()
                .lineLimit(1)
                .minimumScaleFactor(0.7)
                if let model = snapshot.model {
                    Text(verbatim: UsageSnapshot.shortAgyModelName(model))
                        .font(.system(size: 11, weight: .semibold))
                        .lineLimit(1)
                        .minimumScaleFactor(0.8)
                }
                Text(compactionText(snapshot))
                    .font(.system(size: 10, weight: .medium))
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .padding(.horizontal, 4)
        Spacer(minLength: 6)
        Text(verbatim: snapshot.title)
            .font(.system(size: 10, weight: .medium))
            .foregroundStyle(.secondary)
            .lineLimit(1)
            .truncationMode(.tail)
            .padding(.horizontal, 4)
            .help(snapshot.title)
    }

    // MARK: One row tall

    /// Widest layout that fits wins: title + all gauges + freshness, then
    /// without the freshness pill, then a stacked title/chips layout.
    private var strip: some View {
        DashboardCardChrome(tint: tint) {
            if let snapshot {
                let metrics = snapshot.windows + snapshot.bars
                ViewThatFits(in: .horizontal) {
                    stripRow(snapshot, metrics: metrics, showsPill: true)
                    stripRow(snapshot, metrics: metrics, showsPill: false)
                    stripStacked(snapshot, metrics: metrics)
                }
                .frame(maxHeight: .infinity)
            } else {
                emptyState
            }
        }
    }

    private func stripRow(_ snapshot: UsageSnapshot, metrics: [UsageMetric], showsPill: Bool) -> some View {
        HStack(spacing: 14) {
            DashboardCardTitle(icon: icon, tint: tint, title: title, subtitle: snapshot.model)
            ForEach(metrics, id: \.title) { metric in
                MiniGauge(
                    fraction: metric.normalizedValue ?? 0,
                    valueText: metric.formattedValue,
                    label: metric.title,
                    tint: tint
                )
            }
            if showsPill {
                FreshnessPill(date: snapshot.lastUpdatedDate)
            }
        }
        .frame(maxHeight: .infinity)
    }

    private func stripStacked(_ snapshot: UsageSnapshot, metrics: [UsageMetric]) -> some View {
        VStack(alignment: .leading, spacing: 7) {
            DashboardCardTitle(icon: icon, tint: tint, title: title)
            HStack(spacing: 8) {
                ForEach(metrics.prefix(3), id: \.title) { metric in
                    HStack(spacing: 3) {
                        Text(metric.title)
                            .foregroundStyle(.secondary)
                        Text(metric.formattedValue)
                            .fontWeight(.bold)
                            .foregroundStyle(usageGaugeColor(used: metric.normalizedValue ?? 0, tint: tint))
                    }
                    .font(.system(size: 10, design: .rounded))
                    .lineLimit(1)
                    .fixedSize()
                }
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
    }

    private var emptyState: some View {
        Text("No usage data yet")
            .font(.system(size: 11))
            .foregroundStyle(.secondary)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}
