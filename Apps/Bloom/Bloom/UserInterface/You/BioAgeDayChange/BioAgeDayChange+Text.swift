//
//  BioAgeDayChange+Text.swift
//  Bloom
//

import Foundation
import BloomFoundation
import CoreHealth

extension BioAgeDayChange {

  /// "12 days younger".
  var headline: String {
    switch days {
    case 0:
      String(localized: "Same as yesterday", comment: "Shown when the biological age didn't change since yesterday")
    case -1:
      String(localized: "1 day younger", comment: "Change in biological age since yesterday")
    case 1:
      String(localized: "1 day older", comment: "Change in biological age since yesterday")
    case ..<0:
      String(localized: "\(-days) days younger", comment: "Change in biological age since yesterday")
    default:
      String(localized: "\(days) days older", comment: "Change in biological age since yesterday")
    }
  }

  /// What to say while there is nothing from Bud: the thing from yesterday that moved the age the most.
  var mainComment: String? {
    guard factors.isNotEmpty else {
      return String(localized: "Nothing from yesterday moved it by a day or more.", comment: "Shown on the biological age card when no factor changed the age noticeably")
    }
    return factors.first {
      if case .yesterday = $0.cause { return true }
      return false
    }?.comment
  }

  /// "35y 216d".
  static func ageText(_ components: DateComponents) -> String {
    let formatter = DateComponentsFormatter()
    formatter.allowedUnits = [.year, .day]
    formatter.unitsStyle = .abbreviated
    formatter.zeroFormattingBehavior = .pad
    return formatter.string(from: components) ?? ""
  }

  /// "−12 days".
  static func signedDaysText(_ days: Int) -> String {
    let number = days.formatted(.number.sign(strategy: .always(includingZero: false)))
    return abs(days) == 1
      ? String(localized: "\(number) day", comment: "What a factor did to the biological age. The placeholder is +1 or -1.")
      : String(localized: "\(number) days", comment: "What a factor did to the biological age. The placeholder is a signed number of days.")
  }
}

extension BioAgeDayChange.Factor {

  /// What the person did, or what was measured, that moved the factor.
  var comment: String {
    switch cause {
    case .yesterday(let reading):
      comment(on: reading)
    case .olderDay:
      String(localized: "An older day no longer counts", comment: "Why a factor changed the biological age: a day that had been counting is now too long ago")
    case .startedCounting:
      String(localized: "Counts again, now there's new data", comment: "Why a factor changed the biological age: there was no recent data the day before")
    case .stoppedCounting:
      String(localized: "No recent data, so it no longer counts", comment: "Why a factor changed the biological age")
    }
  }

  private func comment(on reading: BioAgeDayReading) -> String {
    let value = reading.shownValue ?? reading.value
    let text = metric.readingText(value)

    switch metric {
    case .zoneMinutes:
      return value >= 0.5
        ? String(localized: "You trained for \(text) in your zones yesterday", comment: "Zone minutes earned yesterday. The placeholder is a duration, as in 42 min.")
        : String(localized: "No zone minutes yesterday", comment: "The person did no training in their heart rate zones yesterday")
    case .activityLevel:
      let calories = value.formatted(.number.precision(.fractionLength(0)))
      return String(localized: "You burned \(calories) active calories yesterday", comment: "The placeholder is a number")
    case .alcohol:
      let drinks = metric.readingNumber(value)
      return value > 0
        ? String(localized: "Drinks yesterday: \(drinks)", comment: "Alcoholic drinks had yesterday. The placeholder is a number, which may have a decimal.")
        : String(localized: "No drinks yesterday", comment: "The person had no alcoholic drinks yesterday")
    case .sleepScore:
      return String(localized: "Last night's sleep scored \(text)", comment: "The placeholder is a score from 0 to 100")
    case .sleepDurationVariability:
      let duration = Duration.seconds(value * 3600)
        .formatted(.units(allowed: [.hours, .minutes], width: .abbreviated, fractionalPart: .hide(rounded: .toNearestOrEven)))
      return String(localized: "You slept \(duration) last night", comment: "The placeholder is a duration, as in 7 hr, 40 min")
    case .bedtimeConsistency:
      let midnight = Calendar.current.startOfDay(for: .now)
      let time = Calendar.current.date(
        bySettingHour: Int(value) / 60 % 24,
        minute: Int(value) % 60,
        second: 0,
        of: midnight
      ) ?? midnight
      return String(localized: "You fell asleep at \(DateFormatter.justTimeShort.string(from: time))", comment: "Last night's bedtime. The placeholder is a time of day.")
    case .sleepHeartRate:
      return String(localized: "Your heart averaged \(text) overnight", comment: "The placeholder is a heart rate, as in 54 bpm")
    case .sleepRespiratoryRate:
      return String(localized: "You averaged \(text) overnight", comment: "The placeholder is a respiratory rate, as in 14.2 breaths/min")
    case .restingHeartRate:
      return String(localized: "Your resting heart rate was \(text) yesterday", comment: "The placeholder is a heart rate, as in 54 bpm")
    case .hrvTrend:
      let milliseconds = value.formatted(.number.precision(.fractionLength(0)))
      return String(localized: "Your HRV averaged \(milliseconds) ms yesterday", comment: "Heart rate variability. The placeholder is a number of milliseconds.")
    case .heartRateReserve:
      return String(localized: "Your heart rate peaked at \(text) yesterday", comment: "The placeholder is a heart rate, as in 171 bpm")
    case .walkingSpeed:
      return String(localized: "You walked at \(text) yesterday", comment: "The placeholder is a speed, as in 1.31 m/s")
    case .stairClimbSpeed:
      return String(localized: "You climbed stairs at \(text) yesterday", comment: "The placeholder is a speed, as in 0.42 m/s")
    default:
      return String(localized: "New reading: \(text)", comment: "A measurement taken yesterday. The placeholder is the reading with its unit.")
    }
  }
}
