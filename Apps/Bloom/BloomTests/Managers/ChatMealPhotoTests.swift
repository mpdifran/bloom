import XCTest
import SwiftData
import UIKit
import DataContainer
@testable import Bloom

/// Which photo a meal logged from a chat keeps.
@MainActor
final class ChatMealPhotoTests: XCTestCase {

  private var container: ModelContainer!
  private var context: ModelContext { container.mainContext }

  override func setUp() async throws {
    container = try ModelContainer(
      for: Schema([ChatMessage.self, ChatConversation.self]),
      configurations: ModelConfiguration(isStoredInMemoryOnly: true)
    )
  }

  override func tearDown() async throws {
    container = nil
  }

  /// A photo as the chat stores one: wider than tall, 800 across.
  private func chatPhoto() throws -> Data {
    let size = CGSize(width: 800, height: 600)
    let format = UIGraphicsImageRendererFormat()
    format.scale = 1
    let image = UIGraphicsImageRenderer(size: size, format: format).image { context in
      UIColor.orange.setFill()
      context.fill(CGRect(origin: .zero, size: size))
    }
    return try XCTUnwrap(image.jpegData(compressionQuality: 0.75))
  }

  private func send(photos count: Int, requestID: String, isCurrentUser: Bool = true) throws {
    for _ in 0..<count {
      context.insert(ChatMessage(isCurrentUser: isCurrentUser, imageData: try chatPhoto(), requestID: requestID))
    }
    context.insert(ChatMessage(isCurrentUser: true, message: "Log this for lunch", requestID: requestID))
    try context.save()
  }

  func testTheOnePhotoSentWithTheRequestIsKeptAtFoodLogSize() throws {
    try send(photos: 1, requestID: "request_1")

    let data = try XCTUnwrap(ChatMealPhoto.photo(requestID: "request_1", modelContext: context))
    let image = try XCTUnwrap(UIImage(data: data))

    XCTAssertEqual(image.size.width * image.scale, 300, accuracy: 1)
    XCTAssertEqual(image.size.height * image.scale, 300, accuracy: 1)
  }

  func testNoPhotoIsKeptWhenSeveralWereSent() throws {
    try send(photos: 2, requestID: "request_1")

    XCTAssertNil(ChatMealPhoto.photo(requestID: "request_1", modelContext: context))
  }

  func testNoPhotoIsKeptWhenNoneWasSent() throws {
    try send(photos: 0, requestID: "request_1")

    XCTAssertNil(ChatMealPhoto.photo(requestID: "request_1", modelContext: context))
    XCTAssertNil(ChatMealPhoto.photo(requestID: nil, modelContext: context))
  }

  func testAPhotoFromAnotherRequestIsNotUsed() throws {
    try send(photos: 1, requestID: "request_1")
    try send(photos: 0, requestID: "request_2")

    XCTAssertNil(ChatMealPhoto.photo(requestID: "request_2", modelContext: context))
  }

  func testOnlyThePersonsOwnPhotosCount() throws {
    try send(photos: 1, requestID: "request_1", isCurrentUser: false)

    XCTAssertNil(ChatMealPhoto.photo(requestID: "request_1", modelContext: context))
  }

  func testAFoodCardFindsThePhotoOfTheRequestItAnswers() throws {
    try send(photos: 1, requestID: "request_1")
    context.insert(ChatMessage(id: "card", isCurrentUser: false, richContent: Data("{}".utf8), requestID: "request_1"))
    context.insert(ChatMessage(id: "other", isCurrentUser: false, richContent: Data("{}".utf8), requestID: "request_2"))
    try context.save()

    XCTAssertNotNil(ChatMealPhoto.photo(chatMessageID: "card", modelContext: context))
    XCTAssertNil(ChatMealPhoto.photo(chatMessageID: "other", modelContext: context))
    XCTAssertNil(ChatMealPhoto.photo(chatMessageID: "missing", modelContext: context))
  }
}
