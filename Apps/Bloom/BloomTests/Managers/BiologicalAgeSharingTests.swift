import XCTest
import UIKit
import BloomFoundation
@testable import Bloom

/// The biological age that leaves the details screen: on the share card, and in the app group for
/// the Home Screen widget. All ages here are made up.
@MainActor
final class BiologicalAgeSharingTests: XCTestCase {

  // MARK: - Comparison

  func testAYoungerBiologicalAgeIsYoungerByTheDifference() {
    let comparison = BiologicalAgeComparison(biologicalAge: 35.2, actualAge: 40)
    XCTAssertEqual(comparison, .younger(years: 4.8))
    XCTAssertTrue(comparison.isYounger)
  }

  func testAnOlderBiologicalAgeIsOlderByTheDifference() {
    let comparison = BiologicalAgeComparison(biologicalAge: 43.1, actualAge: 40)
    XCTAssertEqual(comparison, .older(years: 3.1))
    XCTAssertFalse(comparison.isYounger)
  }

  func testADifferenceTheMeterWouldShowAsZeroIsNoDifference() {
    XCTAssertEqual(BiologicalAgeComparison(biologicalAge: 39.96, actualAge: 40), .same)
    XCTAssertEqual(BiologicalAgeComparison(biologicalAge: 40.04, actualAge: 40), .same)
    XCTAssertFalse(BiologicalAgeComparison(biologicalAge: 39.96, actualAge: 40).isYounger)
  }

  // MARK: - Widget cache

  func testTheWidgetReadsBackWhatTheAppSaved() throws {
    let suiteName = "BiologicalAgeSharingTests-\(UUID().uuidString)"
    let defaults = try XCTUnwrap(UserDefaults(suiteName: suiteName))
    defer { defaults.removePersistentDomain(forName: suiteName) }

    XCTAssertNil(BiologicalAgeWidgetCache.load(from: defaults))

    let data = BiologicalAgeWidgetData(
      biologicalAge: 35.2,
      actualAge: 40,
      lastCalculated: Date(timeIntervalSince1970: 1_800_000_000)
    )
    BiologicalAgeWidgetCache.save(data, in: defaults)

    XCTAssertEqual(BiologicalAgeWidgetCache.load(from: defaults), data)
    XCTAssertEqual(BiologicalAgeWidgetCache.load(from: defaults)?.comparison, .younger(years: 4.8))
  }

  // MARK: - Share card

  func testTheShareMessageSaysHowMuchYounger() {
    let card = BiologicalAgeShareCard(biologicalAge: 35.2, actualAge: 40)
    XCTAssertTrue(card.shareMessage.contains(4.8.format(using: .oneDecimalPlace)), card.shareMessage)
  }

  func testTheShareMessageForAnOlderAgeGivesTheAgeAndNoComparison() {
    // 2.6 years older: digits that are not also in the age itself.
    let card = BiologicalAgeShareCard(biologicalAge: 43.1, actualAge: 40.5)
    XCTAssertTrue(card.shareMessage.contains(43.1.format(using: .oneDecimalPlace)), card.shareMessage)
    XCTAssertFalse(card.shareMessage.contains(2.6.format(using: .oneDecimalPlace)), card.shareMessage)
  }

  func testTheCardRendersToAPictureTheShareSheetCanSend() throws {
    for biologicalAge in [35.2, 43.1] {
      let card = BiologicalAgeShareCard(biologicalAge: biologicalAge, actualAge: 40)
      let url = try XCTUnwrap(card.renderedFile())
      let image = try XCTUnwrap(UIImage(contentsOfFile: url.path))

      // 390 points wide at 3x.
      XCTAssertEqual(image.size.width * image.scale, 1170, accuracy: 1)
      XCTAssertGreaterThan(image.size.height, image.size.width / 2)
    }
  }

  // MARK: - Tab analytics

  func testTabNamesForAnalyticsAreEnglishAndDistinct() {
    let tabs: [TabKind] = [.today, .nutrition, .you, .workouts, .actions]
    XCTAssertEqual(tabs.map(\.analyticsName), ["Today", "Nutrition", "You", "Workouts", "Actions"])
  }
}
