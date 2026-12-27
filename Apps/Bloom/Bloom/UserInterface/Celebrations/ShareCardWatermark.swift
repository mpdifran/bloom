//
//  ShareCardWatermark.swift
//  Bloom
//

import SwiftUI

/// The strip under a card made for sharing, saying where it came from. It goes on black.
struct ShareCardWatermark: View {
  var body: some View {
    HStack(spacing: 4) {
      Image(ThemeController.shared.theme.appIcon)
        .resizable()
        .aspectRatio(contentMode: .fit)
        .frame(width: 20, height: 20)
        .clipShape(RoundedRectangle(cornerRadius: 4))
      Text("Bloom Health")
        .bold()
        .font(.caption)
        .fontDesign(.rounded)
        .foregroundStyle(.white)
    }
    .padding(.vertical, 8)
  }
}
