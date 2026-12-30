//
//  BioAgeFactorViewModel+Preview.swift
//  Bloom
//

import Foundation
import CoreHealth

extension BioAgeFactorViewModel {

  /// A 38 year old with most factors measured, and three months of readings for the one shown.
  static func preview(_ metric: BiologicalAgeMetric) -> BioAgeFactorViewModel {
    let age = 38.0
    let measured: [(BiologicalAgeMetric, rawValue: Double, ageDelta: Double)] = [
      (.vo2Max, 40.3, -7.1),
      (.restingHeartRate, 79, 5),
      (.heartRateRecovery, 28, -14),
      (.hrvTrend, 3.2, -1.6),
      (.heartRateReserve, 112, -4.3),
      (.zoneMinutes, 168, -5.6),
      (.activityLevel, 1.48, -1.5),
      (.walkingSpeed, 1.31, -4.3),
      (.sleepScore, 82, -3),
      (.sleepDurationVariability, 1.3, 1.5),
      (.bedtimeConsistency, 41, 1.8),
      (.sleepHeartRate, 66, -7),
      (.bodyFatPercentage, 0.21, 1.1),
      (.bloodPressure, 128, 2.5),
      (.smoking, 0, 0),
      (.alcohol, 3, 0),
    ]
    let result = BiologicalAgeResult(
      biologicalAge: 35.6,
      actualAge: age,
      lastCalculated: .now,
      metricContributions: measured.map { metric, rawValue, ageDelta in
        MetricContribution(
          metric: metric,
          rawValue: rawValue,
          equivalentAge: nil,
          ageDelta: ageDelta,
          weight: metric.weight,
          weightedDelta: ageDelta * metric.weight
        )
      }
    )

    let current = measured.first { $0.0 == metric }
    let dates = BioAgeFactorHistory.dates(for: .threeMonths, now: .now)
    let readings: [BioAgeFactorReading] = current.map { current in
      dates.enumerated().map { index, date in
        // Drifts toward today's reading, with a wobble.
        let remaining = Double(dates.count - 1 - index) / Double(dates.count)
        let factor = 1 - 0.12 * remaining + 0.015 * sin(Double(index)) * (remaining > 0 ? 1 : 0)
        let rawValue = current.rawValue * factor
        let ageDelta = HealthGoalProvider.shared.biologicalAgeScale(for: metric, actualAge: age)?.ageDelta(for: rawValue)
        return BioAgeFactorReading(date: date, rawValue: rawValue, years: (ageDelta ?? current.ageDelta) * metric.weight)
      }
    } ?? []

    return BioAgeFactorViewModel(metric: metric, result: result, readings: readings)
  }
}
