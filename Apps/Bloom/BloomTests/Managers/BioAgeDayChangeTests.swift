//
//  BioAgeDayChangeTests.swift
//  BloomTests
//

import BloomFoundation
import BloomUI
import Foundation
import Testing
@testable import Bloom
@testable import CoreHealth

@Suite("Bio Age Day Change")
struct BioAgeDayChangeTests {

  private func contribution(_ metric: BiologicalAgeMetric, _ rawValue: Double, ageDelta: Double? = nil) -> MetricContribution {
    let ageDelta = ageDelta ?? scale(metric)?.ageDelta(for: rawValue) ?? 0
    return MetricContribution(
      metric: metric,
      rawValue: rawValue,
      equivalentAge: nil,
      ageDelta: ageDelta,
      weight: metric.weight,
      weightedDelta: ageDelta * metric.weight
    )
  }

  private func scale(_ metric: BiologicalAgeMetric) -> BiologicalAgeFactorScale? {
    HealthGoalProvider.shared.biologicalAgeScale(for: metric, actualAge: 38)
  }

  private func change(
    from yesterdayAge: Double = 36,
    to todayAge: Double = 36,
    before: [MetricContribution],
    after: [MetricContribution],
    readings: [BiologicalAgeMetric: BioAgeDayReading] = [:]
  ) -> BioAgeDayChange {
    BioAgeDayChange(
      yesterdayAge: yesterdayAge,
      todayAge: todayAge,
      before: before,
      after: after,
      readings: readings,
      scale: scale
    )
  }

  // MARK: Amounts

  @Test("A factor's effect is the blended share of the difference it made")
  func factorYears() throws {
    let change = change(
      before: [contribution(.zoneMinutes, 75)],
      after: [contribution(.zoneMinutes, 150)],
      readings: [.zoneMinutes: .init(value: 75)]
    )
    let factor = try #require(change.factors.first)
    #expect(abs(factor.years - -5 * BiologicalAgeMetric.zoneMinutes.weight * 0.3) < 0.000001)
    #expect(factor.cause == .yesterday(.init(value: 75)))
  }

  @Test("The factors are the whole change when the age had settled and nothing else moved")
  func addsUp() {
    let before = [contribution(.zoneMinutes, 75), contribution(.sleepScore, 70), contribution(.restingHeartRate, 62)]
    let after = [contribution(.zoneMinutes, 130), contribution(.sleepScore, 66), contribution(.restingHeartRate, 60)]
    let settled = 38 + before.map(\.weightedDelta).reduce(0, +)
    let fresh = 38 + after.map(\.weightedDelta).reduce(0, +)
    let change = change(from: settled, to: settled * 0.7 + fresh * 0.3, before: before, after: after)

    let sum = change.factors.map(\.years).reduce(0, +)
    #expect(abs(sum - (change.todayAge - change.yesterdayAge)) < 0.000001)
  }

  @Test("The lines on the card add up to the headline, with no more than three factors")
  func linesAddUp() {
    let change = change(
      from: 36,
      to: 35.9,
      before: [contribution(.zoneMinutes, 75), contribution(.sleepScore, 70), contribution(.activityLevel, 1.3), contribution(.hrvTrend, 0)],
      after: [contribution(.zoneMinutes, 140), contribution(.sleepScore, 82), contribution(.activityLevel, 1.5), contribution(.hrvTrend, 8)]
    )
    #expect(change.factors.count == 4)
    #expect(change.mainFactors.count == 3)
    #expect(change.days == -37)
    #expect(change.mainFactors.map(\.days).reduce(0, +) + change.remainingDays == change.days)
    #expect(change.factors.map { abs($0.years) } == change.factors.map { abs($0.years) }.sorted(by: >))
  }

  @Test("A factor that moved the age by less than a day is left out")
  func leavesOutSmallChanges() {
    let change = change(before: [contribution(.sleepScore, 80)], after: [contribution(.sleepScore, 80.05)])
    #expect(change.factors.isEmpty)
  }

  // MARK: Causes

  private func cause(
    _ metric: BiologicalAgeMetric,
    from before: Double?,
    to after: Double?,
    reading: BioAgeDayReading?
  ) -> BioAgeDayChange.Cause? {
    change(
      before: before.map { [contribution(metric, $0)] } ?? [],
      after: after.map { [contribution(metric, $0)] } ?? [],
      readings: reading.map { [metric: $0] } ?? [:]
    ).factors.first?.cause
  }

  @Test("A workout isn't blamed when an older, longer one drops out of the week")
  func olderWorkout() {
    #expect(cause(.zoneMinutes, from: 150, to: 110, reading: .init(value: 20)) == .olderDay)
    #expect(cause(.zoneMinutes, from: 150, to: 110, reading: .init(value: 0)) == .yesterday(.init(value: 0)))
  }

  @Test("A good night isn't blamed when a better one drops out of the week")
  func olderNight() {
    #expect(cause(.sleepScore, from: 78, to: 74, reading: .init(value: 85)) == .olderDay)
    #expect(cause(.sleepScore, from: 78, to: 74, reading: .init(value: 55)) == .yesterday(.init(value: 55)))
  }

  @Test("A lower heart rate explains getting younger, not older")
  func lowerIsBetter() {
    let low = BioAgeDayReading(value: 55)
    #expect(cause(.restingHeartRate, from: 64, to: 62, reading: low) == .yesterday(low))
    #expect(cause(.restingHeartRate, from: 64, to: 66, reading: low) == .olderDay)
  }

  @Test("A bedtime far from the usual explains more variation")
  func bedtime() {
    let late = BioAgeDayReading(value: 25 * 60, usual: 23 * 60)
    #expect(cause(.bedtimeConsistency, from: 30, to: 55, reading: late) == .yesterday(late))
    #expect(cause(.bedtimeConsistency, from: 55, to: 30, reading: late) == .olderDay)
  }

  @Test("A factor that had no data isn't put down to yesterday when it starts out as a penalty")
  func startsAndStops() {
    let workout = BioAgeDayReading(value: 15)
    #expect(cause(.zoneMinutes, from: nil, to: 15, reading: workout) == .startedCounting)
    #expect(cause(.zoneMinutes, from: nil, to: 200, reading: .init(value: 200)) == .yesterday(.init(value: 200)))
    #expect(cause(.zoneMinutes, from: 150, to: nil, reading: nil) == .stoppedCounting)
  }

  // MARK: Yesterday

  private let calendar = Calendar.current

  private func date(_ day: Int, _ hour: Int, _ minute: Int = 0) throws -> Date {
    try #require(calendar.date(from: DateComponents(year: 2026, month: 6, day: day, hour: hour, minute: minute)))
  }

  @Test("Yesterday runs from waking up to waking up, whatever naps there were")
  func wakeToWake() throws {
    let yesterday = try #require(BioAgeYesterday(
      sleeps: [
        DateRange(try date(8, 23), try date(9, 7)),
        DateRange(try date(9, 14), try date(9, 15)),
        DateRange(try date(9, 23, 30), try date(10, 6, 45)),
      ],
      now: try date(10, 12)
    ))
    #expect(yesterday.start == (try date(9, 7)))
    #expect(yesterday.end == (try date(10, 6, 45)))
    #expect(calendar.isDate(yesterday.day, inSameDayAs: try date(9, 12)))
    #expect(calendar.isDate(yesterday.dayBefore, inSameDayAs: try date(8, 12)))
  }

  @Test("A night that is missing takes the other's time, and the day never ends in the future")
  func missingNights() throws {
    let wokeYesterday = DateRange(try date(8, 23), try date(9, 7))
    let noon = try #require(BioAgeYesterday(sleeps: [wokeYesterday], now: try date(10, 12)))
    #expect(noon.end == (try date(10, 7)))

    let stillUp = try #require(BioAgeYesterday(sleeps: [wokeYesterday], now: try date(10, 0, 30)))
    #expect(stillUp.end == (try date(10, 0, 30)))

    let untracked = try #require(BioAgeYesterday(sleeps: [], now: try date(10, 12)))
    #expect(untracked.start == (try date(9, 4)))
    #expect(untracked.end == (try date(10, 4)))
  }

  // MARK: Section

  @Test("Someone who arranged Today before the section existed gets it, in its place")
  func addsSectionToSavedSettings() {
    var settings = TodaySettings()
    settings.morningConfiguration = .init(
      enabledSections: [.goals, .sleepDetails],
      sectionOrder: TodaySection.allCases.filter { $0 != .biologicalAge }
    )
    let morning = settings.configuration(for: .morning)
    #expect(morning.enabledSections == [.goals, .sleepDetails, .biologicalAge])
    #expect(morning.sectionOrder.firstIndex(of: .biologicalAge) == 2)
    #expect(Set(morning.sectionOrder) == Set(TodaySection.allCases))
  }
}
