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
      let thresholds = try #require(HealthGoalProvider.cardioFitnessThresholds(age: Double(age), isFemale: isFemale))
      #expect(thresholds.0 > thresholds.1)
      #expect(thresholds.1 > thresholds.2)
    }
  }

  @Test("No levels under 18, or without a birth year", arguments: [0, 17])
  func noLevelsUnder18(age: Double) {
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

  @Test("A VO2 max suggests an age by its place among the levels for the person's own age", arguments: [true, false])
  func equivalentAge(isFemale: Bool) throws {
    for age in [30.0, 45.5, 65.0, 85.0] {
      let bounds = try #require(HealthGoalProvider.cardioFitnessThresholds(age: age, isFemale: isFemale))
      let expected: [(vo2Max: Double, age: Double)] = [
        (bounds.0 + 5, age - 10),
        (bounds.0, age - 10),
        ((bounds.0 + bounds.1) / 2, age - 5),
        (bounds.1, age),
        ((bounds.1 + bounds.2) / 2, age + 5),
        (bounds.2, age + 10),
        (bounds.2 - 5, age + 10)
      ]
      for (vo2Max, expectedAge) in expected {
        let result = try #require(
          HealthGoalProvider.vo2MaxEquivalentAge(for: vo2Max, actualAge: age, isFemale: isFemale)
        )
        #expect(abs(result - expectedAge) < 0.001)
      }
    }
  }

  @Test("The age a VO2 max suggests has no steps in it", arguments: [true, false])
  func equivalentAgeIsContinuous(isFemale: Bool) throws {
    var previous: Double?
    for tenths in 140...650 {
      let result = try #require(
        HealthGoalProvider.vo2MaxEquivalentAge(for: Double(tenths) / 10, actualAge: 40, isFemale: isFemale)
      )
      if let previous {
        #expect(result <= previous)
        #expect(previous - result < 0.3)
      }
      previous = result
    }
  }

  @Test("The age a VO2 max suggests is never under 18")
  func equivalentAgeIsAnAdults() throws {
    let result = try #require(HealthGoalProvider.vo2MaxEquivalentAge(for: 60, actualAge: 20, isFemale: false))
    #expect(result == 18)
    let hasAge = HealthGoalProvider.vo2MaxEquivalentAge(for: 60, actualAge: 17, isFemale: false) != nil
    #expect(!hasAge)
  }
}
