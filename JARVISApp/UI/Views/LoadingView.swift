import SwiftUI

struct LoadingView: View {
    @State private var rotation = 0.0
    @State private var pulse = false
    @State private var progress: CGFloat = 0

    var body: some View {
        ZStack {
            Color(hex: "05060c")
                .ignoresSafeArea()

            VStack(spacing: 32) {
                // JARVIS Logo with animated orb
                ZStack {
                    // Outer glow rings
                    ForEach(0..<3) { i in
                        Circle()
                            .stroke(
                                LinearGradient(
                                    colors: [Color.cyan.opacity(0.5), Color.purple.opacity(0.3)],
                                    startPoint: .topLeading,
                                    endPoint: .bottomTrailing
                                ),
                                lineWidth: 1
                            )
                            .frame(width: 120 + CGFloat(i * 30), height: 120 + CGFloat(i * 30))
                            .scaleEffect(pulse ? 1.1 : 0.9)
                            .opacity(0.6 - Double(i) * 0.15)
                    }

                    // Core orb
                    Circle()
                        .fill(
                            LinearGradient(
                                colors: [Color.cyan, Color.purple, Color.blue],
                                startPoint: .topLeading,
                                endPoint: .bottomTrailing
                            )
                        )
                        .frame(width: 80, height: 80)
                        .shadow(color: .cyan.opacity(0.5), radius: 30, x: 0, y: 10)
                        .overlay(
                            Circle()
                                .stroke(Color.cyan.opacity(0.5), lineWidth: 2)
                        )

                    // JARVIS text
                    VStack(spacing: 4) {
                        Text("JARVIS")
                            .font(.system(size: 32, weight: .bold, design: .rounded))
                            .foregroundStyle(.white)

                        Text("Initializing...")
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                    }
                }
                .scaleEffect(pulse ? 1.02 : 1.0)

                // Progress bar
                VStack(spacing: 16) {
                    GeometryReader { geometry in
                        ZStack(alignment: .leading) {
                            RoundedRectangle(cornerRadius: 4)
                                .fill(Color.white.opacity(0.1))
                                .frame(height: 4)

                            RoundedRectangle(cornerRadius: 4)
                                .fill(
                                    LinearGradient(
                                        colors: [Color.cyan, Color.purple, Color.blue],
                                        startPoint: .leading,
                                        endPoint: .trailing
                                    )
                                )
                                .frame(width: geometry.size.width * progress, height: 4)
                                .animation(.easeOut(duration: 0.3), value: progress)
                        }
                    }
                    .frame(height: 4)
                    .padding(.horizontal, 60)

                    Text("\(Int(progress * 100))%")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                .frame(width: 200)
            }
            .onAppear {
                startAnimations()
            }
        }
        .padding(.horizontal, 40)
    }

    private func startAnimations() {
        // Pulse animation
        withAnimation(.easeInOut(duration: 1.5).repeatForever(autoreverses: true)) {
            pulse = true
        }

        // Rotation
        withAnimation(.linear(duration: 10).repeatForever(autoreverses: false)) {
            rotation = 360
        }

        // Progress simulation
        Timer.scheduledTimer(withTimeInterval: 0.1, repeats: true) { timer in
            if progress < 1.0 {
                progress += 0.02
            } else {
                timer.invalidate()
            }
        }
    }

    @State private var rotation: Double = 0
    @State private var pulse = false
    @State private var progress: CGFloat = 0
}