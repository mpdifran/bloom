//
//  BioAgeDayChangeViewModel.swift
//  Bloom
//

import Foundation
import CoreHealth

@MainActor @Observable
final class BioAgeDayChangeViewModel {
  static let shared = BioAgeDayChangeViewModel()

  /// `nil` until today's age is in, and on a day that has no day before to compare with.
  private(set) var change: BioAgeDayChange?

  private let provider = BioAgeDayChangeProvider()
  private var loaded: Input?

  private init() { }

  /// What a change was worked out from. Last night's sleep can reach Health after the age was calculated.
  private struct Input: Equatable {
    let calculated: Date
    let yesterday: BioAgeYesterday
  }

  func refresh() async {
    guard
      let result = BiologicalAgeViewModel.shared.biologicalAgeResult,
      Calendar.current.isDateInToday(result.lastCalculated)
    else {
      change = nil
      loaded = nil
      return
    }
    guard let yesterday = await provider.yesterday() else { return }

    let input = Input(calculated: result.lastCalculated, yesterday: yesterday)
    guard input != loaded else { return }

    let change = await provider.change(to: result, during: yesterday)
    guard !Task.isCancelled else { return }
    self.change = change
    loaded = input
  }
}
