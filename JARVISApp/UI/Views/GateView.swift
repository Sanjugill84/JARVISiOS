import SwiftUI
import LocalAuthentication

struct GateView: View {
    @EnvironmentObject var settings: AppSettingsManager
    @Environment(\.dismiss) var dismiss

    @State private var tokenInput = ""
    @State private var isAuthenticating = false
    @State private var errorMessage: String?
    @State private var showBiometric = false
    @State private var animate = false

    var body: some View {
        ZStack {
            // Background
            Color(hex: "05060c")
                .ignoresSafeArea()

            // Animated background
            Circle()
                .fill(Color.cyan.opacity(0.1))
                .frame(width: 300, height: 300)
                .blur(radius: 80)
                .offset(x: -150, y: -200)
                .opacity(animate ? 1 : 0)

            Circle()
                .fill(Color.purple.opacity(0.08))
                .frame(width: 250, height: 250)
                .blur(radius: 60)
                .offset(x: 150, y: 300)
                .opacity(animate ? 1 : 0)

            VStack(spacing: 32) {
                // Logo
                ZStack {
                    Circle()
                        .fill(
                            LinearGradient(
                                colors: [Color.cyan, Color.purple],
                                startPoint: .topLeading,
                                endPoint: .bottomTrailing
                            )
                        )
                        .frame(width: 80, height: 80)
                        .shadow(color: .cyan.opacity(0.5), radius: 30, x: 0, y: 10)

                    Image(systemName: "brain.head.profile")
                        .font(.system(size: 36, weight: .medium))
                        .foregroundStyle(.white)
                }
                .scaleEffect(animate ? 1 : 0.8)
                .opacity(animate ? 1 : 0)

                VStack(spacing: 8) {
                    Text("JARVIS")
                        .font(.system(size: 36, weight: .bold, design: .rounded))
                        .foregroundStyle(.white)

                    Text("Personal AI Assistant")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                }
                .opacity(animate ? 1 : 0)
                .offset(y: animate ? 0 : 20)

                // Error message
                if let error = errorMessage {
                    Text(error)
                        .font(.caption)
                        .foregroundStyle(.red)
                        .transition(.move(edge: .top).combined(with: .opacity))
                }

                // Token Input
                VStack(spacing: 16) {
                    SecureField("JARVIS_API_TOKEN", text: $tokenInput)
                        .font(.system(.body, design: .monospaced))
                        .foregroundStyle(.white)
                        .padding(.horizontal, 20)
                        .padding(.vertical, 16)
                        .background(
                            RoundedRectangle(cornerRadius: 14)
                                .fill(Color.white.opacity(0.03))
                                .overlay(
                                    RoundedRectangle(cornerRadius: 14)
                                        .stroke(Color.white.opacity(0.1), lineWidth: 1)
                                )
                        )
                        .overlay(
                            RoundedRectangle(cornerRadius: 14)
                                .stroke(tokenInput.isEmpty ? Color.clear : Color.cyan.opacity(0.5), lineWidth: 1.5)
                        )

                    // Biometric button
                    if KeychainHelper.loadBiometricEnabled() {
                        Button(action: authenticateWithBiometric) {
                            HStack(spacing: 10) {
                                Image(systemName: "faceid")
                                Text("Use Face ID")
                            }
                            .font(.subheadline.weight(.medium))
                            .foregroundStyle(.cyan)
                        }
                    }
                }
                .padding(.horizontal, 32)

                // Connect Button
                Button(action: connect) {
                    HStack {
                        if isAuthenticating {
                            ProgressView()
                                .controlSize(.small)
                                .tint(.white)
                        } else {
                            Text("Connect")
                                .fontWeight(.semibold)
                        }
                    }
                    .font(.headline)
                    .foregroundStyle(.black)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 16)
                    .background(
                        LinearGradient(
                            colors: [Color.cyan, Color.purple],
                            startPoint: .leading,
                            endPoint: .trailing
                        )
                    )
                    .clipShape(RoundedRectangle(cornerRadius: 14))
                }
                .disabled(tokenInput.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || isAuthenticating)
                .padding(.horizontal, 32)
                .padding(.top, 8)

                // Info
                Text("Enter your JARVIS API token to connect")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
                    .padding(.horizontal, 32)
            }
            .padding(.vertical, 24)
            .padding(.horizontal, 24)
            .background(
                RoundedRectangle(cornerRadius: 24)
                    .fill(Color(hex: "0a0d14").opacity(0.95))
                    .overlay(
                        RoundedRectangle(cornerRadius: 24)
                            .stroke(Color.white.opacity(0.05), lineWidth: 1)
                    )
            )
            .padding(.horizontal, 24)
            .shadow(color: .black.opacity(0.5), radius: 40, x: 0, y: 20)
            .scaleEffect(animate ? 1 : 0.9)
            .opacity(animate ? 1 : 0)
        }
        .onAppear {
            withAnimation(.spring(response: 0.6, dampingFraction: 0.8).delay(0.2)) {
                animate = true
            }
        }
    }

    private func connect() {
        let token = tokenInput.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !token.isEmpty else {
            errorMessage = "Please enter your API token"
            return
        }

        isAuthenticating = true
        errorMessage = nil

        Task {
            do {
                // Set token and connect
                ServerSync.shared.apiToken = token
                ServerSync.shared.baseURL = AppSettingsManager.shared.apiBaseURL
                await ServerSync.shared.connect()

                await MainActor.run {
                    if ServerSync.shared.isConnected {
                        KeychainHelper.saveToken(token)
                        // Dismiss gate - handled by parent
                    } else {
                        errorMessage = "Connection failed. Check your token."
                    }
                    isAuthenticating = false
                }
            } catch {
                await MainActor.run {
                    errorMessage = "Connection failed: \(error.localizedDescription)"
                    isAuthenticating = false
                }
            }
        }
    }

    private func authenticateWithBiometric() {
        let context = LAContext()
        var error: NSError?

        if context.canEvaluatePolicy(.deviceOwnerAuthenticationWithBiometrics, error: &error) {
            context.evaluatePolicy(.deviceOwnerAuthenticationWithBiometrics, localizedReason: "Authenticate to access JARVIS") { success, error in
                Task { @MainActor in
                    if success, let token = KeychainHelper.loadToken() {
                        tokenInput = token
                        await connect()
                    } else if let error = error {
                        errorMessage = error.localizedDescription
                    }
                }
            } else {
                errorMessage = "Biometric authentication not available"
            }
        }
    }
}