//
//  BiologicalAgeWidgetCache.swift
//  BloomFoundation
//

import Foundation
import WidgetKit

/// The latest biological age, left in the app group for the Home Screen widget, which can't work it out itself.
///
/// It stays on the device: nothing here is logged or sent anywhere.
public struct BiologicalAgeWidgetData: Codable, Sendable, Equatable {
  public let biologicalAge: Double
  public let actualAge: Double
  public let lastCalculated: Date
  /// What moved the age most, the biggest first. The medium widget lists them.
  public let factors: [Factor]

  /// One thing that went into the age, and the years it added (positive) or took off (negative).
  public struct Factor: Codable, Sendable, Equatable {
    /// The metric's raw value, not its name: the widget names it in the language it is shown in.
    public let metric: String
    public let years: Double

    public init(metric: String, years: Double) {
      self.metric = metric
      self.years = years
    }
  }

  public init(biologicalAge: Double, actualAge: Double, lastCalculated: Date, factors: [Factor] = []) {
    self.biologicalAge = biologicalAge
    self.actualAge = actualAge
    self.lastCalculated = lastCalculated
    self.factors = factors
  }

  public var comparison: BiologicalAgeComparison {
    BiologicalAgeComparison(biologicalAge: biologicalAge, actualAge: actualAge)
  }
}

/// How a biological age stands against the actual one, to the one decimal place the meter shows:
/// 0.04 of a year is no difference.
@frozen public enum BiologicalAgeComparison: Equatable, Sendable {
  case younger(years: Double)
  case older(years: Double)
  case same

  public init(biologicalAge: Double, actualAge: Double) {
    let delta = ((biologicalAge - actualAge) * 10).rounded() / 10
    if delta < 0 {
      self = .younger(years: -delta)
    } else if delta > 0 {
      self = .older(years: delta)
    } else {
      self = .same
    }
  }

  public var isYounger: Bool {
    if case .younger = self { return true }
    return false
  }
}

public enum BiologicalAgeWidgetCache {
  private static let key = "BiologicalAgeWidgetCache.latest"

  /// Stores the result and has the widget drawn again, unless it is the one already stored.
  public static func save(_ data: BiologicalAgeWidgetData, in defaults: UserDefaults = .group) {
    guard load(from: defaults) != data else { return }
    guard let encoded = try? JSONEncoder().encode(data) else { return }
    defaults.set(encoded, forKey: key)
    WidgetCenter.shared.reloadTimelines(ofKind: .WidgetKind.biologicalAge)
  }

  public static func load(from defaults: UserDefaults = .group) -> BiologicalAgeWidgetData? {
    guard let data = defaults.data(forKey: key) else { return nil }
    return try? JSONDecoder().decode(BiologicalAgeWidgetData.self, from: data)
  }
}
