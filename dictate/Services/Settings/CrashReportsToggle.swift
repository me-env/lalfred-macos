import SwiftUI

struct CrashReportsToggle: View {
  @AppStorage(AppDefaultsKey.sendCrashReports) private var sendCrashReports = true

  var body: some View {
    VStack(alignment: .leading, spacing: 2) {
      Toggle("Send crash reports", isOn: $sendCrashReports)
      Text("Reports contain no dictated text or audio.")
        .font(.caption)
        .foregroundStyle(.secondary)
    }
    .onChange(of: sendCrashReports) { _, isEnabled in
      CrashReporting.applyUserPreference(isEnabled: isEnabled)
    }
  }
}
