//
//  OnboardingLoginView.swift
//  Bloom
//
//  Created by Mark DiFranco on 2025-07-25.
//

import SwiftUI
import SFSafeSymbols
import AuthenticationServices
import AppUI
import TelemetryDeck
import BloomFoundation
import BloomUI

struct OnboardingLoginView: View {
  let onContinue: () -> Void

  @State private var index = 0
  @State private var authorizationState: String?
  @State private var error: Error?

  @State private var presentedSheet: AnyView?

  @State private var viewModel = ViewModel()

  var body: some View {
    Color.clear
      .overlay {
        Image(.budWilderness)
          .resizable()
          .scaledToFill()
      }
    .ignoresSafeArea()
    .animation(.default, value: index)
    .sensoryFeedback(.selection, trigger: index)
    .alert(error: $error)
    .sheet($presentedSheet)
//    .shelf {
//      shelfContent
//    }
    .onAppear {
      TelemetryDeck.signal("View Login")
    }
    .task {
      await Delay(800)
      await MainActor.run {
        presentedSheet = sheetView.asAny
      }
    }
    .task {
      while index < 1 {
        await advanceIndex()
      }
    }
  }
}

private extension OnboardingLoginView {

  var sheetView: some View {
    VStack {
      shelfContent
    }
    .padding(.horizontal)
    .padding(.top)
    .presentationDetentSelfSizing()
    .interactiveDismissDisabled()
  }

  @ViewBuilder
  var shelfContent: some View {
    DisplayAppIcon()
      .transition(.blurReplace)
      .frame(square: 80)

    Text("Create your Bloom account")
      .font(.title)
      .bold()
      .fontDesign(.rounded)

    Text("There’s no password to remember, and you can hide your email.")
      .font(.subheadline)
      .foregroundStyle(.secondary)
      .multilineTextAlignment(.center)
      .fixedSize(horizontal: false, vertical: true)

    SignInWithAppleButton(.continue,
      onRequest: { (request) in
        authorizationState = UUID().uuidString
        request.state = authorizationState
        request.requestedScopes = [.fullName, .email]
      },
      onCompletion: handleSignInResult
    )
    .signInWithAppleButtonStyle(.black)
    .frame(height: 60)
    .frame(maxWidth: 400)
    .clipShape(RoundedRectangle(cornerRadius: 17))

    HStack {
      Link("Terms of Service", destination: .termsOfService)
        .frame(height: 44)

      Text(verbatim: "•")

      Link("Privacy Policy", destination: .privacyPolicy)
        .frame(height: 44)
    }
    .foregroundStyle(.tint)
    .bold()
  }
}

private extension OnboardingLoginView {

  func advanceIndex() async {
    await Delay(1000)

    index += 1
  }

  func handleSignInResult(_ result: Result<ASAuthorization, Error>) {
    switch result {
    case .success(let authorization):
      switch authorization.credential {
      case let credential as ASAuthorizationAppleIDCredential:
        guard credential.state == authorizationState else {
          // Something fishy is going on... Just give them a generic error.
          self.error = NSError(description: "There was a problem loging in. Please try again later.")
          return
        }

        Task {
          do {
            try await viewModel.authenticate(using: credential)
            TelemetryDeck.signal("Did Log In")

            // Sync pending consent if available
            await ConsentManager.shared.syncPendingConsentIfNeeded()

            await MainActor.run {
              onContinue()
            }
          } catch {
            TelemetryDeck.errorOccurred(
              id: "OnboardingLoginView.authenticate",
              category: .thrownException,
              message: error.localizedDescription
            )
            self.error = error
          }
        }
      default:
        break
      }
    case .failure(let error):
      if let authError = error as? ASAuthorizationError {
        switch authError.code {
        case .canceled:
          return // Do nothing when the user cancels
        default:
          break
        }
      }
      self.error = error
    }
  }
}

#Preview {
  PreviewEnvironment {
    OnboardingLoginView { }
  }
}
