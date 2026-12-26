//
//  AgeSignalTests.swift
//  BloomTests
//

import XCTest
@testable import Bloom

final class AgeSignalTests: XCTestCase {

  func testAtOrOverTheGateIsAnAdult() {
    XCTAssertEqual(AgeSignal(lowerBound: 18, upperBound: nil), .adult)
  }

  func testUnderTheGateIsAMinorWhicheverWayAppleReportsTheUpperBound() {
    XCTAssertEqual(AgeSignal(lowerBound: nil, upperBound: 17), .minor)
    XCTAssertEqual(AgeSignal(lowerBound: nil, upperBound: 18), .minor)
  }

  func testNoBoundsIsUnknownRatherThanAMinor() {
    XCTAssertEqual(AgeSignal(lowerBound: nil, upperBound: nil), .unknown)
  }

  func testALowerBoundUnderTheGateIsUnknown() {
    XCTAssertEqual(AgeSignal(lowerBound: 16, upperBound: nil), .unknown)
  }
}
