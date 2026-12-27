//
//  ModelContext+ChatMessage.swift
//  Bloom
//
//  Created by Mark DiFranco on 2025-04-13.
//

import SwiftData

public extension ModelContext {

  func fetchFirstChatMessage(id: String) throws -> ChatMessage? {
    let descriptor = FetchDescriptor<ChatMessage>(
      predicate: #Predicate<ChatMessage> { model in
        model.id == id
      }
    )
    return try fetch(descriptor).first
  }

  /// The photo the user sent with a request, when they sent exactly one. With several, which of
  /// them shows the food can't be told, so none is returned.
  func fetchOnlyChatPhoto(requestID: String?) throws -> Data? {
    guard let requestID else { return nil }

    // `imageData` is stored outside the database, so it is filtered here rather than in the predicate.
    let descriptor = FetchDescriptor<ChatMessage>(
      predicate: #Predicate<ChatMessage> { model in
        model.requestID == requestID && model.isCurrentUser
      }
    )
    let photos = try fetch(descriptor).compactMap(\.imageData)
    return photos.count == 1 ? photos.first : nil
  }

  func markChatMessageActionTaken(id: String, hasPerformedAction: Bool) throws {
    guard let chatMessage = try fetchFirstChatMessage(id: id) else { return }

    chatMessage.hasPerformedAction = hasPerformedAction

    try save()
  }

  func storeDBID(id: String, dbID: String) throws {
    guard let chatMessage = try fetchFirstChatMessage(id: id) else { return }

    chatMessage.dbID = dbID

    try save()
  }
}
