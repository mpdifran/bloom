//
//  CardioFitnessThresholdsTests.swift
//  BloomTests
//

import Testing
@testable import CoreHealth

@Suite("Cardio Fitness Thresholds")
struct CardioFitnessThresholdsTests {

  /// Health shows "Above Average" as 27.7–33.1 for a 37 year old female and 35.7–41.8 for a male.
  @Test("Matches the ranges Health shows", arguments: [
    (true, 27.7, 33.1),
    (false, 35.7, 41.8)
  ])
  func matchesHealth(isFemale: Bool, lower: Double, upper: Double) throws {
    let thresholds = try #require(HealthGoalProvider.cardioFitnessThresholds(age: 37, isFemale: isFemale))
    #expect(abs(thresholds.1 - lower) <= 0.1)
    #expect(abs(thresholds.0 - upper) <= 0.1)
  }

  @Test("Levels stay in order at every age", arguments: [true, false])
  func levelsStayInOrder(isFemale: Bool) throws {
    for age in 18...100 {
      let thresholds = try #require(HealthGoalProvider.cardioFitnessThresholds(age: age, isFemale: isFemale))
      #expect(thresholds.0 > thresholds.1)
      #expect(thresholds.1 > thresholds.2)
    }
  }

  @Test("No levels under 18, or without a birth year", arguments: [0, 17])
  func noLevelsUnder18(age: Int) {
    for isFemale in [true, false] {
      let hasLevels = HealthGoalProvider.cardioFitnessThresholds(age: age, isFemale: isFemale) != nil
      #expect(!hasLevels)
    }
  }

  @Test("Ages past the end of the chart use its last values")
  func agesPast80() throws {
    let at80 = try #require(HealthGoalProvider.cardioFitnessThresholds(age: 80, isFemale: true))
    let at95 = try #require(HealthGoalProvider.cardioFitnessThresholds(age: 95, isFemale: true))
    #expect(at80.0 == at95.0)
    #expect(at80.1 == at95.1)
    #expect(at80.2 == at95.2)
  }

  /// Biological age draws a straight line between its data points, so that line has to be the bound itself.
  @Test("Biological age follows the above average bound", arguments: [true, false])
  func biologicalAgeFollowsTheBound(isFemale: Bool) throws {
    let points = HealthGoalProvider.vo2MaxAgeDataPoints(isFemale: isFemale)
    let first = try #require(points.first)
    let last = try #require(points.last)
    #expect(points.count == 2)

    for age in 18...80 {
      let thresholds = try #require(HealthGoalProvider.cardioFitnessThresholds(age: age, isFemale: isFemale))
      let progress = (Double(age) - first.age) / (last.age - first.age)
      let value = first.value + progress * (last.value - first.value)
      #expect(abs(value - thresholds.1) < 0.001)
    }
  }
}
