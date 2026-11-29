import SwiftUI

struct DiagnosticsToggle: View {
  @AppStorage(AppDefaultsKey.sendDiagnostics) private var sendDiagnostics = true

  var body: some View {
    VStack(alignment: .leading, spacing: 2) {
      Toggle("Send diagnostics", isOn: $sendDiagnostics)
      Text("Crash reports, logs and usage metrics. Never includes dictated text or audio.")
        .font(.caption)
        .foregroundStyle(.secondary)
    }
    .onChange(of: sendDiagnostics) { _, isEnabled in
      DiagnosticsReporting.applyUserPreference(isEnabled: isEnabled)
    }
  }
}
