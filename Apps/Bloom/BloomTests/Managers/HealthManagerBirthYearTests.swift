//
//  HealthManagerBirthYearTests.swift
//  BloomTests
//

import XCTest
@testable import CoreHealth

final class HealthManagerBirthYearTests: XCTestCase {

  func testTheYearThatUsedToBeFilledInIsAPlaceholder() {
    XCTAssertTrue(HealthManager.isPlaceholderBirthYear(2026))
    XCTAssertTrue(HealthManager.isPlaceholderBirthYear(2027))
  }

  func testAYearSomeonePickedIsKept() {
    XCTAssertFalse(HealthManager.isPlaceholderBirthYear(1986))
    XCTAssertFalse(HealthManager.isPlaceholderBirthYear(2012))
  }

  func testNotSetIsNotAPlaceholder() {
    XCTAssertFalse(HealthManager.isPlaceholderBirthYear(0))
  }
}
