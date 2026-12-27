//
//  ModelID+Bloom.swift
//  Bloom-Backend
//

import Foundation
import OpenAIKit

extension ModelID {

  /// The GPT-6 models Bloom uses. See "AI Model Selection & Cost Control" in ARCHITECTURE.md before
  /// adding or switching one, and add its rates to `ModelPricing.table`.
  enum GPT6 {
    /// Balanced intelligence and cost. Not in use: the step up for chat if luna falls short there.
    static let terra = ModelID(named: "gpt-6.1-terra")
    /// Cost-optimized, high-volume.
    static let luna = ModelID(named: "gpt-6-luna")
  }

  /// OpenAIKit's own `ModelID(id:)` is internal, so a model it has no constant for goes through
  /// its `Codable` conformance (a single `id` field).
  init(named id: String) {
    // Encoding a one-key string dictionary and decoding it into a one-field struct can't fail.
    // swiftlint:disable:next force_try
    self = try! JSONDecoder().decode(ModelID.self, from: try! JSONEncoder().encode(["id": id]))
  }
}
