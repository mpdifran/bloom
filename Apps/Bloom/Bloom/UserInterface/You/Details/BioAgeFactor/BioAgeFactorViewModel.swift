//
//  BioAgeFactorViewModel.swift
//  Bloom
//

import Foundation
import CoreHealth

/// One factor of the biological age: what it is doing to it now, and what it did before.
@MainActor @Observable
final class BioAgeFactorViewModel {
  let metric: BiologicalAgeMetric
  let result: BiologicalAgeResult

  /// Oldest first.
  private(set) var readings: [BioAgeFactorReading]
  private(set) var isLoading: Bool

  private let loadsFromHealth: Bool
  /// What was loaded for each period, so that going back to one shows it at once.
  @ObservationIgnored private var loaded = [StatTimePeriod: [BioAgeFactorReading]]()

  /// - parameter readings: A history to show as it is, for previews and tests. Otherwise it comes from Health.
  init(metric: BiologicalAgeMetric, result: BiologicalAgeResult, readings: [BioAgeFactorReading]? = nil) {
    self.metric = metric
    self.result = result
    self.readings = readings ?? []
    self.loadsFromHealth = readings == nil
    self.isLoading = readings == nil
  }

  func load(_ period: StatTimePeriod) async {
    guard loadsFromHealth, hasHistory else { return }

    if let readings = loaded[period] {
      self.readings = readings
      isLoading = false
      return
    }

    isLoading = true
    let history = BioAgeFactorHistory(metric: metric, actualAge: result.actualAge)
    let past = await history.readings(for: period)

    // Another period was picked meanwhile, and its load is the one that finishes this.
    guard !Task.isCancelled else { return }
    readings = Self.readings(past, endingWith: contribution, calculatedOn: result.lastCalculated)
    loaded[period] = readings
    isLoading = false
  }
}

extension BioAgeFactorViewModel {

  /// `nil` when the biological age was worked out without this factor.
  var contribution: MetricContribution? {
    result.metricContributions?.first { $0.metric == metric }
  }

  var effect: BioAgeFactorEffect? {
    contribution.map { BioAgeFactorEffect(years: $0.weightedDelta) }
  }

  var scale: BiologicalAgeFactorScale? {
    HealthGoalProvider.shared.biologicalAgeScale(for: metric, actualAge: result.actualAge)
  }

  /// The years this factor can take off or add at most, for someone of the user's age.
  var possibleYears: ClosedRange<Double>? {
    guard let range = HealthGoalProvider.shared.biologicalAgeDeltaRange(for: metric, actualAge: result.actualAge) else {
      return nil
    }
    return (range.lowerBound * metric.weight)...(range.upperBound * metric.weight)
  }

  /// Where the factor comes among all of them by how much it moves the age, whichever way, from 1.
  var rank: Int? {
    guard let contribution, let contributions = result.metricContributions else { return nil }
    return contributions.filter { abs($0.weightedDelta) > abs(contribution.weightedDelta) }.count + 1
  }

  /// Smoking is the one factor with nothing to look back on, unless it is known when the user quit.
  var hasHistory: Bool {
    guard metric == .smoking else { return true }
    let healthDefaults = HealthDefaults.shared
    return healthDefaults.getSmokingStatus() == .former && healthDefaults.getSmokingQuitDate() != nil
  }

  /// How the factor's years changed over the readings shown. Negative is an improvement.
  var change: Double? {
    guard readings.count >= 2, let first = readings.first, let last = readings.last else { return nil }
    return last.years - first.years
  }

  /// Ends the history with the numbers on the rest of the screen: today's was worked out a few hours ago, and doing
  /// it again would give a slightly different one.
  static func readings(
    _ readings: [BioAgeFactorReading],
    endingWith contribution: MetricContribution?,
    calculatedOn date: Date
  ) -> [BioAgeFactorReading] {
    guard let contribution else { return readings }
    let startOfDay = Calendar.current.startOfDay(for: date)
    return readings.filter { $0.date < startOfDay } + [
      BioAgeFactorReading(date: date, rawValue: contribution.rawValue, years: contribution.weightedDelta)
    ]
  }
}

/// A reading on the history chart.
struct BioAgeFactorChartPoint: Identifiable, Equatable {
  var id: Date { reading.date }

  let reading: BioAgeFactorReading
  /// Readings of one segment are joined by a line.
  let segment: Int
  let isAlone: Bool
}

extension BioAgeFactorViewModel {

  /// The readings, with the line broken where there was no data for a while rather than drawn across it.
  func chartPoints(for period: StatTimePeriod) -> [BioAgeFactorChartPoint] {
    let longestGap = Double(BioAgeFactorHistory.daysBetweenReadings(for: period)) * 2.5 * 24 * 3600

    var segments = [[BioAgeFactorReading]]()
    for reading in readings {
      if let previous = segments.last?.last, reading.date.timeIntervalSince(previous.date) <= longestGap {
        segments[segments.count - 1].append(reading)
      } else {
        segments.append([reading])
      }
    }
    return segments.enumerated().flatMap { index, segment in
      segment.map { BioAgeFactorChartPoint(reading: $0, segment: index, isAlone: segment.count == 1) }
    }
  }
}

/// Which way a factor moves the biological age. Under a tenth of a year is neither, as in the list of factors.
enum BioAgeFactorEffect: Equatable {
  case younger
  case older
  case neutral

  init(years: Double) {
    if years < -0.1 {
      self = .younger
    } else if years > 0.1 {
      self = .older
    } else {
      self = .neutral
    }
  }
}
