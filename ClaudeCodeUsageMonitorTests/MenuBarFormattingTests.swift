import SwiftUI
import XCTest
@testable import ClaudeCodeUsageMonitor

final class MenuBarFormattingTests: XCTestCase {

    private func limits(fiveHour: Double = 10, sevenDay: Double = 40, fable: Double? = nil) -> UsageLimits {
        var limits = UsageLimits(
            fiveHour: .init(utilization: fiveHour, resetsAt: nil),
            sevenDay: .init(utilization: sevenDay, resetsAt: nil),
            sevenDayOpus: nil
        )
        if let fable {
            limits.weeklyShares = [
                .init(key: "fable", displayName: "Fable", limitUtilization: fable,
                      usedPercentOfWeekly: fable / 2, allowancePercentOfWeekly: 50)
            ]
        }
        return limits
    }

    private func dot(_ limits: UsageLimits) -> Color {
        MenuBarFormatting.dotColor(limits: limits, state: .loaded(limits), showOpus: true)
    }

    func test_dot_green_when_fable_below_warning() {
        XCTAssertEqual(dot(limits(fable: 79)), .green)
    }

    func test_dot_orange_when_only_fable_limit_is_high() {
        XCTAssertEqual(dot(limits(fable: 85)), .orange)
    }

    func test_dot_red_when_only_fable_limit_is_critical() {
        XCTAssertEqual(dot(limits(fable: 100)), .red)
    }

    func test_dot_keeps_higher_overall_value_over_low_fable() {
        XCTAssertEqual(dot(limits(sevenDay: 96, fable: 4)), .red)
    }
}
