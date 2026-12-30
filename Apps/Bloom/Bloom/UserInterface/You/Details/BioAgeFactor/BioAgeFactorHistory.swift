//
//  BioAgeFactorHistory.swift
//  Bloom
//

import Foundation
import BloomFoundation
import CoreHealth
import HealthKit

/// What one factor read, and did to the biological age, on one day.
struct BioAgeFactorReading: Identifiable, Equatable, Sendable {
  var id: Date { date }

  let date: Date
  /// In the unit of `MetricContribution.rawValue`.
  let rawValue: Double
  /// The years added to (positive) or taken off (negative) the biological age, after the factor's weight.
  let years: Double
}

/// A value measured at a moment.
struct BioAgeFactorSample: Equatable, Sendable {
  let date: Date
  let value: Double
}

extension Array where Element == BioAgeFactorSample {

  /// The samples from the days leading up to a date.
  func trailing(days: Int, from date: Date) -> [BioAgeFactorSample] {
    let range = DateRange.trailingDays(from: date, numberOfDays: days)
    return filter { $0.date >= range.start && $0.date <= range.end }
  }

  var mean: Double? {
    guard isNotEmpty else { return nil }
    return map(\.value).reduce(0, +) / Double(count)
  }

  /// Population standard deviation. Needs three samples, as `BiologicalAgeCalculator` does.
  var spread: Double? {
    guard count >= 3, let mean else { return nil }
    return sqrt(map { pow($0.value - mean, 2) }.reduce(0, +) / Double(count))
  }

  var latest: Double? {
    self.max { $0.date < $1.date }?.value
  }

  var earliest: Double? {
    self.min { $0.date < $1.date }?.value
  }
}

/// Works out what a factor did to the biological age in the past.
///
/// Only the age itself is recorded each day, not what each factor put into it, so the past is worked out again from
/// Health: the same windows as `BiologicalAgeCalculator`, scored the way they are scored today. That gives a history
/// from the first day there is Health data, and one that a change to the scoring doesn't put a step in.
///
/// Each factor's data is fetched once for the whole period and the windows are cut from it, rather than querying
/// Health for every point.
struct BioAgeFactorHistory: Sendable {
  let metric: BiologicalAgeMetric
  /// The user's age today.
  let actualAge: Double

  private let fetcher = HealthStoreFetcher.shared
  private let goalProvider = HealthGoalProvider.shared
  private let healthDefaults = HealthDefaults.shared

  init(metric: BiologicalAgeMetric, actualAge: Double) {
    self.metric = metric
    self.actualAge = actualAge
  }

  func readings(for period: StatTimePeriod, now: Date = .now) async -> [BioAgeFactorReading] {
    let dates = Self.dates(for: period, now: now)
    guard let first = dates.first, let score = await scorer(from: first, to: now) else { return [] }

    return dates.compactMap { date in
      guard let (rawValue, ageDelta) = score(date) else { return nil }
      return BioAgeFactorReading(date: date, rawValue: rawValue, years: ageDelta * metric.weight)
    }
  }
}

// MARK: - Dates

extension BioAgeFactorHistory {

  /// The days to work the factor out for, oldest first, ending with today. A longer period has them further apart:
  /// each reading already covers a week or more.
  static func dates(for period: StatTimePeriod, now: Date, calendar: Calendar = .current) -> [Date] {
    let step = daysBetweenReadings(for: period)
    let days = switch period {
    case .oneDay, .sevenDays: 7
    case .oneMonth: 30
    case .threeMonths: 90
    case .sixMonths: 182
    case .oneYear: 364
    }

    // To the end of each past day, so that its own data counts whatever the time is now.
    let past = stride(from: days, to: 0, by: -step).compactMap { daysAgo in
      calendar.date(byAdding: .day, value: -daysAgo, to: now).map { calendar.endOfDay(for: $0) }
    }
    return past + [now]
  }

  static func daysBetweenReadings(for period: StatTimePeriod) -> Int {
    switch period {
    case .oneDay, .sevenDays, .oneMonth: 1
    case .threeMonths: 3
    case .sixMonths, .oneYear: 7
    }
  }

  func age(on date: Date, now: Date = .now) -> Double {
    actualAge - now.timeIntervalSince(date) / (365.25 * 24 * 3600)
  }
}

// MARK: - Scoring

private extension BioAgeFactorHistory {

  /// The reading on a date and the years it suggests before the weight, or `nil` with no data to go on.
  typealias Scorer = (Date) -> (rawValue: Double, ageDelta: Double)?

  func scorer(from start: Date, to end: Date) async -> Scorer? {
    switch metric {
    case .bloodPressure:
      let range = lookback(days: 30, from: start, to: end)
      let systolic = await fetchSamples(.bloodPressureSystolic, unit: .millimeterOfMercury(), range: range)
      let diastolic = await fetchSamples(.bloodPressureDiastolic, unit: .millimeterOfMercury(), range: range)
      return { date in
        guard
          let latestSystolic = systolic.trailing(days: 30, from: date).latest,
          let latestDiastolic = diastolic.trailing(days: 30, from: date).latest
        else { return nil }
        let category = goalProvider.bloodPressureCategory(systolic: latestSystolic, diastolic: latestDiastolic)
        return (latestSystolic, goalProvider.bloodPressureAgeDelta(for: category))
      }

    case .alcohol:
      let drinks = await fetchDailyTotals(.numberOfAlcoholicBeverages, unit: .count(), range: lookback(days: 7, from: start, to: end))
      let isMale = healthDefaults.getSexKind() == .male
      // Every day comes back, as zero where nothing was logged. Before the first drink ever logged that means
      // nothing was being tracked, not that nothing was drunk.
      guard let firstLogged = drinks.first(where: { $0.value > 0 })?.date else { return nil }
      return { date in
        guard date >= firstLogged else { return nil }
        let week = drinks.trailingCalendarDays(7, from: date).map(\.value)
        guard week.isNotEmpty else { return nil }
        return (week.reduce(0, +), HealthGoalProvider.alcoholAgeDelta(dailyDrinks: week, isMale: isMale))
      }

    case .smoking:
      // Only someone who quit has a history to show: when anyone else's status began isn't known.
      guard healthDefaults.getSmokingStatus() == .former, let quitDate = healthDefaults.getSmokingQuitDate() else {
        return nil
      }
      return { date in
        let years = date.timeIntervalSince(quitDate) / (365.25 * 24 * 3600)
        guard years >= 0 else { return (0, HealthGoalProvider.currentSmokerAgeDelta) }
        return (years, HealthGoalProvider.formerSmokerAgeDelta(yearsSinceQuit: years))
      }

    default:
      guard let reading = await reader(from: start, to: end) else { return nil }
      return { date in
        guard
          let rawValue = reading(date),
          let scale = goalProvider.biologicalAgeScale(for: metric, actualAge: age(on: date))
        else { return nil }
        return (rawValue, scale.ageDelta(for: rawValue))
      }
    }
  }

  /// The reading on a date for the factors that are scored on a scale.
  func reader(from start: Date, to end: Date) async -> ((Date) -> Double?)? {
    let week = lookback(days: 7, from: start, to: end)
    let month = lookback(days: 30, from: start, to: end)

    switch metric {
    case .vo2Max:
      let samples = await fetchSamples(.vo2Max, unit: .vo2Max(), range: month)
      return { samples.trailing(days: 30, from: $0).latest }

    case .restingHeartRate:
      let samples = await fetchSamples(.restingHeartRate, unit: .bpm(), range: week)
      return { samples.trailing(days: 7, from: $0).mean }

    case .heartRateRecovery:
      let samples = await fetchSamples(.heartRateRecoveryOneMinute, unit: .bpm(), range: month)
      // The first of the month, not the last: it is what BiologicalAgeCalculator reads.
      return { samples.trailing(days: 30, from: $0).earliest }

    case .hrvTrend:
      let samples = await fetchSamples(.heartRateVariabilitySDNN, unit: .secondUnit(with: .milli), range: month)
      return { date in
        guard
          let recent = samples.trailing(days: 7, from: date).mean,
          let usual = samples.trailing(days: 30, from: date).mean,
          usual > 0
        else { return nil }
        return (recent - usual) / usual * 100
      }

    case .heartRateReserve:
      let resting = await fetchSamples(.restingHeartRate, unit: .bpm(), range: week)
      let highest = await fetchDailyTotals(.heartRate, unit: .bpm(), options: .discreteMax, range: week)
      return { date in
        guard
          let averageResting = resting.trailing(days: 7, from: date).mean,
          let maximum = highest.trailingCalendarDays(7, from: date).map(\.value).max(),
          maximum > averageResting
        else { return nil }
        return maximum - averageResting
      }

    case .zoneMinutes:
      guard let zones = await fetcher.heartRateZones() else { return nil }
      let details = await fetcher.fetchExerciseEffectivenessDetails(heartRateZones: zones, dateRange: week)
      let workouts = details.workoutReports.map {
        BioAgeFactorSample(
          date: $0.workout.startDate,
          value: $0.heartZoneDistribution.scaledDurationSum.doubleValue(for: .minute())
        )
      }
      return { date in
        let recent = workouts.trailing(days: 7, from: date)
        return recent.isEmpty ? nil : recent.map(\.value).reduce(0, +)
      }

    case .activityLevel:
      let active = await fetchDailyTotals(.activeEnergyBurned, unit: .kilocalorie(), range: week)
      let basal = await fetchDailyTotals(.basalEnergyBurned, unit: .kilocalorie(), range: week)
      return { date in
        let totalActive = active.trailingCalendarDays(7, from: date).map(\.value).reduce(0, +)
        let totalBasal = basal.trailingCalendarDays(7, from: date).map(\.value).reduce(0, +)
        return totalBasal > 0 ? (totalActive + totalBasal) / totalBasal : nil
      }

    case .walkingSpeed:
      let samples = await fetchSamples(.walkingSpeed, unit: .meter().unitDivided(by: .second()), range: week)
      return { date in
        let recent = samples.trailing(days: 7, from: date)
        return recent.isEmpty ? nil : recent.trimmedMean(fraction: 0.05, keyPath: \.value)
      }

    case .stairClimbSpeed:
      let samples = await fetchSamples(.stairAscentSpeed, unit: .meter().unitDivided(by: .second()), range: week)
      return { samples.trailing(days: 7, from: $0).mean }

    case .bodyFatPercentage:
      let samples = await fetchSamples(.bodyFatPercentage, unit: .percent(), range: lookback(days: 90, from: start, to: end))
      return { samples.trailing(days: 90, from: $0).latest }

    case .sleepScore:
      let nights = await fetchNights(in: week) { $0.overallScoreDouble }
      return { nights.trailing(days: 7, from: $0).mean }

    case .sleepDurationVariability:
      let nights = await fetchNights(in: week) { $0.overallMinutes / 60 }
      return { nights.trailing(days: 7, from: $0).spread }

    case .bedtimeConsistency:
      let nights = await fetchNights(in: week) { Self.bedtimeMinutes($0.startDate) }
      return { nights.trailing(days: 7, from: $0).spread }

    case .sleepHeartRate:
      let nights = await fetchNights(in: week) { $0.averageHeartRate }
      return { nights.trailing(days: 7, from: $0).mean }

    case .sleepRespiratoryRate:
      let breaths = await fetcher.fetchSleepAnalysis(dateRange: week).flatMap { night in
        night.respiratoryRate.map { BioAgeFactorSample(date: night.startDate, value: $0.averageRespiratoryRate) }
      }
      return { breaths.trailing(days: 7, from: $0).mean }

    case .bloodPressure, .smoking, .alcohol:
      return nil

    @unknown default:
      return nil
    }
  }
}

extension BioAgeFactorHistory {

  /// Minutes from midnight, counting on past it, so that 00:30 is an hour after 23:30.
  static func bedtimeMinutes(_ date: Date, calendar: Calendar = .current) -> Double {
    let components = calendar.dateComponents([.hour, .minute], from: date)
    let minutes = Double(components.hour ?? 0) * 60 + Double(components.minute ?? 0)
    return minutes < 12 * 60 ? minutes + 24 * 60 : minutes
  }
}

extension Array where Element == BioAgeFactorSample {

  /// Daily totals are dated at the start of their day, and the calculator takes in the whole of the first one.
  func trailingCalendarDays(_ days: Int, from date: Date, calendar: Calendar = .current) -> [BioAgeFactorSample] {
    let start = calendar.startOfDay(for: DateRange.trailingDays(from: date, numberOfDays: days).start)
    return filter { $0.date >= start && $0.date <= date }
  }
}

// MARK: - Fetching

private extension BioAgeFactorHistory {

  func lookback(days: Int, from start: Date, to end: Date) -> DateRange {
    DateRange(DateRange.trailingDays(from: start, numberOfDays: days).start, end)
  }

  func fetchSamples(_ type: HKQuantityTypeIdentifier, unit: HKUnit, range: DateRange) async -> [BioAgeFactorSample] {
    let samples = (try? await fetcher.fetchSamples(for: HKQuantityType(type), dateRange: range)) ?? []
    return samples.compactMap { sample in
      guard let sample = sample as? HKQuantitySample else { return nil }
      return BioAgeFactorSample(date: sample.startDate, value: sample.quantity.doubleValue(for: unit))
    }
  }

  func fetchDailyTotals(
    _ type: HKQuantityTypeIdentifier,
    unit: HKUnit,
    options: HKStatisticsOptions = .cumulativeSum,
    range: DateRange
  ) async -> [BioAgeFactorSample] {
    await fetcher.fetchCollatedQuantity(for: type, unit: unit, options: options, dateRange: range).map {
      BioAgeFactorSample(date: $0.date, value: $0.quantity.doubleValue(for: unit))
    }
  }

  func fetchNights(in range: DateRange, value: (SleepAnalysis) -> Double?) async -> [BioAgeFactorSample] {
    await fetcher.fetchSleepAnalysis(dateRange: range).compactMap { night in
      value(night).map { BioAgeFactorSample(date: night.startDate, value: $0) }
    }
  }
}
