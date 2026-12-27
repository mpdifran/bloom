//
//  DetectedFoodDateTests.swift
//  Bloom-Backend
//

@testable import App
import Foundation
import Testing
import BloomModel

/// Bud names the day a meal was eaten. It has to land on that day where the user is.
@Suite("DetectedFoodDateTests")
struct DetectedFoodDateTests {

  /// 6 PM on July 18 in Toronto.
  private let now = Date(timeIntervalSince1970: 1_784_412_000)

  @Test(arguments: [
    "America/Toronto", "America/Los_Angeles", "Pacific/Honolulu", "UTC",
    "Europe/Paris", "Asia/Kolkata", "Asia/Tokyo", "Pacific/Auckland"
  ], ["2026-07-10", "2026-07-10T00:00:00Z", "2026-07-10T00:00:00.000Z", "2026-07-10T00:00:00"])
  func aDayIsThatDayWhereTheUserIs(zone: String, date: String) throws {
    let timeZone = try #require(TimeZone(identifier: zone))
    let logged = try #require(try food(date: date).loggedDate(in: timeZone, now: now))

    var calendar = Calendar(identifier: .gregorian)
    calendar.timeZone = timeZone
    let parts = calendar.dateComponents([.year, .month, .day, .hour], from: logged)
    #expect([parts.year, parts.month, parts.day, parts.hour] == [2026, 7, 10, 12])
  }

  @Test func aMomentIsKept() throws {
    let toronto = try #require(TimeZone(identifier: "America/Toronto"))
    let logged = try food(date: "2026-07-16T19:30:00-04:00").loggedDate(in: toronto, now: now)
    #expect(logged == Date(timeIntervalSince1970: 1_784_244_600))
  }

  /// Nil means the app logs it at the current time. In Tokyo it is already the 19th.
  @Test(arguments: [("America/Toronto", "2026-07-18"), ("Asia/Tokyo", "2026-07-19")])
  func todayIsNow(zone: String, date: String) throws {
    let timeZone = try #require(TimeZone(identifier: zone))
    #expect(try food(date: date).loggedDate(in: timeZone, now: now) == nil)
  }

  @Test func withoutATimeZoneADayIsMiddayUTC() throws {
    let logged = try food(date: "2026-07-10").loggedDate(in: nil, now: now)
    #expect(logged == Date(timeIntervalSince1970: 1_783_684_800))
  }

  /// A date that can't be read must not lose the meal.
  @Test(arguments: ["", "yesterday", "2026-02-31", "2026-07"])
  func anUnreadableDateStillLogsTheFood(date: String) throws {
    #expect(try food(date: date).loggedDate(in: nil, now: now) == nil)
  }

  @Test func noDateIsNow() throws {
    let json = #"{"name": "Toast", "meal": "lunch", "foodItems": []}"#
    let food = try JSONDecoder.bloomModel.decode(DetectedFood.self, from: Data(json.utf8))
    #expect(food.loggedDate(in: nil, now: now) == nil)
  }

  /// The shape the app encodes (`HealthVitalData.ChatContext`).
  @Test func theTimeZoneIsReadFromTheMessage() {
    let userInfo = #"{"dateTime":{"currentDate":"Jul 18, 2026 6:00 PM EDT","timeZone":"America/Toronto"}}"#
    #expect(TimeZone(chatUserInfo: userInfo)?.identifier == "America/Toronto")
    #expect(TimeZone(chatUserInfo: #"{"dateTime":{"timeZone":"Nowhere/Land"}}"#) == nil)
    #expect(TimeZone(chatUserInfo: "") == nil)
  }

  private func food(date: String) throws -> DetectedFood {
    let json = #"{"name": "Toast", "meal": "lunch", "foodItems": [], "date": "\#(date)"}"#
    return try JSONDecoder.bloomModel.decode(DetectedFood.self, from: Data(json.utf8))
  }
}
