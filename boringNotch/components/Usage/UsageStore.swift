//
//  UsageStore.swift
//  boringNotch
//
//  Reads the usage files that the collector scripts in scripts/ write (see
//  scripts/AI_USAGE.md) so the notch can draw its own gauges. Read-only; no
//  credentials or network access are involved.
//
import Combine
import Foundation
import SwiftUI

struct UsageMetric: Decodable, Equatable {
    let title: String
    let formattedValue: String
    let normalizedValue: Double?
    /// Codex windows: when the window restarts. Past it, usage is shown as 0%.
    var resetsAt: Date? = nil
}

struct UsageSnapshot: Decodable, Equatable {
    let title: String
    let symbol: String?
    var metrics: [UsageMetric]
    let lastUpdatedDate: Date?
    var staleAt: Date? = nil
    /// App quota only: whether Claude Code is signed in to the same account,
    /// as the collector found it; nil when unknown.
    var sameAccount: Bool? = nil

    /// For one account seen through two clients: the sample whose reset time
    /// has not passed, then the newer one.
    static func fresher(_ a: UsageSnapshot?, _ b: UsageSnapshot?, at now: Date) -> UsageSnapshot? {
        guard let a, let b else { return a ?? b }
        let aExpired = a.staleAt.map { now >= $0 } == true
        let bExpired = b.staleAt.map { now >= $0 } == true
        if aExpired != bExpired { return aExpired ? b : a }
        return (a.lastUpdatedDate ?? .distantPast) >= (b.lastUpdatedDate ?? .distantPast) ? a : b
    }

    /// Windows whose reset time has passed restart at 0%. Only metrics that
    /// carry resetsAt (Codex) change; the Claude CLI keeps its old value.
    func resettingWindows(at now: Date) -> UsageSnapshot {
        var copy = self
        copy.metrics = metrics.map { metric in
            guard let reset = metric.resetsAt, now >= reset, metric.normalizedValue != nil else { return metric }
            return UsageMetric(title: metric.title, formattedValue: "0%", normalizedValue: 0)
        }
        return copy
    }

    /// "gpt-6.2-astra" → "Astra 6.2", "gpt-5.1-codex-max" → "Codex Max 5.1",
    /// "gpt-5" → "GPT-5"; anything else is returned unchanged.
    static func shortModelName(_ raw: String) -> String {
        let parts = raw.split(separator: "-").map(String.init)
        guard parts.count >= 2, parts[0].lowercased() == "gpt",
              Double(parts[1]) != nil else { return raw }
        let version = parts[1]
        let name = parts.dropFirst(2).map { $0.prefix(1).uppercased() + $0.dropFirst() }
        return name.isEmpty ? "GPT-" + version : (name + [version]).joined(separator: " ")
    }

    /// The Codex tab: quota windows only (past their reset at 0%) and a short
    /// model name. The export's context share is left out: it belongs to one
    /// conversation, not to the quota.
    func codexDisplay(at now: Date) -> UsageSnapshot {
        var copy = resettingWindows(at: now)
        copy.metrics = copy.metrics.compactMap { metric in
            switch metric.title {
            case "Model":
                return UsageMetric(title: "Model", formattedValue: Self.shortModelName(metric.formattedValue),
                                   normalizedValue: nil)
            case "Context":
                return nil
            default:
                return metric
            }
        }
        return copy
    }

    func isStale(at now: Date) -> Bool {
        guard let lastUpdatedDate else { return true }
        return now.timeIntervalSince(lastUpdatedDate) > 15 * 60 || staleAt.map { now >= $0 } == true
    }

    /// Rate-limit windows such as "5h" or "7d", drawn as rings.
    var windows: [UsageMetric] {
        metrics.filter { $0.normalizedValue != nil && Self.isWindowTitle($0.title) }
    }

    /// Other measured values (context size, per-model weekly limits), drawn as bars.
    var bars: [UsageMetric] {
        metrics.filter { $0.normalizedValue != nil && !Self.isWindowTitle($0.title) }
    }

    var model: String? {
        metrics.first { $0.title == "Model" }?.formattedValue
    }

    /// Antigravity: the conversation's context, formatted "119K / 512K".
    var context: UsageMetric? {
        metrics.first { $0.title == "Context" && $0.normalizedValue != nil }
    }

    var compactions: Int {
        metrics.first { $0.title == "Compactions" }.flatMap { Int($0.formattedValue) } ?? 0
    }

    /// "gemini-4-neon-medium" → "Gemini 4 Neon", "claude-opus-5-5-high" → "Opus 5.5".
    /// The trailing effort level is dropped; anything else is returned unchanged.
    static func shortAgyModelName(_ raw: String) -> String {
        var parts = raw.lowercased().split(separator: "-").map(String.init)
        if let last = parts.last, ["low", "medium", "high", "max"].contains(last) { parts.removeLast() }
        func word(_ part: String) -> String { part.prefix(1).uppercased() + part.dropFirst() }
        switch parts.first {
        case "gemini" where parts.count >= 2:
            return parts.map(word).joined(separator: " ")
        case "claude" where parts.count >= 3:
            let version = parts.dropFirst(2).joined(separator: ".")
            return word(parts[1]) + " " + version
        default:
            return raw
        }
    }

    private static func isWindowTitle(_ title: String) -> Bool {
        guard let last = title.last, "mhd".contains(last) else { return false }
        return Double(title.dropLast()) != nil
    }
}

struct UsageSource: Identifiable {
    let id: String
    let displayName: String
    let icon: String
    let relativePath: String
    let tint: Color

    var url: URL { Self.homeDirectory.appendingPathComponent(relativePath) }

    /// NSHomeDirectory() is the sandbox container inside a sandboxed app.
    private static let homeDirectory: URL = {
        let path = getpwuid(getuid()).flatMap { String(cString: $0.pointee.pw_dir) } ?? NSHomeDirectory()
        return URL(fileURLWithPath: path, isDirectory: true)
    }()

    /// The Claude App quota. The dashboard's quota card is built on it and
    /// switches to the CLI limits and to Codex.
    static let claude = UsageSource(
        id: "claude",
        displayName: "Claude",
        icon: "staroflife",
        relativePath: "Library/Application Support/NekoNotch/claude-app-quota.json",
        tint: Color(red: 0.85, green: 0.47, blue: 0.34)
    )

    static let codex = UsageSource(
        id: "codex",
        displayName: "Codex",
        icon: "camera.aperture",
        relativePath: "Library/Application Support/NekoNotch/codex-usage.json",
        tint: Color(red: 0.36, green: 0.62, blue: 1.0)
    )

    /// The context of the newest Antigravity conversation, not a quota.
    static let antigravity = UsageSource(
        id: "antigravity",
        displayName: "AGY",
        icon: "sparkles",
        relativePath: "Library/Application Support/NekoNotch/antigravity-context.json",
        tint: Color(red: 0.21, green: 0.74, blue: 0.84)
    )

    static let all: [UsageSource] = [claude, codex, antigravity]

    static let claudeCLI = UsageSource(
        id: "claudeCLI", displayName: "Claude CLI", icon: "staroflife",
        relativePath: "Library/Application Support/NekoNotch/claude-cli-limits.json",
        tint: Color(red: 0.85, green: 0.47, blue: 0.34)
    )
}

/// Decode each account's original sample; never select between accounts by age.
/// Only when the collector marks both clients as one account (sameAccount) may
/// the card pick the fresher sample, see UsageSnapshot.fresher.
enum ClaudeQuotaDecoder {
    private struct History: Decodable {
        let version: Int
        let samples: [Sample]
        let sameAccount: Bool?
    }
    private struct Sample: Decodable {
        let t: Double
        let u: Values?
        let fh: Double?
        let sd: Double?
    }
    private struct Values: Decodable {
        let fh: Double?
        let sd: Double?
    }
    private struct Limits: Decodable {
        let t: Double
        let five_hour: Window?
        let seven_day: Window?
    }
    private struct Window: Decodable {
        let used: Double?
        let resets_at: Double?
    }
    private static func metric(_ title: String, _ value: Double?) -> UsageMetric? {
        guard let value, value.isFinite, (0...100).contains(value) else { return nil }
        return UsageMetric(title: title, formattedValue: String(format: "%g%%", value), normalizedValue: value / 100)
    }
    static func app(_ data: Data) throws -> UsageSnapshot? {
        let history = try JSONDecoder().decode(History.self, from: data)
        guard (1...2).contains(history.version), let sample = history.samples.max(by: { $0.t < $1.t }) else { return nil }
        let metrics = [metric("5h", history.version == 2 ? sample.u?.fh : sample.fh),
                       metric("7d", history.version == 2 ? sample.u?.sd : sample.sd)].compactMap { $0 }
        guard !metrics.isEmpty else { return nil }
        return UsageSnapshot(title: "Claude App", symbol: "staroflife", metrics: metrics,
                             lastUpdatedDate: Date(timeIntervalSince1970: sample.t / 1000),
                             sameAccount: history.sameAccount)
    }
    static func cli(_ data: Data) throws -> UsageSnapshot? {
        let limits = try JSONDecoder().decode(Limits.self, from: data)
        let metrics = [metric("5h", limits.five_hour?.used), metric("7d", limits.seven_day?.used)].compactMap { $0 }
        guard !metrics.isEmpty else { return nil }
        // A passed reset time makes the old sample stale, not a new 0% sample.
        let reset = [limits.five_hour?.resets_at, limits.seven_day?.resets_at].compactMap { $0 }.min()
        return UsageSnapshot(title: "Claude CLI", symbol: "staroflife", metrics: metrics,
                             lastUpdatedDate: Date(timeIntervalSince1970: limits.t),
                             staleAt: reset.map { Date(timeIntervalSince1970: $0) })
    }
}

@MainActor
final class UsageStore: ObservableObject {
    static let shared = UsageStore()

    @Published private(set) var snapshots: [String: UsageSnapshot] = [:]

    private var modificationDates: [String: Date] = [:]
    private var timer: Timer?
    private var watchers = 0

    private static let decoder: JSONDecoder = {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        return decoder
    }()

    /// Polls only while a usage page is on screen.
    func beginWatching() {
        watchers += 1
        guard timer == nil else { return }
        refresh()
        let timer = Timer(timeInterval: 5, repeats: true) { [weak self] _ in
            Task { @MainActor in self?.refresh() }
        }
        timer.tolerance = 1
        RunLoop.main.add(timer, forMode: .common)
        self.timer = timer
    }

    func endWatching() {
        watchers = max(0, watchers - 1)
        guard watchers == 0 else { return }
        timer?.invalidate()
        timer = nil
    }

    private func refresh() {
        for source in UsageSource.all + [UsageSource.claudeCLI] {
            let modified = (try? source.url.resourceValues(forKeys: [.contentModificationDateKey]))?
                .contentModificationDate
            guard modified != modificationDates[source.id] else { continue }

            // Preserve the last valid sample during a partial write or a
            // temporarily unavailable file. Its original date continues aging.
            guard let data = try? Data(contentsOf: source.url) else { continue }
            let snapshot: UsageSnapshot?
            switch source.id {
            case "claude": snapshot = try? ClaudeQuotaDecoder.app(data)
            case "claudeCLI": snapshot = try? ClaudeQuotaDecoder.cli(data)
            default: snapshot = try? Self.decoder.decode(UsageSnapshot.self, from: data)
            }
            if let snapshot {
                snapshots[source.id] = snapshot
                modificationDates[source.id] = modified
            }
        }
    }
}
