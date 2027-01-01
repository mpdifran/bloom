//
//  BioAgeDayChange.swift
//  Bloom
//

import Foundation
import CoreHealth

/// How the biological age moved since yesterday, and what moved it.
///
/// Each new age is 70% the day before's and 30% a fresh calculation, which adds up every factor on its own. So what
/// yesterday did through one factor is exactly 30% of the difference it made to the fresh calculation. The rest of the
/// change is earlier days still working their way in, and today so far.
struct BioAgeDayChange: Sendable {

  struct Factor: Identifiable, Sendable {
    var id: BiologicalAgeMetric { metric }

    let metric: BiologicalAgeMetric
    /// The years it added to (positive) or took off (negative) today's age.
    let years: Double
    let cause: Cause
    /// The factor as it stood before yesterday and with yesterday in it. `nil` where there was no data.
    var before: MetricContribution?
    var after: MetricContribution?

    var days: Int { BioAgeDayChange.days(years) }
  }

  enum Cause: Equatable, Sendable {
    /// Something from yesterday, or from last night.
    case yesterday(BioAgeDayReading)
    /// Yesterday doesn't explain it: a day that had been counting is now too long ago.
    case olderDay
    /// There was nothing to go on the day before.
    case startedCounting
    /// There is nothing recent left to go on.
    case stoppedCounting
  }

  let yesterdayAge: Double
  let todayAge: Double
  /// The factors that moved the age by a day or more, the largest first.
  let factors: [Factor]
  /// The factors that count and moved it by less than a day, as they stand with yesterday in them.
  var steady: [MetricContribution] = []

  /// How much of a fresh calculation goes into each new age. `BiologicalAgeCalculator` blends with the same share.
  static let freshShare = 0.3
}

/// What one factor measured yesterday, or last night.
struct BioAgeDayReading: Equatable, Sendable {
  /// In the unit of `MetricContribution.rawValue`, except for the factors about variation, which have the night's own
  /// hours slept or bedtime, HRV, in milliseconds, and heart rate reserve, which has the highest heart rate.
  let value: Double
  /// What `value` is compared with, for a factor whose own reading isn't of the same kind.
  var usual: Double?
  /// What to tell the user in place of `value`.
  var shownValue: Double?
}

extension BioAgeDayChange {

  /// - parameter before: The contributions up to the start of yesterday.
  /// - parameter after: The contributions up to the end of yesterday, last night's sleep included.
  init(
    yesterdayAge: Double,
    todayAge: Double,
    before: [MetricContribution],
    after: [MetricContribution],
    readings: [BiologicalAgeMetric: BioAgeDayReading],
    scale: (BiologicalAgeMetric) -> BiologicalAgeFactorScale?
  ) {
    self.yesterdayAge = yesterdayAge
    self.todayAge = todayAge
    self.factors = BiologicalAgeMetric.allCases
      .compactMap { metric -> Factor? in
        let old = before.first { $0.metric == metric }
        let new = after.first { $0.metric == metric }
        let years = ((new?.weightedDelta ?? 0) - (old?.weightedDelta ?? 0)) * Self.freshShare
        guard Self.days(years) != 0 else { return nil }

        return Factor(
          metric: metric,
          years: years,
          cause: Self.cause(
            of: years,
            metric: metric,
            before: old,
            after: new,
            reading: readings[metric],
            scale: scale(metric)
          ),
          before: old,
          after: new
        )
      }
      .sorted { abs($0.years) > abs($1.years) }

    let moved = factors.map(\.metric)
    self.steady = after.filter { !moved.contains($0.metric) }
  }

  /// The change in days. Negative is younger.
  var days: Int { Self.days(todayAge - yesterdayAge) }

  /// Yesterday's age in years and days.
  var yesterdayComponents: DateComponents { Self.components(days: Self.days(yesterdayAge)) }

  /// Today's age in years and days, exactly `days` from yesterday's. Rounding each by itself could be a day out.
  var todayComponents: DateComponents { Self.components(days: Self.days(yesterdayAge) + days) }

  private static func components(days: Int) -> DateComponents {
    DateComponents(year: days / 365, day: days % 365)
  }

  /// The factors worth a bar of their own.
  var mainFactors: [Factor] { Array(factors.prefix(4)) }

  /// What `mainFactors` leave, so that the bars add up to `days`.
  var remainingDays: Int { days - mainFactors.map(\.days).reduce(0, +) }

  /// What all of `factors` leave: earlier days still working their way in, and today so far.
  var earlierDays: Int { days - factors.map(\.days).reduce(0, +) }

  /// A day's change is a few hundredths of a year, which says more in days.
  static func days(_ years: Double) -> Int {
    Int((years * 365).rounded())
  }
}

private extension BioAgeDayChange {

  static func cause(
    of years: Double,
    metric: BiologicalAgeMetric,
    before: MetricContribution?,
    after: MetricContribution?,
    reading: BioAgeDayReading?,
    scale: BiologicalAgeFactorScale?
  ) -> Cause {
    guard after != nil else { return .stoppedCounting }
    guard let before else {
      // A factor can start out as a penalty: one short workout after a week of none counts for less than no data.
      // Don't put that down to the workout.
      if years < 0, let reading { return .yesterday(reading) }
      return .startedCounting
    }
    guard
      let reading,
      let pushesYounger = pushesYounger(reading, metric: metric, before: before, scale: scale),
      pushesYounger == (years < 0)
    else { return .olderDay }
    return .yesterday(reading)
  }

  /// Which way yesterday's reading pulls the age, whatever the factor did overall. `nil` if it doesn't.
  static func pushesYounger(
    _ reading: BioAgeDayReading,
    metric: BiologicalAgeMetric,
    before: MetricContribution,
    scale: BiologicalAgeFactorScale?
  ) -> Bool? {
    switch metric {
    case .zoneMinutes:
      return reading.value > 0

    case .alcohol:
      return reading.value == 0

    case .vo2Max, .heartRateRecovery, .bodyFatPercentage, .bloodPressure:
      // Scored by the latest reading alone, so a new one is the whole of the change.
      let isYounger = scale.map { $0.ageDelta(for: reading.value) < before.ageDelta }
      return isYounger ?? (reading.value < before.rawValue)

    case .hrvTrend:
      return reading.usual.map { reading.value > $0 }

    case .heartRateReserve:
      // The week's highest heart rate counts. One that isn't the highest changes nothing.
      return reading.usual.flatMap { reading.value > $0 ? true : nil }

    case .sleepDurationVariability, .bedtimeConsistency:
      // A night nearer the usual than most brings the variation down.
      return reading.usual.map { abs(reading.value - $0) < before.rawValue }

    case .smoking:
      return nil

    default:
      guard let scale else { return nil }
      let ageDelta = scale.ageDelta(for: reading.value)
      guard ageDelta != before.ageDelta else {
        return (reading.value > before.rawValue) == scale.isHigherBetter
      }
      return ageDelta < before.ageDelta
    }
  }
}
