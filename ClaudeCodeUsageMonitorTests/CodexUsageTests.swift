import SwiftUI
import XCTest
@testable import ClaudeCodeUsageMonitor

final class CodexUsageTests: XCTestCase {

    private func line(
        limitID: String? = "codex",
        primary: String? = #"{"used_percent":12.0,"window_minutes":300,"resets_at":1798000000}"#,
        secondary: String? = #"{"used_percent":21.0,"window_minutes":10080,"resets_at":1798400000}"#,
        type: String = "token_count"
    ) -> String {
        let id = limitID.map { "\"\($0)\"" } ?? "null"
        return #"{"timestamp":"2026-12-21T05:24:52.392Z","type":"event_msg","payload":{"type":"\#(type)","info":null,"rate_limits":{"limit_id":\#(id),"primary":\#(primary ?? "null"),"secondary":\#(secondary ?? "null"),"plan_type":"team"}}}"#
    }

    // MARK: - Parser

    func test_parses_both_windows_plan_and_timestamp() throws {
        let usage = try XCTUnwrap(CodexUsageParser.parse(line: line()))
        XCTAssertEqual(usage.windows.map(\.usedPercent), [12, 21])
        XCTAssertEqual(usage.windows.map(\.windowMinutes), [300, 10080])
        XCTAssertEqual(usage.windows.first?.resetsAt, Date(timeIntervalSince1970: 1798000000))
        XCTAssertEqual(usage.planType, "team")
        XCTAssertEqual(usage.observedAt?.timeIntervalSince1970 ?? 0, 1797830692.392, accuracy: 0.001)
    }

    func test_weekly_only_plan_yields_single_window() throws {
        let usage = try XCTUnwrap(CodexUsageParser.parse(line: line(
            primary: #"{"used_percent":3.0,"window_minutes":10080,"resets_at":1798404742}"#,
            secondary: nil
        )))
        XCTAssertEqual(usage.windows.count, 1)
        XCTAssertEqual(usage.windows.first?.title, "Weekly Limit")
    }

    func test_ignores_other_limit_ids_and_events_without_windows() {
        XCTAssertNil(CodexUsageParser.parse(line: line(limitID: "codex_other_model")))
        XCTAssertNil(CodexUsageParser.parse(line: line(primary: nil, secondary: nil)))
        XCTAssertNil(CodexUsageParser.parse(line: line(type: "agent_message")))
        XCTAssertNil(CodexUsageParser.parse(line: "not json"))
    }

    func test_accepts_missing_limit_id() {
        XCTAssertNotNil(CodexUsageParser.parse(line: line(limitID: nil)))
    }

    func test_last_usage_takes_the_newest_valid_line() {
        let older = line(primary: #"{"used_percent":1.0,"window_minutes":10080,"resets_at":null}"#, secondary: nil)
        let newer = line(primary: #"{"used_percent":7.0,"window_minutes":10080,"resets_at":null}"#, secondary: nil)
        let text = [older, newer, line(limitID: "codex_other_model"), #"{"type":"response_item"}"#].joined(separator: "\n")
        XCTAssertEqual(CodexUsageParser.lastUsage(in: text[...])?.windows.first?.usedPercent, 7)
    }

    // MARK: - Modell

    func test_expired_window_reads_as_empty() {
        let now = Date(timeIntervalSince1970: 2_000)
        let usage = CodexUsage(
            windows: [
                .init(usedPercent: 40, windowMinutes: 300, resetsAt: Date(timeIntervalSince1970: 1_000)),
                .init(usedPercent: 21, windowMinutes: 10080, resetsAt: Date(timeIntervalSince1970: 3_000))
            ],
            planType: nil, observedAt: nil
        ).current(at: now)
        XCTAssertEqual(usage.windows.map(\.usedPercent), [0, 21])
        XCTAssertNil(usage.windows[0].resetsAt)
    }

    func test_window_titles() {
        func title(_ m: Int?) -> String { CodexUsage.Window(usedPercent: 0, windowMinutes: m, resetsAt: nil).title }
        XCTAssertEqual(title(300), "5-Hour Session")
        XCTAssertEqual(title(10080), "Weekly Limit")
        XCTAssertEqual(title(2880), "2-Day Limit")
        XCTAssertEqual(title(120), "2-Hour Limit")
        XCTAssertEqual(title(nil), "Usage Limit")
    }

    func test_plan_display_name() {
        func name(_ p: String?) -> String? { CodexUsage(windows: [], planType: p, observedAt: nil).planDisplayName }
        XCTAssertEqual(name("self_serve_business_prolite"), "Business Prolite")
        XCTAssertEqual(name("team"), "Team")
        XCTAssertNil(name(nil))
        XCTAssertNil(name(""))
    }

    // MARK: - Menüleiste

    func test_menu_bar_segment_and_dot() {
        let usage = CodexUsage(
            windows: [.init(usedPercent: 12.4, windowMinutes: 300, resetsAt: nil),
                      .init(usedPercent: 85, windowMinutes: 10080, resetsAt: nil)],
            planType: nil, observedAt: nil
        )
        XCTAssertEqual(MenuBarFormatting.codexSegment(usage), "CX 12% · 85%")
        XCTAssertEqual(MenuBarFormatting.codexDotColor(usage), .orange)
    }

    // MARK: - Reader

    func test_reader_finds_usage_in_newest_session_file_beyond_tail() throws {
        let home = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: home) }
        let day = home.appendingPathComponent("sessions/2026/12/21")
        try FileManager.default.createDirectory(at: day, withIntermediateDirectories: true)

        let old = day.appendingPathComponent("rollout-old.jsonl")
        try line(primary: #"{"used_percent":1.0,"window_minutes":10080,"resets_at":null}"#, secondary: nil)
            .write(to: old, atomically: true, encoding: .utf8)
        try FileManager.default.setAttributes([.modificationDate: Date(timeIntervalSinceNow: -3600)], ofItemAtPath: old.path)

        // Limit-Event vor einem Block, der größer als der gelesene Dateirest ist.
        let filler = String(repeating: #"{"type":"response_item","payload":{"text":"xxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxx"}}"# + "\n", count: CodexUsageReader.tailBytes / 40)
        let newest = day.appendingPathComponent("rollout-new.jsonl")
        try (line(primary: #"{"used_percent":9.0,"window_minutes":10080,"resets_at":null}"#, secondary: nil) + "\n" + filler)
            .write(to: newest, atomically: true, encoding: .utf8)

        let usage = CodexUsageReader(codexHome: home).read()
        XCTAssertEqual(usage?.windows.first?.usedPercent, 9)
    }

    func test_reader_returns_nil_without_codex() {
        let home = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        XCTAssertNil(CodexUsageReader(codexHome: home).read())
    }
}
