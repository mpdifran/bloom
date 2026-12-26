//
//  SignInView.swift
//  Bloom
//
//  Created by Mark DiFranco on 2025-07-25.
//

import SwiftUI
import AuthenticationServices
import AppUI
import TelemetryDeck
import BloomFoundation
import BloomUI
import CoreNetwork

/// The sheet that asks for an account, shown when someone uses something that needs one. Present it
/// through `SignInIfNeeded`, `SignedInAction` or `EntitledAction`.
struct SignInView: View {
  let reason: SignInReason
  /// Called once, when the sheet has gone, with whether the user is signed in.
  let onDismiss: (Bool) -> Void

  @State private var authorizationState: String?
  @State private var error: Error?
  @State private var hasCalledOnDismiss = false
  @State private var viewModel = ViewModel()

  @Environment(\.dismiss) private var dismiss

  var body: some View {
    VStack {
      DisplayAppIcon()
        .frame(square: 80)

      Text("Create your Bloom account")
        .font(.title)
        .bold()
        .fontDesign(.rounded)
        .multilineTextAlignment(.center)
        .fixedSize(horizontal: false, vertical: true)

      Text(reason.explanation)
        .font(.headline)
        .fontDesign(.rounded)
        .multilineTextAlignment(.center)
        .fixedSize(horizontal: false, vertical: true)

      Text("There’s no password to remember, and you can hide your email.")
        .font(.subheadline)
        .foregroundStyle(.secondary)
        .multilineTextAlignment(.center)
        .fixedSize(horizontal: false, vertical: true)
        .padding(.bottom, 8)

      signInButton

      Button {
        dismiss()
      } label: {
        Text("Not Now")
          .bold()
          .frame(minHeight: 44)
      }

      legalLinks
    }
    .padding(.horizontal)
    .padding(.top, 30)
    .disabled(viewModel.isAuthenticating)
    .presentationDetentSelfSizing()
    .presentationDragIndicator(.visible)
    .interactiveDismissDisabled(viewModel.isAuthenticating)
    .alert(error: $error)
    .onAppear {
      TelemetryDeck.signal("View Login", parameters: ["reason": reason.rawValue])
    }
    .onDisappear {
      guard !hasCalledOnDismiss else { return }

      hasCalledOnDismiss = true
      onDismiss(AuthTokenManager.shared.isAuthenticated)
    }
  }
}

private extension SignInView {

  @ViewBuilder
  var signInButton: some View {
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
    .opacity(viewModel.isAuthenticating ? 0 : 1)
    .overlay {
      if viewModel.isAuthenticating {
        ProgressView()
      }
    }

    #if DEBUG && targetEnvironment(simulator)
    if UserController.simulatorSignInToken != nil {
      Button {
        signIn { try await UserController.shared.signInWithSimulatorToken() }
      } label: {
        Text(verbatim: "Use Simulator Account")
      }
    }
    #endif
  }

  var legalLinks: some View {
    HStack {
      Link("Terms of Service", destination: .termsOfService)
        .frame(height: 44)

      Text(verbatim: "•")

      Link("Privacy Policy", destination: .privacyPolicy)
        .frame(height: 44)
    }
    .font(.footnote)
    .foregroundStyle(.tint)
    .bold()
  }
}

private extension SignInView {

  func signIn(_ authenticate: @escaping () async throws -> Void) {
    Task {
      viewModel.isAuthenticating = true
      defer { viewModel.isAuthenticating = false }

      do {
        try await authenticate()
        TelemetryDeck.signal("Did Log In", parameters: ["reason": reason.rawValue])
        dismiss()
      } catch {
        TelemetryDeck.errorOccurred(
          id: "SignInView.authenticate",
          category: .thrownException,
          message: error.localizedDescription
        )
        self.error = error
      }
    }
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

        signIn { try await viewModel.authenticate(using: credential) }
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
  @Previewable @State var presentedSheet: AnyView?

  PreviewEnvironment {
    Button {
      presentedSheet = SignInView(reason: .chat) { _ in }.asAny
    } label: {
      Text(verbatim: "Sign In")
    }
    .sheet($presentedSheet)
  }
}
