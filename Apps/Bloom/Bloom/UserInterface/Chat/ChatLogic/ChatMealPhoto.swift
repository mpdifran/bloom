//
//  ChatMealPhoto.swift
//  Bloom
//

import DataContainer
import SwiftData
import UIKit

/// The photo kept on a meal that was logged from a chat.
enum ChatMealPhoto {

  /// The one photo the user sent with a request, as food logs store theirs (square, 300 wide).
  static func photo(requestID: String?, modelContext: ModelContext) -> Data? {
    guard
      let data = try? modelContext.fetchOnlyChatPhoto(requestID: requestID),
      let image = UIImage(data: data)
    else { return nil }

    return BackendImageResizer.resize(image.croppedToSquare())
  }

  /// The photo for the meal on a chat's food card: the one sent with the request it answers.
  static func photo(chatMessageID: String, modelContext: ModelContext) -> Data? {
    let requestID = try? modelContext.fetchFirstChatMessage(id: chatMessageID)?.requestID
    return photo(requestID: requestID, modelContext: modelContext)
  }
}
