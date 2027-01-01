//
//  BioAgeDayChangeProvider.swift
//  Bloom
//

import Foundation
import BloomFoundation
import CoreHealth
import DataContainer
import HealthKit

/// Works out what yesterday did to today's biological age, by running the calculation as it would have come out
/// before yesterday and again with yesterday in it.
struct BioAgeDayChangeProvider: Sendable {
  private let fetcher = HealthStoreFetcher.shared
  private let goalProvider = HealthGoalProvider.shared

  /// `nil` when there is no age for both days.
  func change(
    to result: BiologicalAgeResult,
    during yesterday: BioAgeYesterday,
    now: Date = .now
  ) async -> BioAgeDayChange? {
    guard
      Calendar.current.isDate(result.lastCalculated, inSameDayAs: now),
      let record = try? await BiologicalAgeRecordModelActor.standard().fetchPreviousDayRecord()
    else { return nil }

    // The same actual age for both, so that only Health makes a difference.
    let calculator = BiologicalAgeCalculator.shared
    let before = await calculator.calculateBiologicalAge(
      actualAge: result.actualAge,
      referenceDate: yesterday.start,
      dailyReferenceDate: yesterday.dayBefore
    )
    let after = await calculator.calculateBiologicalAge(
      actualAge: result.actualAge,
      referenceDate: yesterday.end,
      dailyReferenceDate: yesterday.day
    )
    let readings = await readings(during: yesterday)

    return BioAgeDayChange(
      yesterdayAge: record.biologicalAge,
      todayAge: result.biologicalAge,
      before: before.metricContributions,
      after: after.metricContributions,
      readings: readings,
      scale: { goalProvider.biologicalAgeScale(for: $0, actualAge: result.actualAge) }
    )
  }

  func yesterday(now: Date = .now) async -> BioAgeYesterday? {
    let nights = await fetcher.fetchSleepAnalysis(dateRange: .trailingDays(from: now, numberOfDays: 3))
    return BioAgeYesterday(
      sleeps: nights.map { DateRange($0.startDate, $0.endDate) },
      now: now
    )
  }
}

/// Yesterday, from waking up to waking up today.
///
/// Midnight would split last night in two, and the calculation would take the first half for a very short night. What
/// Health only has by the calendar day goes by that instead: `day` and `dayBefore` are the last moments of each.
struct BioAgeYesterday: Equatable, Sendable {
  let start: Date
  let end: Date
  let day: Date
  let dayBefore: Date

  init?(sleeps: [DateRange], now: Date, calendar: Calendar = .current) {
    guard
      let day = calendar.date(byAdding: .day, value: -1, to: now),
      let dayBefore = calendar.date(byAdding: .day, value: -2, to: now)
    else { return nil }

    // The longest sleep to end that day, which a nap isn't.
    func wakeTime(on date: Date) -> Date? {
      sleeps
        .filter { calendar.isDate($0.end, inSameDayAs: date) }
        .max { $0.end.timeIntervalSince($0.start) < $1.end.timeIntervalSince($1.start) }?
        .end
    }

    let wokeYesterday = wakeTime(on: day)
    let wokeToday = wakeTime(on: now)

    // Without a sleep, the time the other day started. Without either, when most people are asleep.
    func sameTime(as other: Date?, on date: Date) -> Date {
      let time = other.map { calendar.dateComponents([.hour, .minute, .second], from: $0) }
        ?? DateComponents(hour: 4, minute: 0, second: 0)
      return calendar.date(
        bySettingHour: time.hour ?? 4,
        minute: time.minute ?? 0,
        second: time.second ?? 0,
        of: date
      ) ?? calendar.startOfDay(for: date)
    }

    self.start = wokeYesterday ?? sameTime(as: wokeToday, on: day)
    self.end = min(now, wokeToday ?? sameTime(as: wokeYesterday, on: now))
    self.day = calendar.endOfDay(for: day)
    self.dayBefore = calendar.endOfDay(for: dayBefore)
  }
}

// MARK: - Readings

private extension BioAgeDayChangeProvider {

  /// What each factor measured yesterday, to say why it moved.
  func readings(during yesterday: BioAgeYesterday) async -> [BiologicalAgeMetric: BioAgeDayReading] {
    let waking = DateRange(yesterday.start, yesterday.end)
    let calendarDay = DateRange.duringDay(yesterday.day)
    let weekBefore = DateRange.trailingDays(from: yesterday.start, numberOfDays: 7)
    let daysBefore = DateRange.trailingDays(from: yesterday.dayBefore, numberOfDays: 7)
    let speed = HKUnit.meter().unitDivided(by: .second())

    var readings = [BiologicalAgeMetric: BioAgeDayReading]()

    func set(_ metric: BiologicalAgeMetric, _ value: Double?, usual: Double? = nil, shown: Double? = nil) {
      readings[metric] = value.map { BioAgeDayReading(value: $0, usual: usual, shownValue: shown) }
    }

    set(.vo2Max, await samples(.vo2Max, unit: .vo2Max(), range: waking).latest)
    set(.heartRateRecovery, await samples(.heartRateRecoveryOneMinute, unit: .bpm(), range: waking).latest)
    set(.bodyFatPercentage, await samples(.bodyFatPercentage, unit: .percent(), range: waking).latest)
    set(.bloodPressure, await samples(.bloodPressureSystolic, unit: .millimeterOfMercury(), range: waking).latest)
    set(.restingHeartRate, await samples(.restingHeartRate, unit: .bpm(), range: calendarDay).mean)
    set(.walkingSpeed, await samples(.walkingSpeed, unit: speed, range: waking).mean)
    set(.stairClimbSpeed, await samples(.stairAscentSpeed, unit: speed, range: waking).mean)

    let milliseconds = HKUnit.secondUnit(with: .milli)
    set(
      .hrvTrend,
      await samples(.heartRateVariabilitySDNN, unit: milliseconds, range: waking).mean,
      usual: await samples(.heartRateVariabilitySDNN, unit: milliseconds, range: weekBefore).mean
    )

    set(
      .heartRateReserve,
      await daily(.heartRate, unit: .bpm(), options: .discreteMax, range: calendarDay).max(),
      usual: await daily(.heartRate, unit: .bpm(), options: .discreteMax, range: daysBefore).max()
    )

    let active = await daily(.activeEnergyBurned, unit: .kilocalorie(), range: calendarDay).reduce(0, +)
    let basal = await daily(.basalEnergyBurned, unit: .kilocalorie(), range: calendarDay).reduce(0, +)
    set(.activityLevel, basal > 0 ? (active + basal) / basal : nil, shown: active)

    set(.alcohol, await daily(.numberOfAlcoholicBeverages, unit: .count(), range: calendarDay).reduce(0, +))

    if let zones = await fetcher.heartRateZones() {
      let workouts = await fetcher.fetchExerciseEffectivenessDetails(heartRateZones: zones, dateRange: waking)
      let minutes = workouts.workoutReports.map { $0.heartZoneDistribution.scaledDurationSum.doubleValue(for: .minute()) }
      set(.zoneMinutes, minutes.reduce(0, +))
    }

    let nights = await fetcher.fetchSleepAnalysis(dateRange: DateRange(weekBefore.start, yesterday.end))
    if let lastNight = nights.last(where: { $0.endDate == yesterday.end }) {
      let earlier = nights.filter { $0.endDate <= yesterday.start }
      let hours = earlier.map { $0.overallMinutes / 60 }
      let bedtimes = earlier.map { BioAgeFactorHistory.bedtimeMinutes($0.startDate) }

      set(.sleepScore, lastNight.overallScoreDouble)
      set(.sleepDurationVariability, lastNight.overallMinutes / 60, usual: hours.mean)
      set(.bedtimeConsistency, BioAgeFactorHistory.bedtimeMinutes(lastNight.startDate), usual: bedtimes.mean)
      set(.sleepHeartRate, lastNight.averageHeartRate)
      set(.sleepRespiratoryRate, lastNight.respiratoryRate.map(\.averageRespiratoryRate).mean)
    }

    return readings
  }

  func samples(_ type: HKQuantityTypeIdentifier, unit: HKUnit, range: DateRange) async -> [BioAgeFactorSample] {
    let samples = (try? await fetcher.fetchSamples(for: HKQuantityType(type), dateRange: range)) ?? []
    return samples.compactMap { sample in
      guard let sample = sample as? HKQuantitySample else { return nil }
      return BioAgeFactorSample(date: sample.startDate, value: sample.quantity.doubleValue(for: unit))
    }
  }

  func daily(
    _ type: HKQuantityTypeIdentifier,
    unit: HKUnit,
    options: HKStatisticsOptions = .cumulativeSum,
    range: DateRange
  ) async -> [Double] {
    await fetcher.fetchCollatedQuantity(for: type, unit: unit, options: options, dateRange: range)
      .map { $0.quantity.doubleValue(for: unit) }
  }
}

private extension Array where Element == Double {

  var mean: Double? {
    isEmpty ? nil : reduce(0, +) / Double(count)
  }
}
