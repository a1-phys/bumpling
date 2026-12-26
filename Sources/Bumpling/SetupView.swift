import AVFoundation
import SwiftUI

struct SetupView: View {
    let talkKey: String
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
                    Text("Welcome to Bumpling").font(.title2.bold())
                    Text("Say what you want done, and it does it.").foregroundStyle(.secondary)
                }
            }
            row("Control your apps", "Lets Bumpling read and press buttons in the app you're using.", isDone: canControl) {
                AXIsProcessTrustedWithOptions([kAXTrustedCheckOptionPrompt.takeUnretainedValue() as String: true] as CFDictionary)
            }
            row("Hear you", "Only listens while you hold the talk key.", isDone: canHear) {
                Task { await requestMicrophone() }
            }
            row("Understand you", modelProblem ?? "Uses the AI built into macOS.", isDone: modelProblem == nil) {
                openSettings("com.apple.Siri-Settings.extension")
            }
            Divider()
            Text("Hold **\(talkKey)** to talk. Tap it to type. Press **Esc** to stop, or twice to quit. You can change the key in Settings.")
            HStack {
                Text("Your voice and screen never leave this Mac.").font(.callout).foregroundStyle(.secondary)
                Spacer()
                Button("Done", action: done).buttonStyle(.borderedProminent).tint(.violet).disabled(!canControl)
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
                RoundedRectangle(cornerRadius: size * 0.225, style: .continuous)
                    .fill(LinearGradient(colors: [Color(red: 0.2, green: 0.15, blue: 0.42), .night], startPoint: .top, endPoint: .bottom))
                BuddyFrame(mood: .calm, looking: CGVector(dx: 0.7, dy: -0.35), time: 1).frame(width: size * 1.02, height: size * 1.02)
                RoundedRectangle(cornerRadius: size * 0.225, style: .continuous).strokeBorder(.white.opacity(0.14), lineWidth: size * 0.008)
            }
            .frame(width: size, height: size)
            .clipShape(.rect(cornerRadius: size * 0.225, style: .continuous))
        }
        .accessibilityHidden(true)
    }
}
