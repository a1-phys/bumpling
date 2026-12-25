import AVFoundation
import SwiftUI

struct SetupView: View {
    let onAccessibilityAllowed: () -> Void
    let done: () -> Void
    @State private var canControl = AXIsProcessTrusted()
    @State private var canHear = AVCaptureDevice.authorizationStatus(for: .audio) == .authorized
    @State private var modelProblem = Planner.unavailableReason

    private let refresh = Timer.publish(every: 1, on: .main, in: .common).autoconnect()

    static var isComplete: Bool {
        AXIsProcessTrusted() && AVCaptureDevice.authorizationStatus(for: .audio) == .authorized && Planner.unavailableReason == nil
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 20) {
            HStack(spacing: 14) {
                AppIcon().frame(width: 60, height: 60)
                VStack(alignment: .leading, spacing: 3) {
                    Text("Welcome to Nudge").font(.title2.bold())
                    Text("Say what you want done, and it does it.").foregroundStyle(.secondary)
                }
            }
            row("Control your apps", "Lets Nudge read and press buttons in the app you're using.", isDone: canControl) {
                AXIsProcessTrustedWithOptions([kAXTrustedCheckOptionPrompt.takeUnretainedValue() as String: true] as CFDictionary)
            }
            row("Hear you", "Only listens while you hold the talk key.", isDone: canHear) {
                Task { await requestMicrophone() }
            }
            row("Understand you", modelProblem ?? "Uses the AI built into macOS.", isDone: modelProblem == nil) {
                openSettings("com.apple.Siri-Settings.extension")
            }
            Divider()
            Text("Hold **right ⌥** to talk. Tap it to type. Press **Esc** to stop, or twice to quit.")
            HStack {
                Text("Your voice and screen never leave this Mac.").font(.callout).foregroundStyle(.secondary)
                Spacer()
                Button("Done", action: done).buttonStyle(.borderedProminent).tint(.nudge).disabled(!canControl)
            }
        }
        .padding(26)
        .frame(width: 460)
        .onReceive(refresh) { _ in
            let allowed = AXIsProcessTrusted()
            if allowed && !canControl { onAccessibilityAllowed() }
            canControl = allowed
            canHear = AVCaptureDevice.authorizationStatus(for: .audio) == .authorized
            modelProblem = Planner.unavailableReason
        }
    }

    private func row(_ title: String, _ detail: String, isDone: Bool, action: @escaping () -> Void) -> some View {
        HStack(spacing: 12) {
            Image(systemName: isDone ? "checkmark.circle.fill" : "circle")
                .font(.title2)
                .foregroundStyle(isDone ? AnyShapeStyle(.green) : AnyShapeStyle(.tertiary))
            VStack(alignment: .leading, spacing: 2) {
                Text(title).fontWeight(.semibold)
                Text(detail).font(.callout).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
            }
            Spacer()
            if !isDone { Button("Turn on", action: action) }
        }
    }

    private func requestMicrophone() async {
        if AVCaptureDevice.authorizationStatus(for: .audio) == .notDetermined {
            canHear = await AVCaptureDevice.requestAccess(for: .audio)
        } else {
            openSettings("com.apple.settings.PrivacySecurity.extension?Privacy_Microphone")
        }
    }

    private func openSettings(_ pane: String) {
        NSWorkspace.shared.open(URL(string: "x-apple.systempreferences:\(pane)")!)
    }
}

struct AppIcon: View {
    var body: some View {
        GeometryReader { area in
            let size = min(area.size.width, area.size.height)
            ZStack {
                RoundedRectangle(cornerRadius: size * 0.2, style: .continuous)
                    .fill(LinearGradient(
                        colors: [Color(red: 1, green: 0.6, blue: 0.36), Color(red: 0.95, green: 0.27, blue: 0.33)],
                        startPoint: .top, endPoint: .bottom))
                ForEach(0..<2) { ring in
                    Circle().stroke(.white.opacity(0.45 - Double(ring) * 0.2), lineWidth: size * 0.035)
                        .frame(width: size * (0.34 + CGFloat(ring) * 0.2))
                        .offset(x: -size * 0.09, y: -size * 0.12)
                }
                Image(systemName: "cursorarrow").resizable().scaledToFit().fontWeight(.semibold)
                    .foregroundStyle(.white)
                    .frame(width: size * 0.4, height: size * 0.4)
                    .offset(x: size * 0.07, y: size * 0.07)
            }
            .frame(width: size, height: size)
        }
        .accessibilityHidden(true)
    }
}
