//
//  DetectedFood+Date.swift
//  Bloom-Backend
//

import Foundation

extension DetectedFood {

  /// When to log the food, or nil for now.
  ///
  /// Bud names a calendar day, which only means something in the user's time zone: midnight UTC on
  /// the 17th is still the evening of the 16th in Toronto. A day becomes midday where the user is,
  /// clear of both edges of the day. Today is nil, so the app logs the food at the current time.
  func loggedDate(in timeZone: TimeZone?, now: Date = .now) -> Date? {
    guard let date = date?.trimmingCharacters(in: .whitespacesAndNewlines), !date.isEmpty else { return nil }

    if let instant = Self.instant(from: date), !Self.isMidnightUTC(instant) {
      return instant
    }

    var calendar = Calendar(identifier: .gregorian)
    // Without a time zone, midday UTC is the right day for almost everyone.
    calendar.timeZone = timeZone ?? .gmt

    guard let midday = Self.midday(on: date, calendar: calendar) else { return nil }
    return calendar.isDate(midday, inSameDayAs: now) ? nil : midday
  }
}

private extension DetectedFood {

  static func instant(from string: String) -> Date? {
    let formatter = ISO8601DateFormatter()
    if let date = formatter.date(from: string) { return date }
    formatter.formatOptions.insert(.withFractionalSeconds)
    return formatter.date(from: string)
  }

  /// Conversations from before Bud was asked for a plain day hold examples of midnight UTC, which
  /// it may go on copying. It means the day, not the moment.
  static func isMidnightUTC(_ date: Date) -> Bool {
    date.timeIntervalSince1970.truncatingRemainder(dividingBy: 86_400) == 0
  }

  /// Reads the `YYYY-MM-DD` that `string` starts with.
  static func midday(on string: String, calendar: Calendar) -> Date? {
    let parts = string.prefix(10).split(separator: "-", omittingEmptySubsequences: false)
    guard
      parts.count == 3, parts[0].count == 4,
      let year = Int(parts[0]), let month = Int(parts[1]), let day = Int(parts[2])
    else { return nil }

    let components = DateComponents(calendar: calendar, year: year, month: month, day: day, hour: 12)
    guard components.isValidDate else { return nil }
    return calendar.date(from: components)
  }
}
