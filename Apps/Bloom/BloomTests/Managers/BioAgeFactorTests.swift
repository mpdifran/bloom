//
//  BioAgeFactorTests.swift
//  BloomTests
//

import Foundation
import Testing
@testable import Bloom
@testable import CoreHealth

@Suite("Bio Age Factor Scale")
struct BiologicalAgeFactorScaleTests {

  private let provider = HealthGoalProvider.shared

  @Test("Straight lines between the points, flat past the ends")
  func interpolates() throws {
    let scale = try #require(BiologicalAgeFactorScale(points: [
      .init(value: 75, ageDelta: 0),
      .init(value: 0, ageDelta: 5),
      .init(value: 150, ageDelta: -5),
    ]))
    #expect(scale.ageDelta(for: 37.5) == 2.5)
    #expect(scale.ageDelta(for: 75) == 0)
    #expect(scale.ageDelta(for: 1000) == -5)
    #expect(scale.ageDelta(for: -10) == 5)
    #expect(scale.ageDeltaRange == -5...5)
    #expect(scale.breakEvenValue == 75)
    #expect(scale.isHigherBetter)
  }

  @Test("An age from 20 to 65, whatever the points say")
  func clampsAges() throws {
    let scale = try #require(BiologicalAgeFactorScale(
      agePoints: [.init(value: 60, age: 18), .init(value: 70, age: 25), .init(value: 90, age: 75)],
      actualAge: 40
    ))
    #expect(scale.ageDelta(for: 50) == -20)
    #expect(scale.ageDelta(for: 100) == 25)
    #expect(!scale.isHigherBetter)
  }

  @Test("No reading breaks even for someone older than every age on the scale")
  func noBreakEven() throws {
    let scale = try #require(BiologicalAgeFactorScale(
      agePoints: [.init(value: 60, age: 20), .init(value: 90, age: 80)],
      actualAge: 70
    ))
    #expect(scale.breakEvenValue == nil)
  }

  @Test("Scores VO2 max as vo2MaxEquivalentAge does", arguments: [18.0, 24, 38, 61, 85])
  func matchesVO2Max(age: Double) throws {
    let scale = try #require(provider.biologicalAgeScale(for: .vo2Max, actualAge: age))
    for vo2Max in stride(from: 10.0, through: 70, by: 0.5) {
      let equivalentAge = try #require(provider.vo2MaxEquivalentAge(for: vo2Max, actualAge: age))
      #expect(abs(scale.ageDelta(for: vo2Max) - (equivalentAge - age)) < 0.0001)
    }
  }

  @Test("Each end of a scale is a reading that gives those years", arguments: BiologicalAgeMetric.allCases)
  func endsHaveReadings(metric: BiologicalAgeMetric) throws {
    let range = try #require(provider.biologicalAgeDeltaRange(for: metric, actualAge: 38))
    #expect(range.lowerBound <= 0 && range.upperBound > 0)

    guard let scale = provider.biologicalAgeScale(for: metric, actualAge: 38) else { return }
    for end in [range.lowerBound, 0, range.upperBound] {
      let value = try #require(scale.value(forAgeDelta: end))
      #expect(abs(scale.ageDelta(for: value) - end) < 0.0001)
      #expect(scale.value(forAgeDelta: end * metric.weight / metric.weight) != nil)
    }
  }

  @Test("A light week of drinking adds nothing, and the heaviest adds the most")
  func alcohol() {
    #expect(HealthGoalProvider.alcoholAgeDelta(dailyDrinks: [1, 0, 2, 0, 1, 2, 1], isMale: false) == 0)
    let heaviest = HealthGoalProvider.alcoholAgeDelta(dailyDrinks: Array(repeating: 12, count: 7), isMale: true)
    #expect(abs(heaviest - HealthGoalProvider.maxAlcoholAgeDelta) < 0.0001)
  }
}

@Suite("Bio Age Factor History")
struct BioAgeFactorHistoryTests {

  private let now = Date(timeIntervalSince1970: 1_790_000_000)

  private func sample(daysAgo: Double, _ value: Double) -> BioAgeFactorSample {
    BioAgeFactorSample(date: now.addingTimeInterval(-daysAgo * 24 * 3600), value: value)
  }

  @Test("Oldest first, evenly spaced, ending now", arguments: [
    (StatTimePeriod.oneMonth, 31), (.threeMonths, 31), (.sixMonths, 27), (.oneYear, 53)
  ])
  func dates(period: StatTimePeriod, count: Int) {
    let dates = BioAgeFactorHistory.dates(for: period, now: now)
    #expect(dates.count == count)
    #expect(dates.last == now)
    #expect(dates == dates.sorted())
  }

  @Test("A window has only the days before its date")
  func trailing() {
    let samples = [sample(daysAgo: 20, 90), sample(daysAgo: 9, 60), sample(daysAgo: 6, 50), sample(daysAgo: 1, 40)]
    let weekAgo = now.addingTimeInterval(-5 * 24 * 3600)

    #expect(samples.trailing(days: 7, from: now).mean == 45)
    #expect(samples.trailing(days: 7, from: weekAgo).mean == 55)
    #expect(samples.trailing(days: 30, from: now).latest == 40)
    #expect(samples.trailing(days: 30, from: now).earliest == 90)
    #expect(samples.trailing(days: 7, from: now.addingTimeInterval(-60 * 24 * 3600)).mean == nil)
  }

  @Test("Variation needs three nights")
  func spread() {
    #expect([sample(daysAgo: 1, 7), sample(daysAgo: 2, 8)].spread == nil)
    #expect([sample(daysAgo: 1, 7), sample(daysAgo: 2, 7), sample(daysAgo: 3, 7)].spread == 0)
  }

  @Test("A bedtime past midnight comes after one before it")
  func bedtime() throws {
    let calendar = Calendar.current
    let late = try #require(calendar.date(from: DateComponents(year: 2026, month: 6, day: 2, hour: 0, minute: 30)))
    let early = try #require(calendar.date(from: DateComponents(year: 2026, month: 6, day: 1, hour: 23, minute: 30)))
    #expect(BioAgeFactorHistory.bedtimeMinutes(late) - BioAgeFactorHistory.bedtimeMinutes(early) == 60)
  }
}

@MainActor
@Suite("Bio Age Factor Details")
struct BioAgeFactorViewModelTests {

  private let now = Date(timeIntervalSince1970: 1_790_000_000)

  private func reading(daysAgo: Double, years: Double = 0.5) -> BioAgeFactorReading {
    BioAgeFactorReading(date: now.addingTimeInterval(-daysAgo * 24 * 3600), rawValue: 70, years: years)
  }

  private func viewModel(
    _ metric: BiologicalAgeMetric,
    readings: [BioAgeFactorReading] = []
  ) -> BioAgeFactorViewModel {
    let contributions = [(BiologicalAgeMetric.vo2Max, -1.2), (.restingHeartRate, 0.4), (.alcohol, 0.05)].map {
      MetricContribution(metric: $0, rawValue: 1, equivalentAge: nil, ageDelta: $1 / $0.weight, weight: $0.weight, weightedDelta: $1)
    }
    let result = BiologicalAgeResult(biologicalAge: 37, actualAge: 38, lastCalculated: now, metricContributions: contributions)
    return BioAgeFactorViewModel(metric: metric, result: result, readings: readings)
  }

  @Test("Ranks by size of effect, whichever way")
  func rank() {
    #expect(viewModel(.vo2Max).rank == 1)
    #expect(viewModel(.restingHeartRate).rank == 2)
    #expect(viewModel(.sleepScore).rank == nil)
  }

  @Test("Says which way a factor goes as the list of factors does")
  func effect() {
    #expect(viewModel(.vo2Max).effect == .younger)
    #expect(viewModel(.restingHeartRate).effect == .older)
    #expect(viewModel(.alcohol).effect == .neutral)
    #expect(viewModel(.sleepScore).effect == nil)
  }

  @Test("The history ends with the number on the rest of the screen")
  func endsWithContribution() {
    let model = viewModel(.vo2Max)
    let readings = BioAgeFactorViewModel.readings(
      [reading(daysAgo: 7), reading(daysAgo: 0)],
      endingWith: model.contribution,
      calculatedOn: now
    )
    #expect(readings.map(\.years) == [0.5, -1.2])
  }

  @Test("The line breaks where there was no data for a while")
  func breaksLine() {
    let model = viewModel(.vo2Max, readings: [reading(daysAgo: 20), reading(daysAgo: 6), reading(daysAgo: 5), reading(daysAgo: 4)])
    let points = model.chartPoints(for: .oneMonth)
    #expect(points.map(\.segment) == [0, 1, 1, 1])
    #expect(points.map(\.isAlone) == [true, false, false, false])
  }

  @Test("The scale runs from the oldest on the left to the youngest on the right")
  func scalePosition() {
    #expect(BioAgeFactorScaleView.position(of: 2, in: -1...1) == 0)
    #expect(BioAgeFactorScaleView.position(of: 0, in: -1...1) == 0.5)
    #expect(BioAgeFactorScaleView.position(of: -1, in: -1...1) == 1)
  }
}
