import SwiftUI

extension Color {
    public init(hex: String) {
        let hex = hex.trimmingCharacters(in: CharacterSet.alphanumerics.inverted)
        var int: UInt64 = 0
        Scanner(string: hex).scanHexInt64(&int)
        let a, r, g, b: UInt64
        switch hex.count {
        case 3: // RGB (12-bit)
            (a, r, g, b) = (255, (int >> 8) * 17, (int >> 4 & 0xF) * 17, (int & 0xF) * 17)
        case 6: // RGB (24-bit)
            (a, r, g, b) = (255, int >> 16, int >> 8 & 0xFF, int & 0xFF)
        case 8: // ARGB (32-bit)
            (a, r, g, b) = (int >> 24, int >> 16 & 0xFF, int >> 8 & 0xFF, int & 0xFF)
        default:
            (a, r, g, b) = (255, 0, 0, 0)
        }
        self.init(
            .sRGB,
            red: Double(r) / 255,
            green: Double(g) / 255,
            blue: Double(b) / 255,
            opacity: Double(a) / 255
        )
    }
}

// MARK: - View Extensions

extension View {
    public func hideKeyboard() {
        UIApplication.shared.sendAction(#selector(UIResponder.resignFirstResponder), to: nil, from: nil, for: nil)
    }

    public func onTapGestureHideKeyboard() -> some View {
        onTapGesture { hideKeyboard() }
    }

    public func toast(message: String, isPresented: Binding<Bool>, duration: Double = 2.0) -> some View {
        modifier(ToastModifier(message: message, isPresented: isPresented, duration: duration))
    }

    public func hapticFeedback(_ style: UIImpactFeedbackGenerator.FeedbackStyle = .light) {
        let generator = UIImpactFeedbackGenerator(style: style)
        generator.prepare()
        generator.impactOccurred()
    }
}

// MARK: - Toast Modifier

private struct ToastModifier: ViewModifier {
    let message: String
    @Binding var isPresented: Bool
    let duration: Double

    @State private var show = false

    func body(content: Content) -> some View {
        ZStack {
            content
            if show {
                VStack {
                    Spacer()
                    Text(message)
                        .font(.subheadline)
                        .foregroundStyle(.white)
                        .padding(.horizontal, 20)
                        .padding(.vertical, 12)
                        .background(
                            RoundedRectangle(cornerRadius: 12)
                                .fill(Color.black.opacity(0.85))
                                .shadow(color: .black.opacity(0.3), radius: 10, x: 0, y: 5)
                        )
                        .padding(.bottom, 50)
                        .transition(.move(edge: .bottom).combined(with: .opacity))
                }
            }
            .onChange(of: isPresented) { _, newValue in
                withAnimation(.spring(response: 0.3, dampingFraction: 0.7)) {
                    show = newValue
                }
                if show {
                    DispatchQueue.main.asyncAfter(deadline: .now() + duration) {
                        isPresented = false
                    }
                }
            }
    }
}

// MARK: - Color Extensions

extension Color {
    public static let jarvisCyan = Color(hex: "00FFFF")
    public static let jarvisPurple = Color(hex: "A855F7")
    public static let jarvisPink = Color(hex: "EC4899")
    public static let jarvisAmber = Color(hex: "F59E0B")
    public static let jarvisGreen = Color(hex: "10B981")
    public static let jarvisRed = Color(hex: "EF4444")
    public static let jarvisBackground = Color(hex: "05060C")
    public static let jarvisSurface = Color(hex: "0A0D14")
    public static let jarvisSurfaceElevated = Color(hex: "0F141C")

    public func lighter(by percentage: CGFloat = 0.2) -> Color {
        return self.opacity(1 - percentage)
    }

    public func darker(by percentage: CGFloat = 0.2) -> Color {
        return self.opacity(1 + percentage)
    }
}

// MARK: - Animation Extensions

extension Animation {
    public static let jarvisSpring = Animation.spring(response: 0.4, dampingFraction: 0.75)
    public static let jarvisSmooth = Animation.easeInOut(duration: 0.3)
    public static let jarvisBounce = Animation.spring(response: 0.3, dampingFraction: 0.6)
    public static let jarvisSmoothSlow = Animation.easeInOut(duration: 0.5)
}

// MARK: - Geometry Extensions

extension CGSize {
    public var aspectRatio: CGFloat {
        guard height > 0 else { return 1 }
        return width / height
    }
}

extension CGRect {
    public var center: CGPoint {
        CGPoint(x: midX, y: midY)
    }
}

// MARK: - Array Extensions

extension Array where Element: Equatable {
    public mutating func remove(_ element: Element) {
        if let index = firstIndex(of: element) {
            remove(at: index)
        }
    }
}

// MARK: - Date Extensions

extension Date {
    public var timeAgo: String {
        let formatter = RelativeDateTimeFormatter()
        formatter.unitsStyle = .abbreviated
        return formatter.localizedString(for: self, relativeTo: Date())
    }
}

// MARK: - String Extensions

extension String {
    public var isNotEmpty: Bool {
        !trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    public func truncated(to length: Int, trailing: String = "…") -> String {
        if count <= length { return self }
        return String(prefix(length)) + trailing
    }
}

// MARK: - Optional Extensions

extension Optional where Wrapped == String {
    public var isNilOrEmpty: Bool {
        self?.isEmpty ?? true
    }
}

// MARK: - Task Extensions

extension Task where Success == Never, Failure == Never {
    public static func sleep(seconds: Double) async throws {
        try await Task.sleep(nanoseconds: UInt64(seconds * 1_000_000_000))
    }
}

// MARK: - Bundle Extensions

extension Bundle {
    public var appVersion: String {
        infoDictionary?["CFBundleShortVersionString"] as? String ?? "1.0.0"
    }

    public var buildNumber: String {
        infoDictionary?["CFBundleVersion"] as? String ?? "1"
    }

    public var displayName: String {
        infoDictionary?["CFBundleDisplayName"] as? String ??
        infoDictionary?["CFBundleName"] as? String ??
        "JARVIS"
    }
}