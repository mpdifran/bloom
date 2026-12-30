//
//  BiologicalAgeFactorScale.swift
//  CoreHealth
//

import Foundation
import HealthKit

/// How one factor's reading turns into years: the reading that suggests the youngest age, the one that suggests the
/// oldest, and straight lines between the points in the middle.
///
/// `BiologicalAgeCalculator` scores with it and the factor's details screen draws it, so the two can't disagree.
public struct BiologicalAgeFactorScale: Sendable, Equatable {

  public struct Point: Sendable, Equatable {
    public let value: Double
    /// Years the reading suggests on top of the person's actual age. Negative is younger.
    public let ageDelta: Double

    public init(value: Double, ageDelta: Double) {
      self.value = value
      self.ageDelta = ageDelta
    }
  }

  /// Lowest value first. Never fewer than two.
  private let points: [Point]
  private let bounds: ClosedRange<Double>

  /// - parameter bounds: The least and most years the scale may give, whatever the points say.
  public init?(points: [Point], bounds: ClosedRange<Double> = -Double.greatestFiniteMagnitude...Double.greatestFiniteMagnitude) {
    guard points.count >= 2 else { return nil }
    self.points = points.sorted { $0.value < $1.value }
    self.bounds = bounds
  }

  /// A factor scored on its own, whatever the person's age.
  public init?(ageDeltaPoints: [HealthGoalProvider.AgeDeltaDataPoint]) {
    self.init(points: ageDeltaPoints.map { Point(value: $0.value, ageDelta: $0.ageDelta) })
  }

  /// A factor whose reading suggests an age, from 20 to 65.
  public init?(agePoints: [HealthGoalProvider.AgeDataPoint], actualAge: Double) {
    self.init(
      points: agePoints.map { Point(value: $0.value, ageDelta: $0.age - actualAge) },
      bounds: (20 - actualAge)...(65 - actualAge)
    )
  }
}

public extension BiologicalAgeFactorScale {

  /// The years a reading suggests. Past either end it stays at that end's.
  func ageDelta(for value: Double) -> Double {
    clamped(unclampedAgeDelta(for: value))
  }

  /// Every number of years the scale can give, the youngest first.
  var ageDeltaRange: ClosedRange<Double> {
    let ends = [points[0].ageDelta, points[points.count - 1].ageDelta].map(clamped)
    return min(ends[0], ends[1])...max(ends[0], ends[1])
  }

  /// The reading that suggests exactly this many years, or `nil` if none does.
  func value(forAgeDelta years: Double) -> Double? {
    // Years that were multiplied by a weight and divided by it again can land a hair outside an end.
    let nearest = min(ageDeltaRange.upperBound, max(ageDeltaRange.lowerBound, years))
    let ageDelta = abs(nearest - years) < 0.000001 ? nearest : years

    for (lower, upper) in zip(points, points.dropFirst()) {
      let range = min(lower.ageDelta, upper.ageDelta)...max(lower.ageDelta, upper.ageDelta)
      guard range.contains(ageDelta) else { continue }
      guard upper.ageDelta != lower.ageDelta else { return lower.value }

      let ratio = (ageDelta - lower.ageDelta) / (upper.ageDelta - lower.ageDelta)
      return lower.value + ratio * (upper.value - lower.value)
    }
    return nil
  }

  /// The reading that suggests the person's own age, where the factor adds nothing and takes nothing off. `nil` for
  /// someone younger or older than every age the scale can suggest.
  var breakEvenValue: Double? {
    ageDeltaRange.contains(0) ? value(forAgeDelta: 0) : nil
  }

  var isHigherBetter: Bool {
    points[points.count - 1].ageDelta < points[0].ageDelta
  }
}

private extension BiologicalAgeFactorScale {

  func clamped(_ ageDelta: Double) -> Double {
    min(bounds.upperBound, max(bounds.lowerBound, ageDelta))
  }

  func unclampedAgeDelta(for value: Double) -> Double {
    if value <= points[0].value { return points[0].ageDelta }

    for (lower, upper) in zip(points, points.dropFirst()) where value <= upper.value {
      let ratio = (value - lower.value) / (upper.value - lower.value)
      return lower.ageDelta + ratio * (upper.ageDelta - lower.ageDelta)
    }
    return points[points.count - 1].ageDelta
  }
}

// MARK: - Factors

public extension HealthGoalProvider {

  /// The scale a factor's reading is scored on, or `nil` for one scored by category or by rules (blood pressure,
  /// smoking, alcohol), and for VO2 max under 18, where Apple has no levels.
  func biologicalAgeScale(for metric: BiologicalAgeMetric, actualAge: Double) -> BiologicalAgeFactorScale? {
    switch metric {
    case .vo2Max:
      return vo2MaxScale(actualAge: actualAge)
    case .restingHeartRate:
      return BiologicalAgeFactorScale(agePoints: restingHeartRateAgeDataPoints(), actualAge: actualAge)
    case .heartRateRecovery:
      return BiologicalAgeFactorScale(agePoints: heartRateRecoveryAgeDataPoints(), actualAge: actualAge)
    case .heartRateReserve:
      return BiologicalAgeFactorScale(agePoints: heartRateReserveAgeDataPoints(), actualAge: actualAge)
    case .walkingSpeed:
      return BiologicalAgeFactorScale(agePoints: walkingSpeedAgeDataPoints(), actualAge: actualAge)
    case .stairClimbSpeed:
      return BiologicalAgeFactorScale(agePoints: stairClimbSpeedAgeDataPoints(), actualAge: actualAge)
    case .sleepHeartRate:
      return BiologicalAgeFactorScale(agePoints: sleepHeartRateAgeDataPoints(), actualAge: actualAge)
    case .sleepRespiratoryRate:
      return BiologicalAgeFactorScale(agePoints: sleepRespiratoryRateAgeDataPoints(), actualAge: actualAge)
    case .hrvTrend:
      return BiologicalAgeFactorScale(ageDeltaPoints: hrvTrendAgeDeltaDataPoints())
    case .zoneMinutes:
      return BiologicalAgeFactorScale(ageDeltaPoints: zoneMinutesAgeDeltaDataPoints())
    case .activityLevel:
      return BiologicalAgeFactorScale(ageDeltaPoints: activityLevelAgeDeltaDataPoints())
    case .sleepScore:
      return BiologicalAgeFactorScale(ageDeltaPoints: sleepScoreAgeDeltaDataPoints())
    case .sleepDurationVariability:
      return BiologicalAgeFactorScale(ageDeltaPoints: sleepDurationVariabilityAgeDeltaDataPoints())
    case .bedtimeConsistency:
      return BiologicalAgeFactorScale(ageDeltaPoints: bedtimeConsistencyAgeDeltaDataPoints())
    case .bodyFatPercentage:
      return BiologicalAgeFactorScale(ageDeltaPoints: bodyFatPercentageAgeDeltaDataPoints())
    case .bloodPressure, .smoking, .alcohol:
      return nil
    }
  }

  /// The fewest and most years a factor can suggest for someone of this age, before its weight.
  func biologicalAgeDeltaRange(for metric: BiologicalAgeMetric, actualAge: Double) -> ClosedRange<Double>? {
    switch metric {
    case .bloodPressure: 0...bloodPressureAgeDelta(for: .hypertensiveCrisis)
    case .smoking: 0...Self.currentSmokerAgeDelta
    case .alcohol: 0...Self.maxAlcoholAgeDelta
    default: biologicalAgeScale(for: metric, actualAge: actualAge)?.ageDeltaRange
    }
  }

  /// `vo2MaxEquivalentAge` as a scale.
  private func vo2MaxScale(actualAge: Double) -> BiologicalAgeFactorScale? {
    guard let (high, aboveAverage, belowAverage) = Self.cardioFitnessThresholds(
      age: actualAge,
      isFemale: HealthDefaults.shared.getSexKind() == .female
    ) else { return nil }

    return BiologicalAgeFactorScale(
      points: [
        .init(value: high, ageDelta: -Self.maxVO2MaxAgeDelta),
        .init(value: aboveAverage, ageDelta: 0),
        .init(value: belowAverage, ageDelta: Self.maxVO2MaxAgeDelta),
      ],
      bounds: (18 - actualAge)...Self.maxVO2MaxAgeDelta
    )
  }

  // MARK: Smoking

  static let currentSmokerAgeDelta: Double = 8

  /// The years smoking still adds after quitting, which fade as time passes.
  static func formerSmokerAgeDelta(yearsSinceQuit: Double) -> Double {
    6.0 * exp(-yearsSinceQuit / 6.0)
  }

  // MARK: Alcohol

  /// What `alcoholAgeDelta` gives for the heaviest week.
  static let maxAlcoholAgeDelta: Double = 4.8

  /// The years a week of drinking adds, from the drinks had on each of its days.
  static func alcoholAgeDelta(dailyDrinks: [Double], isMale: Bool) -> Double {
    let bingeThreshold = isMale ? 5.0 : 4.0
    let heavyThreshold = isMale ? 10.0 : 8.0

    let weeklyTotal = dailyDrinks.reduce(0, +)
    let bingeDays = dailyDrinks.filter { $0 >= bingeThreshold }.count
    let heavyDays = dailyDrinks.filter { $0 >= heavyThreshold }.count

    // Risk score (0-1)
    let bingeComponent = min(1.0, Double(bingeDays) / 2.0)
    let heavyComponent = min(1.0, Double(heavyDays) / 1.0) * 0.5
    let totalComponent = weeklyTotal > 7 ? min(1.0, (weeklyTotal - 7) / 14) * 0.5 : 0.0

    let risk = min(1.0, max(0.0, 0.6 * bingeComponent + 0.2 * heavyComponent + 0.2 * totalComponent))
    return 6.0 * risk
  }
}
