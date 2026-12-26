//
//  AgeSignal.swift
//  Bloom
//

import Foundation

/// What Apple's age range says about whether someone may use Bloom, which is for adults only.
///
/// Held in memory for as long as the app runs and nowhere else: the laws that require the check also
/// limit what the answer may be used for, so never store it, log it, or send it to analytics, the
/// backend or Bud.
enum AgeSignal: Equatable {
  case adult
  case minor
  /// Apple gave no answer. The birth year entered in onboarding decides instead.
  case unknown

  static let minimumAge = 18

  /// Reads the bounds of a range requested with `minimumAge` as its only gate: someone under it has
  /// no lower bound, and someone at or over it has the gate as theirs.
  ///
  /// Doesn't compare the upper bound with `minimumAge`, because Apple's documentation gives it as both 17 and 18.
  init(lowerBound: Int?, upperBound: Int?) {
    if let lowerBound {
      self = lowerBound >= Self.minimumAge ? .adult : .unknown
    } else {
      self = upperBound == nil ? .unknown : .minor
    }
  }
}
