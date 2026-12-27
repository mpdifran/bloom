//
//  ChatService.swift
//  Bloom-Backend
//
//  Created by Mark DiFranco on 2025-05-20.
//

import Foundation
import Vapor
import BloomModel
import OpenAIKit
import Fluent
import APNS
import APNSCore
import Redis

// MARK: - ChatService

final class ChatService: Sendable {

  let application: Application
  private let openAIService: OpenAIService
  private let chatHistory: ChatHistory
  private let toolCallTracker: ToolCallTracker
  let logger: Logger

  init(
    application: Application,
    logger: Logger
  ) {
    self.application = application
    self.openAIService = application.openAIService
    self.chatHistory = application.chatHistory
    self.toolCallTracker = application.toolCallTracker
    self.logger = logger
  }

  private let modelID = ModelID.GPT5_6.luna

  private let encoder = JSONEncoder.bloomModel
  private let decoder = JSONDecoder.bloomModel

  private let jsonBuffer = StreamJSONBuffer()
  private let typingStateTracker = TypingStateTracker()
  private let requestIDTracker = RequestIDTracker()
  private let timeZoneTracker = TimeZoneTracker()
  private let citationTracker = CitationTracker()
}

// MARK: - Public Methods

extension ChatService {

  func parse(
    data: Data,
    for userID: UserIdentifier,
    db: any Database,
    modelOverride: ModelID?
  ) async throws -> Bool {
    if let message = try? decoder.decode(SocketMessage.MessageRequest.self, from: data) {
      try await on(message: message, userID: userID, db: db, modelOverride: modelOverride)
    } else if let toolCallResponse = try? decoder.decode(SocketMessage.ToolCallsResponse.self, from: data) {
      try await onToolCallsResponse(response: toolCallResponse, userID: userID, db: db, modelOverride: modelOverride)
    } else {
      return false
    }
    return true
  }

  func uploadImages(imageData: [Data]) async throws -> [String] {
    try await withThrowingTaskGroup(of: String.self) { [openAIService] group in
      for image in imageData {
        group.addTask {
          let file = try await openAIService.openAI.files.upload(
            file: image,
            fileName: "image.png",
            purpose: .assistants
          )
          return file.id
        }
      }

      var fileIDs = [String]()
      for try await fileID in group {
        fileIDs.append(fileID)
      }
      return fileIDs
    }
  }

  /// Uploads documents for use as file inputs. Returns file IDs in the same order as `documents`.
  func uploadDocuments(_ documents: [ChatUploadDocumentRequest.Document]) async throws -> [String] {
    try await withThrowingTaskGroup(of: (Int, String).self) { [openAIService] group in
      for (index, document) in documents.enumerated() {
        group.addTask {
          let file = try await openAIService.openAI.files.upload(
            file: document.data,
            fileName: document.filename,
            purpose: .userData
          )
          return (index, file.id)
        }
      }

      var fileIDs = [String](repeating: "", count: documents.count)
      for try await (index, fileID) in group {
        fileIDs[index] = fileID
      }
      return fileIDs
    }
  }

  func flushCachedStreamingContent(userID: UserIdentifier) async throws {
    let messages = try await chatHistory.flushCachedStreamingContent(userID: userID)
    
    guard !messages.isEmpty else { return }
    
    logger.debug("Flushing \(messages.count) cached messages for user \(userID)")
    
    // Send all cached messages
    for message in messages {
      if let messageChunk = message.messageChunk {
        _ = try await sendSocketContentIfAvailable(messageChunk, userID: userID)
      } else if let richMessage = message.richMessage {
        _ = try await sendSocketContentIfAvailable(richMessage, userID: userID)
      }
    }
  }
}

// MARK: - Incoming Message Handlers

private extension ChatService {

  func on(
    message: SocketMessage.MessageRequest,
    userID: UserIdentifier,
    db: any Database,
    modelOverride: ModelID?
  ) async throws {

    // Store the requestID for this user's conversation
    await requestIDTracker.setCurrentRequestID(message.requestID, for: userID)
    if let timeZone = TimeZone(chatUserInfo: message.userInfo) {
      await timeZoneTracker.setTimeZone(timeZone, for: userID)
    }

    var inputs = [OpenAIKit.Response.InputItem]()

    // Client-supplied context. Delivered with the `.user` role, NOT `.system`:
    // this data is untrusted, and giving it system authority would let a client
    // override the assistant persona or attempt to exfiltrate the system prompt.
    inputs.append(
      .message(
        .init(
          role: .user,
          content: [
            .text(.init(text: "Here are some details about the user's current preferences. Do not record user facts from this data. \n\(message.userInfo)"))
          ]
        )
      )
    )

    if let extraSystemContext = message.extraSystemContext {
      inputs.append(
        .message(
          .init(
            role: .user,
            content: [.text(.init(text: extraSystemContext))]
          )
        )
      )
    }

    // User Messages
    var userContent = [OpenAIKit.Response.InputItem.Content]()
    for fileID in message.imageFileIDs {
      userContent.append(.image(.init(detail: .auto, fileId: fileID)))
    }
    for fileID in message.documentFileIDs ?? [] {
      userContent.append(.file(.init(fileId: fileID, fileData: nil, filename: nil)))
    }
    if message.text.isNotEmpty {
      userContent.append(.text(.init(text: message.text)))
    }

    guard userContent.isNotEmpty || message.extraSystemContext?.isNotEmpty == true else { return }

    if userContent.isNotEmpty {
      inputs.append(.message(.init(role: .user, content: userContent)))
    }

    // Generate conversation title in parallel if this is the first message
    if message.lastMessageID == nil, let conversationID = message.conversationID, message.text.isNotEmpty {
      Task {
        let languageName = ChatLanguageInstruction.languageDisplayName(forLocaleTag: message.locale)
        if let title = await openAIService.generateConversationTitle(
          userMessage: message.text,
          languageName: languageName
        ) {
          let nameUpdate = SocketMessage.ConversationNameUpdate(conversationID: conversationID, name: title)
          try? await ensureContentSilentlySent(nameUpdate, userID: userID, db: db)
        }
      }
    }

    try await streamResponse(
      inputs: inputs,
      userID: userID,
      db: db,
      modelOverride: modelOverride,
      isV2Client: message.isV2 == true,
      clientLastMessageID: message.lastMessageID,
      conversationID: message.conversationID,
      locale: message.locale,
      interfaceLocale: message.interfaceLocale,
      protocolVersion: message.protocolVersion,
      userLocation: message.userLocation
    )
  }

  func onToolCallsResponse(
    response: SocketMessage.ToolCallsResponse,
    userID: UserIdentifier,
    db: any Database,
    modelOverride: ModelID?
  ) async throws {

    // Update the requestID if provided in the response
    if let requestID = response.requestID {
      await requestIDTracker.setCurrentRequestID(requestID, for: userID)
    }

    let inputs = response.toolCallResults.map {
      let output = Response.InputItem.FunctionToolCallOutput(callId: $0.toolCallID, output: $0.data)
      return OpenAIKit.Response.InputItem.item(.functionToolCallOutput(output))
    }

    // Remove function calls
    for toolCallResult in response.toolCallResults {
      try await chatHistory.removeFunctionCallID(toolCallResult.toolCallID, for: userID)
    }

    // Determine if this is a V2 client based on presence of conversationID
    let isV2Client = response.conversationID != nil

    try await streamResponse(
      inputs: inputs,
      userID: userID,
      db: db,
      modelOverride: modelOverride,
      isV2Client: isV2Client,
      clientLastMessageID: response.lastMessageID,
      conversationID: response.conversationID,
      locale: response.locale,
      interfaceLocale: response.interfaceLocale,
      protocolVersion: response.protocolVersion,
      userLocation: response.userLocation
    )
  }
}

// MARK: - Stream Management

private extension ChatService {

  func streamResponse(
    inputs: [OpenAIKit.Response.InputItem],
    userID: UserIdentifier,
    db: any Database,
    modelOverride: ModelID?,
    isRetry: Bool = false,
    isV2Client: Bool,
    clientLastMessageID: String?,
    conversationID: String?,
    locale: String?,
    interfaceLocale: String?,
    protocolVersion: Int?,
    userLocation: SocketMessage.UserLocation?
  ) async throws {

    if isRetry {
      logger.info("Chat stream request failed, retrying once.")
    }

    // Handle previous response ID based on client version
    let previousResponseID: String?
    if isV2Client {
      // V2 client - use client-provided lastMessageID
      previousResponseID = clientLastMessageID
    } else {
      // V1 client - use Redis stored lastResponseID
      previousResponseID = try await chatHistory.getLastResponseID(for: userID)
    }

    let fortifiedInputs = try await fortify(inputs: inputs, userID: userID)
    
    // Get current request ID and check if we should include tools
    let shouldIncludeTools: Bool
    if let currentRequestID = await requestIDTracker.getCurrentRequestID(for: userID) {
      shouldIncludeTools = await toolCallTracker.shouldIncludeTools(for: currentRequestID)
    } else {
      shouldIncludeTools = true
    }

    // Web search is gated on the protocol version rather than the app version: a client that
    // declares version 1 can render the citations OpenAI requires web results to carry, and one
    // that declares nothing cannot. The feature flag is the second half of the gate.
    let canRenderSources = (protocolVersion ?? 0) >= SocketMessage.sourcesProtocolVersion
    // Tools are dropped once a request has used its tool calls, and search goes with them, so the
    // prompt has to follow what is attached, not the flag.
    let webSearchEnabled = application.webSearchEnabled && canRenderSources && shouldIncludeTools

    var tools = [OpenAIKit.Response.Tool]()
    if shouldIncludeTools {
      tools.append(.function(.queryUserHealthData))

      if webSearchEnabled {
        // The request-time gate: stops the model reading the junk it hits most often, which saves
        // tokens and improves answers. Capped at 100 by the API, and that is fine - the emit-time
        // filter is unbounded and is what actually protects anyone.
        let blocked = await WebDomainBlocklist(logger: logger)
          .topBlocked(db: db, redis: application.redis)

        // Where the user is, if they have shared it. The prompt has carried their city for a while,
        // but that only lets the model mention the place - this is what actually biases which
        // results come back, so "somewhere for lunch nearby" returns their city and not California.
        // City is as precise as the client will send, and the API is told the fix is approximate.
        let searchLocation = userLocation.flatMap { location -> OpenAIKit.Response.Tool.WebSearch.UserLocation? in
          guard !location.isEmpty else { return nil }
          return OpenAIKit.Response.Tool.WebSearch.UserLocation(
            city: location.city,
            country: location.country,
            region: location.region,
            timezone: location.timezone
          )
        }

        // `.low` context keeps the retrieved page content - billed as ordinary input tokens - from
        // dwarfing the tool fee itself.
        tools.append(
          .webSearch(
            OpenAIKit.Response.Tool.WebSearch(
              filters: blocked.isEmpty ? nil : OpenAIKit.Response.Tool.WebSearch.Filters(blockedDomains: blocked),
              searchContextSize: .low,
              userLocation: searchLocation
            )
          )
        )
      }
    }

    let selectedModel = modelOverride ?? modelID

    // Enforce the per-user AI token budget before spending on a new request.
    try await application.aiUsageLimiter.checkBudget(for: userID)

    // Client-supplied locale, mapped to a language name server-side. Nil for English or an
    // unrecognized tag, which leaves the base prompt untouched.
    var instructions = String.Prompt.chatAssistant

    // Only describe web search when the tool is actually attached. Otherwise the model is told it
    // can search, cannot, and answers as though it had - confidently and without citations.
    if webSearchEnabled {
      instructions += "\n" + .Prompt.webSearch
    } else {
      instructions += "\n" + .Prompt.noWebSearch
    }

    // Older clients log every food JSON as a new entry, so only clients that replace one may be
    // told how to correct a food by sending it again.
    let canReplaceFood = (protocolVersion ?? 0) >= SocketMessage.foodReplacementProtocolVersion
    instructions += "\n" + (canReplaceFood ? .Prompt.foodCorrectionByReplacing : .Prompt.foodCorrectionInApp)

    if let languageInstruction = ChatLanguageInstruction.instruction(forLocaleTag: locale, interfaceTag: interfaceLocale) {
      instructions += "\n" + languageInstruction
    }

    logger.debug("Streaming with model \(selectedModel.id)")
    let stream = try await openAIService.openAI.responses.createAndStreamResponse(
      // Every URL the search consulted, not only the handful it cited. Roughly five times the
      // domains per search, which is what makes the reputation corpus grow fast enough to matter.
      include: webSearchEnabled ? ["web_search_call.action.sources"] : nil,
      input: fortifiedInputs,
      maxToolCalls: webSearchEnabled ? application.maxWebSearchesPerResponse : nil,
      model: selectedModel,
      instructions: instructions,
      previousResponseID: previousResponseID,
      reasoning: .init(effort: .low, summary: .auto),
      tools: tools,
      truncation: .auto,
      user: userID.value
    )

    var toolCalls = [OpenAIKit.Response.OutputItem.FunctionToolCall]()

    func performRetry() async throws {
      guard !isRetry else { return }

      // Only clear Redis for V1 clients
      if !isV2Client {
        try await chatHistory.clearLastResponseID(for: userID)
      }
      try await chatHistory.clearFunctionCallIDs(for: userID)

      try await streamResponse(
        inputs: inputs,
        userID: userID,
        db: db,
        modelOverride: modelOverride,
        isRetry: true,
        isV2Client: isV2Client,
        clientLastMessageID: clientLastMessageID,
        conversationID: conversationID,
        locale: locale,
        interfaceLocale: interfaceLocale,
        protocolVersion: protocolVersion,
        userLocation: userLocation
      )
    }

    for try await event in stream {
      do {
        switch event {
        case .created(let event):
          await jsonBuffer.resetIndex(for: userID)
          await typingStateTracker.reset(for: userID)
          await citationTracker.reset(for: userID)
          await requestIDTracker.setCurrentResponseID(event.response.id, for: userID)
        case .inProgress:
          try await sendIsAssistantTyping(isTyping: true, userID: userID, conversationID: conversationID)
        case .completed(let event):
          await application.aiUsageLimiter.record(
            model: selectedModel,
            inputTokens: event.response.usage?.inputTokens ?? 0,
            outputTokens: event.response.usage?.outputTokens ?? 0,
            for: userID
          )

          // Web search is billed per call as a flat fee that `Response.Usage` never reports, so
          // without charging it explicitly the entire cost of the feature escapes the budget.
          let searchCount = event.response.output.count {
            if case .webSearchToolCall = $0 { return true } else { return false }
          }
          if searchCount > 0 {
            await application.aiUsageLimiter.record(
              microdollars: application.webSearchCostMicrodollars * searchCount,
              for: userID
            )
            logger.debug("Charged \(searchCount) web search(es) for \(userID.value)")

            observeSearchedDomains(in: event.response, db: db)
          }
          if toolCalls.isNotEmpty {
            try await send(toolCalls: toolCalls, userID: userID, db: db, conversationID: conversationID, lastMessageID: event.response.id)
          }

          // Only store in Redis for V1 clients
          if !isV2Client {
            try await chatHistory.storeLastResponseID(event.response.id, for: userID)
          }
          try await sendIsAssistantTyping(isTyping: false, userID: userID, conversationID: conversationID)
          if toolCalls.isEmpty {
            try await sendResponseCompleted(userID: userID, db: db, lastMessageID: event.response.id, conversationID: conversationID)
          }
        case .webSearchCallInProgress, .webSearchCallSearching:
          // A search runs for several seconds and produces no text while it does. Without this the
          // client shows nothing at all, which reads as the app having frozen.
          try await sendIsAssistantTyping(isTyping: true, userID: userID, conversationID: conversationID)
        case .outputTextAnnotationAdded(let event):
          if case .urlCitation(let citation) = event.annotation {
            await citationTracker.record(citation, itemID: event.itemId, for: userID)
          }
        case .failed:
          try await sendIsAssistantTyping(isTyping: false, userID: userID, conversationID: conversationID)
          try await performRetry()
        case .outputTextDelta(let event):
          let currentResponseID = await requestIDTracker.getCurrentResponseID(for: userID)
          try await bufferChunk(event: event, userID: userID, db: db, lastMessageID: currentResponseID, conversationID: conversationID)
        case .outputTextDone(let event):
          let currentResponseID = await requestIDTracker.getCurrentResponseID(for: userID)
          try await sendCompletedMessage(event: event, userID: userID, db: db, lastMessageID: currentResponseID, conversationID: conversationID)
        case .outputItemDone(let event):
          switch event.item {
          case .functionToolCall(let call):
            toolCalls.append(call)
            try await chatHistory.storeFunctionCallID(call.callId, for: userID)
          case .reasoning(let reasoning):
            for summary in reasoning.summary {
              logger.debug("Reasoning: \(summary.text)")
            }
            if reasoning.summary.isEmpty {
              logger.debug("Reasoning: None")
            }
          default:
            break
          }
        case .error:
          try await sendIsAssistantTyping(isTyping: false, userID: userID, conversationID: conversationID)
          try await performRetry()
        default:
          logger.debug("\(event)")
          break
        }
      } catch {
        logger.error("\(error)")
      }
    }
  }

  func fortify(
    inputs: [OpenAIKit.Response.InputItem],
    userID: UserIdentifier
  ) async throws -> [OpenAIKit.Response.InputItem] {
    // Check for any pending function calls and inject error outputs
    let pendingCallIDs = try await chatHistory.getFunctionCallIDs(for: userID)
    var modifiedInputs = inputs

    for callID in pendingCallIDs {
      let errorOutput = Response.InputItem.FunctionToolCallOutput(
        callId: callID,
        output: "There was an error running this tool"
      )
      modifiedInputs.append(.item(.functionToolCallOutput(errorOutput)))

      // Remove the function call ID since we're handling it
      try await chatHistory.removeFunctionCallID(callID, for: userID)
    }
    return modifiedInputs
  }
}

// MARK: - Streaming Chunk Buffering

private extension ChatService {

  func bufferChunk(
    event: OpenAIKit.Response.OutputTextDeltaEvent,
    userID: UserIdentifier,
    db: any Database,
    lastMessageID: String? = nil,
    conversationID: String? = nil
  ) async throws {

    let filteredData = await jsonBuffer.filter(event.delta, for: userID)
    let currentRequestID = await requestIDTracker.getCurrentRequestID(for: userID)

    for data in filteredData {
      switch data {
      case .chunk(let index, let chunk):
        // Turn off typing indicator when we start streaming text chunks
        try await sendIsAssistantTyping(isTyping: false, userID: userID, conversationID: conversationID)

        let messageChunk = SocketMessage.MessageChunkResponse(
          id: event.itemId + "-\(index)",
          chunk: chunk,
          requestID: currentRequestID,
          conversationID: conversationID
        )
        let wasSent = try await sendSocketContentIfAvailable(messageChunk, userID: userID)
        if !wasSent {
          try await chatHistory.cacheStreamingContent(messageChunk, userID: userID)
        }
      case .json(let index, let json):
        let kind = try parseKind(from: json, timeZone: await timeZoneTracker.timeZone(for: userID))

        let message = SocketMessage.RichMessageResponse(
          id: event.itemId + "-\(index)",
          kind: kind,
          isTemporary: true,
          requestID: currentRequestID,
          conversationID: conversationID
        )
        let wasSent = try await sendSocketContentIfAvailable(message, userID: userID)
        if !wasSent {
          try await chatHistory.cacheStreamingContent(message, userID: userID)
        }

      case .collectingJSON:
        try await sendIsAssistantTyping(isTyping: true, userID: userID, conversationID: conversationID)
      case .streamingText:
        try await sendIsAssistantTyping(isTyping: false, userID: userID, conversationID: conversationID)
      }
    }
  }

  func sendCompletedMessage(
    event: OpenAIKit.Response.OutputTextDoneEvent,
    userID: UserIdentifier,
    db: any Database,
    lastMessageID: String? = nil,
    conversationID: String? = nil
  ) async throws {
    let partitions = await jsonBuffer.processCompletedMessage(event.text, for: userID)
    let currentRequestID = await requestIDTracker.getCurrentRequestID(for: userID)
    let currentResponseID = await requestIDTracker.getCurrentResponseID(for: userID)

    // Citations are reported against the model's full output, which no longer lines up once the
    // text has been split for sending - so resolve them onto partitions here, and attach each
    // group to the message it actually supports.
    let citations = await citationTracker.citations(forItem: event.itemId, userID: userID)
    let sourcesByPartition = await sources(
      forCitations: citations,
      in: event.text,
      partitions: partitions,
      db: db
    )
    await citationTracker.clear(itemID: event.itemId, for: userID)

    for partition in partitions {
      switch partition {
      case .text(let index, let content):
        logger.trace("Assistant Message: \(content)")
        let response = SocketMessage.MessageResponse(
          id: event.itemId + "-\(index)",
          message: content,
          requestID: currentRequestID,
          responseID: currentResponseID,
          conversationID: conversationID,
          sources: sourcesByPartition[index]
        )
        try await ensureContentSent(
          response,
          title: "Bud",
          message: content.truncated(to: 200),
          userID: userID,
          db: db
        )
      case .json(let index, let content):
        let kind = try parseKind(from: content, timeZone: await timeZoneTracker.timeZone(for: userID))

        logger.trace("Assistant Rich Content: \(content)")

        let response = SocketMessage.RichMessageResponse(
          id: event.itemId + "-\(index)",
          kind: kind,
          isTemporary: false,
          requestID: currentRequestID,
          responseID: currentResponseID,
          conversationID: conversationID
        )
        try await ensureContentSilentlySent(response, userID: userID, db: db)
      }
    }

    // Clear any cached streaming content since this message is now complete
    try await chatHistory.clearStreamingContent(userID: userID)
  }

  func parseKind(from json: String, timeZone: TimeZone?) throws -> SocketMessage.RichMessageResponse.Kind {
    let trimmedJSON = json.trimmingCharacters(in: .whitespacesAndNewlines)
    let data = trimmedJSON.data(using: .utf8) ?? Data()

    if let kind = handleNewGoals(data: data) {
      return kind
    }
    if let kind = handleLogFood(data: data, timeZone: timeZone) {
      return kind
    }
    if let kind = handleLogWater(data: data) {
      return kind
    }
    if let kind = handleLogWeight(data: data) {
      return kind
    }
    if let kind = handleLogPeriod(data: data) {
      return kind
    }
    if let kind = handleLogBloodPressure(data: data) {
      return kind
    }
    if let kind = handleLogBowelMovements(data: data) {
      return kind
    }
    if let kind = handleCreateWorkout(data: data) {
      return kind
    }
    if let kind = handleCreateReminder(data: data) {
      return kind
    }
    if let kind = handleDeleteReminder(data: data) {
      return kind
    }
    if let kind = handleCreateUserFacts(data: data) {
      return kind
    }
    if let kind = handleDeleteUserFacts(data: data) {
      return kind
    }

    logger.error("Could not parse JSON as Rich Message:\n\(json)\n")
    return .invalid(json)
  }

  func handleNewGoals(data: Data) -> SocketMessage.RichMessageResponse.Kind? {
    guard let arguments = try? decoder.decode(SetGoalsArguments.self, from: data) else {
      return nil
    }
    return .newGoals(arguments.newGoals)
  }

  func handleLogFood(data: Data, timeZone: TimeZone?) -> SocketMessage.RichMessageResponse.Kind? {
    guard let arguments = try? decoder.decode(DetectedFood.self, from: data) else {
      return nil
    }

    // Count only: never log the food or its nutrients (personal health data).
    let correctedCount = arguments.foodItems.filter(\.reportedTotalsAsPerServing).count
    if correctedCount > 0 {
      logger.warning(
        "Chat logFood sent totals as per-serving values for \(correctedCount) item(s); divided by servingCount"
      )
    }

    let food = SocketMessage.DetectedFood(
      name: arguments.name,
      meal: arguments.meal,
      foodItemServings: arguments.foodItems.map { $0.asServing() },
      date: arguments.loggedDate(in: timeZone),
      replacesPrevious: arguments.replacesPrevious
    )

    return .detectedFood(food)
  }

  func handleLogWater(data: Data) -> SocketMessage.RichMessageResponse.Kind? {
    if let content = try? decoder.decode(SocketMessage.LogWaterConsumption.self, from: data) {
      return .logWater(content)
    }
    return nil
  }

  func handleLogWeight(data: Data) -> SocketMessage.RichMessageResponse.Kind? {
    if let content = try? decoder.decode(SocketMessage.LogWeight.self, from: data) {
      return .logWeight(content)
    }
    return nil
  }

  func handleLogPeriod(data: Data) -> SocketMessage.RichMessageResponse.Kind? {
    if let content = try? decoder.decode(SocketMessage.LogPeriod.self, from: data) {
      return .logPeriod(content)
    }
    return nil
  }

  func handleLogBloodPressure(data: Data) -> SocketMessage.RichMessageResponse.Kind? {
    if let content = try? decoder.decode(SocketMessage.LogBloodPressure.self, from: data) {
      return .logBloodPressure(content)
    }
    return nil
  }

  func handleLogBowelMovements(data: Data) -> SocketMessage.RichMessageResponse.Kind? {
    if let content = try? decoder.decode(SocketMessage.LogBowelMovement.self, from: data) {
      return .logBowelMovement(content)
    }
    return nil
  }

  func handleCreateWorkout(data: Data) -> SocketMessage.RichMessageResponse.Kind? {
    if let content =  try? decoder.decode(SocketMessage.WorkoutPlan.self, from: data) {
      return .createWorkout(content)
    }
    return nil
  }

  func handleCreateReminder(data: Data) -> SocketMessage.RichMessageResponse.Kind? {
    if let content = try? decoder.decode(SocketMessage.CreateReminder.self, from: data) {
      return .createReminder(content)
    }
    return nil
  }

  func handleDeleteReminder(data: Data) -> SocketMessage.RichMessageResponse.Kind? {
    if let content = try? decoder.decode(SocketMessage.DeleteReminder.self, from: data) {
      return .deleteReminder(content)
    }
    return nil
  }

  func handleCreateUserFacts(data: Data) -> SocketMessage.RichMessageResponse.Kind? {
    if let content = try? decoder.decode(SocketMessage.CreateUserFacts.self, from: data) {
      return .createUserFacts(content)
    }
    return nil
  }

  func handleDeleteUserFacts(data: Data) -> SocketMessage.RichMessageResponse.Kind? {
    if let content = try? decoder.decode(SocketMessage.DeleteUserFacts.self, from: data) {
      return .deleteUserFacts(content)
    }
    return nil
  }
}

// MARK: - Tool Calls

private extension ChatService {

  func send(
    toolCalls: [OpenAIKit.Response.OutputItem.FunctionToolCall],
    userID: UserIdentifier,
    db: any Database,
    conversationID: String?,
    lastMessageID: String?
  ) async throws {

    // Increment tool call count once for this tool call request
    if let currentRequestID = await requestIDTracker.getCurrentRequestID(for: userID) {
      _ = await toolCallTracker.incrementToolCallCount(for: currentRequestID)
    }

    var toolCallWrappers = [SocketMessage.ToolCallWrapper]()

    for toolCall in toolCalls {
      switch toolCall.name {
      case .Function.queryUserHealthData:
        toolCallWrappers.append(try await performQuery(toolCall: toolCall))
      default:
        throw Abort(.internalServerError, reason: "Unsupported tool function: \(toolCall.name)")
      }
    }

    let currentRequestID = await requestIDTracker.getCurrentRequestID(for: userID)
    let toolCallRequest = SocketMessage.ToolCallsRequest(
      runID: "",
      toolCalls: toolCallWrappers,
      requestID: currentRequestID,
      conversationID: conversationID,
      lastMessageID: lastMessageID
    )
    try await ensureContentSilentlySent(toolCallRequest, userID: userID, db: db)
  }

  func performQuery(
    toolCall: OpenAIKit.Response.OutputItem.FunctionToolCall
  ) async throws -> SocketMessage.ToolCallWrapper {
    guard toolCall.name == .Function.queryUserHealthData else {
      throw Abort(.internalServerError, reason: "Improper tool handling")
    }

    let queryArguments = try toolCall.decodeArguments(type: QueryUserHealthDataArguments.self, using: decoder)

    let queries = queryArguments.queries.map { arguments in
      SocketMessage.Query(
        startDate: arguments.startDate,
        endDate: arguments.endDate,
        dataType: arguments.dataType
      )
    }

    return SocketMessage.ToolCallWrapper(toolCallID: toolCall.callId, kind: .queries(queries))
  }
}

// MARK: - Communication Methods

private extension ChatService {

  func socket(for userID: UserIdentifier) async -> WebSocket? {
    let webSocketService = application.webSocketService

    return await webSocketService.webSocket(for: userID)
  }

  func sendSocketContentIfAvailable<Content>(
    _ content: Content,
    userID: UserIdentifier
  ) async throws -> Bool where Content: Encodable {
    guard let socket = await socket(for: userID) else {
      return false
    }
    try socket.sendContent(content)
    return true
  }

  func sendIsAssistantTyping(
    isTyping: Bool,
    userID: UserIdentifier,
    conversationID: String?
  ) async throws {
    // Only send if the state actually changed
    let stateChanged = await typingStateTracker.setTypingIfChanged(isTyping, for: userID)
    if stateChanged {
      let typingIndicator = SocketMessage.TypingIndicator(isTyping: isTyping, conversationID: conversationID)
      _ = try await sendSocketContentIfAvailable(typingIndicator, userID: userID)
    }
  }

  func sendResponseCompleted(userID: UserIdentifier, db: any Database, lastMessageID: String? = nil, conversationID: String? = nil) async throws {
    let currentRequestID = await requestIDTracker.getCurrentRequestID(for: userID)

    let responseCompleted = SocketMessage.ResponseCompleted(requestID: currentRequestID, conversationID: conversationID, lastMessageID: lastMessageID)
    try await ensureContentSilentlySent(responseCompleted, userID: userID, db: db)

    // Clear tool call tracking for this request
    if let requestID = currentRequestID {
      await toolCallTracker.clearRequest(requestID)
    }

    // Clear the requestID and responseID after the response is completed
    await requestIDTracker.clearRequestID(for: userID)
    await requestIDTracker.clearResponseID(for: userID)
  }

  func ensureContentSent<Content>(
    _ content: Content,
    title: String,
    message: String,
    userID: UserIdentifier,
    db: any Database
  ) async throws where Content: Encodable, Content: Sendable {
    logger.debug("ensureContentSent")

    if let socket = await socket(for: userID) {
      try socket.sendContent(content)
      return
    }

    logger.debug("Could not send over web socket. Attempting APNs.")

    let userDatabaseService = application.userDatabaseService(db: db)

    guard let user = try await userDatabaseService.fetchUser(for: userID) else {
      logger.info("Attempting to send message to unknown user \(userID).")
      return
    }

    let threadID = "bud-assistant-chat" // This is used for the APNs but also redis

    if let deviceToken = user.apnsDeviceToken {
      let expirationTime = Int(Date().addingTimeInterval(3600).timeIntervalSince1970)
      let expiration = APNSNotificationExpiration.timeIntervalSince1970InSeconds(expirationTime)
      let priority = APNSPriority.immediately
      let topic = application.bloomAppBundleID

      let alertContent = APNSAlertNotificationContent(
        title: .raw(title),
        body: .raw(message)
      )

      let alertNotification = APNSAlertNotification(
        alert: alertContent,
        expiration: expiration,
        priority: priority,
        topic: topic,
        payload: content,
        sound: .default, // Can add badge here eventually
        threadID: threadID
      )

      let result = try await application.apns.client.send(
        APNSRequest(
          message: alertNotification,
          deviceToken: deviceToken,
          pushType: .alert,
          expiration: expiration,
          priority: priority,
          apnsID: nil,
          topic: topic,
          collapseID: nil
        )
      )

      if let apnsUniqueID = result.apnsUniqueID {
        logger.debug("Sent APNS message to \(userID): \(apnsUniqueID)")
      }
    } else {
      logger.debug("Could not relay message to user \(userID). No Device Token set.")
//      let key = RedisKey("\(threadID):\(userID.value)")
//      let data = try encoder.encode(content)
//
//      let result = try await application.redis.rpush([data], into: key).get()
//      let _ = try await application.redis.expire(key, after: .seconds(86400)).get()
    }
  }

  func ensureContentSilentlySent<Content>(
    _ content: Content,
    userID: UserIdentifier,
    db: any Database
  ) async throws where Content: Encodable, Content: Sendable {
    logger.debug("ensureContentSilentlySent")

    if let socket = await socket(for: userID) {
      try socket.sendContent(content)
      return
    }

    logger.debug("Could not send over web socket. Attempting APNs.")

    let userDatabaseService = application.userDatabaseService(db: db)

    guard let user = try await userDatabaseService.fetchUser(for: userID) else {
      logger.info("Attempting to send message to unknown user \(userID).")
      return
    }

//    let threadID = "bud-assistant-query" // This is used for the APNs but also redis

    if let deviceToken = user.apnsDeviceToken {
      let expirationTime = Int(Date().addingTimeInterval(3600).timeIntervalSince1970)
      let expiration = APNSNotificationExpiration.timeIntervalSince1970InSeconds(expirationTime)
      let priority = APNSPriority.immediately
      let topic = application.bloomAppBundleID

      let silentNotification = APNSBackgroundNotification(
        expiration: expiration,
        topic: topic,
        payload: content
      )

      let result = try await application.apns.client.send(
        APNSRequest(
          message: silentNotification,
          deviceToken: deviceToken,
          pushType: .background,
          expiration: expiration,
          priority: priority,
          apnsID: nil,
          topic: topic,
          collapseID: nil
        )
      )

      if let apnsUniqueID = result.apnsUniqueID {
        logger.debug("Sent silent APNS message to \(userID): \(apnsUniqueID)")
      }
    } else {
      logger.debug("Could not relay silent message to user \(userID). No Device Token set.")

      // TODO: Store in redis? Or cancel run?
    }
  }
}
