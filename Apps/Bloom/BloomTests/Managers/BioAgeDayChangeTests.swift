//
//  BioAgeDayChangeTests.swift
//  BloomTests
//

import BloomFoundation
import BloomUI
import DataContainer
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

  @Test("The bars on the chart add up to the headline, with no more than four factors")
  func linesAddUp() {
    let change = change(
      from: 36,
      to: 35.9,
      before: [contribution(.zoneMinutes, 75), contribution(.sleepScore, 70), contribution(.activityLevel, 1.3), contribution(.hrvTrend, 0), contribution(.restingHeartRate, 62, ageDelta: 2)],
      after: [contribution(.zoneMinutes, 140), contribution(.sleepScore, 82), contribution(.activityLevel, 1.5), contribution(.hrvTrend, 8), contribution(.restingHeartRate, 59, ageDelta: 1)]
    )
    #expect(change.factors.count == 5)
    #expect(change.mainFactors.count == 4)
    #expect(change.days == -37)
    #expect(change.mainFactors.map(\.days).reduce(0, +) + change.remainingDays == change.days)
    #expect(change.factors.map { abs($0.years) } == change.factors.map { abs($0.years) }.sorted(by: >))
  }

  @Test("The two ages are as many days apart as the headline says", arguments: [35.591, 35.64, 36.004, 35.999])
  func agesInDays(todayAge: Double) throws {
    let change = change(from: 35.9986, to: todayAge, before: [], after: [])
    let today = change.todayComponents
    let yesterday = change.yesterdayComponents
    let years = try #require(today.year) - #require(yesterday.year)
    let days = try #require(today.day) - #require(yesterday.day)
    let apart: Int = years * 365 + days
    #expect(apart == change.days)
    #expect(yesterday.year == 35)
    #expect(yesterday.day == 364)
  }

  @Test("A factor that moved the age by less than a day is left out")
  func leavesOutSmallChanges() {
    let change = change(before: [contribution(.sleepScore, 80)], after: [contribution(.sleepScore, 80.05)])
    #expect(change.factors.isEmpty)
  }

  @Test("Every factor that counts is in the breakdown, and the breakdown adds up")
  func breakdown() {
    let change = change(
      from: 36,
      to: 35.9,
      before: [contribution(.zoneMinutes, 75), contribution(.sleepScore, 80), contribution(.alcohol, 2)],
      after: [contribution(.zoneMinutes, 140), contribution(.sleepScore, 80), contribution(.alcohol, 2)]
    )
    #expect(change.factors.map(\.metric) == [.zoneMinutes])
    #expect(change.steady.map(\.metric) == [.sleepScore, .alcohol])
    #expect(change.factors.map(\.days).reduce(0, +) + change.earlierDays == change.days)
  }

  // MARK: Chart

  @Test("Each bar starts where the one before it ended, and the last ends on today")
  func bars() throws {
    let size = CGSize(width: 300, height: 128)
    let plot = BioAgeDiffPlot(steps: [-11, -6, 5], size: size, endWidth: 56)
    #expect(plot.bars.count == 3)
    #expect(plot.bars[0].startY == plot.y(0))
    #expect(abs(plot.bars[0].endY - plot.bars[1].startY) < 0.001)
    #expect(abs(plot.bars[1].endY - plot.bars[2].startY) < 0.001)
    #expect(abs(plot.bars[2].endY - plot.y(-12)) < 0.001)
    #expect(plot.bars[0].endY > plot.bars[0].startY)
    for bar in plot.bars {
      #expect((21.9...106.1).contains(bar.endY))
    }
  }

  // MARK: Summary

  @Test("Without Bud, the card tells of the largest thing yesterday did, not of an older day")
  func mainComment() {
    let change = change(
      before: [contribution(.zoneMinutes, 150), contribution(.sleepScore, 78)],
      after: [contribution(.zoneMinutes, 60), contribution(.sleepScore, 82)],
      readings: [.zoneMinutes: .init(value: 20), .sleepScore: .init(value: 90)]
    )
    #expect(change.factors.first?.metric == .zoneMinutes)
    #expect(change.mainComment == change.factors.last?.comment)
    #expect(BioAgeDayChange.previewUnchanged.mainComment != nil)
  }

  @Test("A report saved before there was a summary still loads")
  func savedReport() throws {
    let report = TodayContentDTO(
      day: .now, timestamp: .now, summary: "", budState: "", todaysAdvice: "", sleepDetails: nil,
      tonightsSleepRecommendations: "", insights: [], biologicalAgeSummary: "Good sleep."
    )
    var json = try #require(JSONSerialization.jsonObject(with: JSONEncoder().encode(report)) as? [String: Any])
    #expect(json.removeValue(forKey: "biologicalAgeSummary") as? String == "Good sleep.")
    let old = try JSONDecoder().decode(TodayContentDTO.self, from: JSONSerialization.data(withJSONObject: json))
    #expect(old.biologicalAgeSummary == nil)
  }

  // MARK: Bud's report

  @Test("Bud is told the card's numbers, and not to credit yesterday for an older day")
  func report() throws {
    let change = change(
      from: 36,
      to: 35.95,
      before: [contribution(.zoneMinutes, 150), contribution(.sleepScore, 70)],
      after: [contribution(.zoneMinutes, 110), contribution(.sleepScore, 82)],
      readings: [.zoneMinutes: .init(value: 20), .sleepScore: .init(value: 90)]
    )
    let report = try #require(change.report { _ in true })
    #expect(report.overallChange == "-18 days")
    #expect(report.currentBioAge == 35.95)

    let zones = try #require(report.changedMetrics.first { $0.metric == BiologicalAgeMetric.zoneMinutes.rawValue })
    let factor = try #require(change.factors.first { $0.metric == .zoneMinutes })
    #expect(zones.improvement == "+\(factor.days) days")
    #expect(zones.previousValue == "150 min")
    #expect(zones.reason?.contains("not something from yesterday") == true)

    let sleep = try #require(report.changedMetrics.first { $0.metric == BiologicalAgeMetric.sleepScore.rawValue })
    #expect(sleep.reason == "yesterday or last night")
  }

  @Test("Bud isn't told of a factor the user keeps private")
  func reportPrivacy() throws {
    let change = change(
      before: [contribution(.zoneMinutes, 75), contribution(.sleepScore, 70)],
      after: [contribution(.zoneMinutes, 150), contribution(.sleepScore, 82)]
    )
    let report = try #require(change.report { $0 != .sleepScore })
    #expect(report.changedMetrics.map(\.metric) == [BiologicalAgeMetric.zoneMinutes.rawValue])
    #expect(change.report { _ in false } == nil)
  }

  // MARK: Section access

  @Test("The section is part of Bloom Plus")
  func bloomPlus() {
    #expect(TodaySection.biologicalAge.requiresBloomPlus)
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

  @Test("The section comes right after Today's Advice", arguments: [TimeMode.morning, .afternoon])
  func defaultPlace(mode: TimeMode) {
    let configuration = TodaySettings().configuration(for: mode)
    #expect(configuration.enabledSections.contains(.biologicalAge))
    #expect(Array(configuration.sectionOrder.prefix(2)) == [.todaysAdvice, .biologicalAge])
  }

  @Test("Someone who arranged Today before the section existed gets it after Today's Advice, wherever they put that")
  func addsSectionToSavedSettings() {
    let arranged: [TodaySection] = [.insights, .goals, .todaysAdvice, .sleepDetails]
    let others = TodaySection.allCases.filter { $0 != .biologicalAge && !arranged.contains($0) }
    var settings = TodaySettings()
    settings.morningConfiguration = .init(
      enabledSections: [.goals, .sleepDetails],
      sectionOrder: arranged + others
    )
    let morning = settings.configuration(for: .morning)
    #expect(morning.enabledSections == [.goals, .sleepDetails, .biologicalAge])
    #expect(morning.sectionOrder == [.insights, .goals, .todaysAdvice, .biologicalAge, .sleepDetails] + others)
  }
}
