//
//  TimeZoneTracker.swift
//  Bloom-Backend
//

import Foundation
import BloomModel

/// The time zone each user last sent a message from. Kept between requests because the app sends it
/// with a message, but not with the tool call results that Bud's answer may follow.
actor TimeZoneTracker {
  private var timeZones: [UserIdentifier: TimeZone] = [:]

  func setTimeZone(_ timeZone: TimeZone, for userID: UserIdentifier) {
    timeZones[userID] = timeZone
  }

  func timeZone(for userID: UserIdentifier) -> TimeZone? {
    timeZones[userID]
  }
}

extension TimeZone {

  /// The device's time zone, from the context the app sends in `MessageRequest.userInfo`.
  init?(chatUserInfo: String) {
    struct Context: Decodable {
      struct DateTime: Decodable {
        let timeZone: String
      }
      let dateTime: DateTime
    }

    guard let context = try? JSONDecoder().decode(Context.self, from: Data(chatUserInfo.utf8)) else { return nil }
    self.init(identifier: context.dateTime.timeZone)
  }
}
