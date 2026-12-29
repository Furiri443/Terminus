import SwiftUI
import UIKit

struct ContentView: View {
    private enum Phase: Int {
        case idle = 0
        case kaslr = 1
        case exploit = 2
        case find = 3
        case remote = 4        // remotecall'ing... (1/3)
        case done = 5
        case failed = 6
        case remote2 = 7       // remotecall'ing... (2/3)
        case remote3 = 8       // remotecall'ing... (3/3)
    }

    @State private var phase: Phase = .idle
    @State private var log: String = ""
    @State private var copied: Bool = false

    private var title: String {
        switch phase {
        case .idle: return "do it"
        case .failed: return "failed — reboot and try again"
        case .kaslr: return "defeating kASLR..."
        case .exploit: return "running exploit..."
        case .find: return "finding SpringBoard..."
        case .remote: return "remotecalling... (1/3)"
        case .remote2: return "remotecalling... (2/3)"
        case .remote3: return "remotecalling... (3/3)"
        case .done: return "done!"
        }
    }

    private var isEnabled: Bool {
        phase == .idle || phase == .done || phase == .failed
    }

    private var isBlue: Bool {
        phase == .idle || phase == .done
    }

    var body: some View {
        VStack(spacing: 12) {
            Button(action: run) {
                Text(title)
                    .foregroundColor(isBlue ? .blue : .primary)
            }
            .buttonStyle(.plain)
            .disabled(!isEnabled)
            .padding(.top, 24)

            // Log console: shows every step, including failure reasons and the
            // A14DUMP offset-probe output, so it can be copied off-device.
            ScrollViewReader { proxy in
                ScrollView {
                    Text(log.isEmpty ? "(no log yet — tap “do it”)" : log)
                        .font(.system(size: 10, design: .monospaced))
                        .textSelection(.enabled)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(8)
                        .id("logbottom")
                }
                .background(Color(UIColor.secondarySystemBackground))
                .cornerRadius(8)
                .onChange(of: log) { _ in
                    proxy.scrollTo("logbottom", anchor: .bottom)
                }
            }

            HStack {
                Button(copied ? "copied ✓" : "copy log") {
                    UIPasteboard.general.string = DemoLogContents()
                    copied = true
                    DispatchQueue.main.asyncAfter(deadline: .now() + 1.5) {
                        copied = false
                    }
                }
                .disabled(log.isEmpty)
                Spacer()
                Button("clear") { log = "" }
                    .disabled(log.isEmpty || !isEnabled)
            }
            .font(.footnote)
        }
        .padding(.horizontal, 12)
        .padding(.bottom, 12)
        .navigationTitle("Demo")
        .navigationBarTitleDisplayMode(.inline)
        .onReceive(NotificationCenter.default.publisher(
            for: Notification.Name("DemoLogUpdated"))) { _ in
            log = DemoLogContents()
        }
        .onAppear {
            log = DemoLogContents()
            if CommandLine.arguments.contains("--auto-run") {
                // Give the first frame a moment to render before starting.
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) {
                    run()
                }
            }
        }
    }

    private func run() {
        guard isEnabled else { return }
        phase = .kaslr
        // Long exploit phases: keep the display from sleeping mid-run.
        UIApplication.shared.isIdleTimerDisabled = true
        RemoteCallRun { newPhase in
            DispatchQueue.main.async {
                if let mapped = Phase(rawValue: Int(newPhase.rawValue)) {
                    phase = mapped
                    if mapped == .failed {
                        UIApplication.shared.isIdleTimerDisabled = false
                    } else if mapped == .done {
                        UIApplication.shared.isIdleTimerDisabled = false
                        if DemoShouldSuspendOnDone() {
                            // Normal RemoteCall demo: drop to the Home Screen
                            // so the SpringBoard overlay is what remains, then
                            // exit the app.
                            DispatchQueue.main.asyncAfter(deadline: .now() + 1) {
                                UIApplication.shared.perform(
                                    NSSelectorFromString("suspend"))
                                DispatchQueue.main.asyncAfter(
                                    deadline: .now() + 0.5) {
                                    exit(0)
                                }
                            }
                        }
                        // On an A14 probe build, stay open so the log can be
                        // copied.
                    }
                }
            }
        }
    }
}
