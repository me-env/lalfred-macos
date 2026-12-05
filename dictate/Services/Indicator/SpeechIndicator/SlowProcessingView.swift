import SwiftUI

/// The processing dots followed by a discreet caption saying what a slow transcription waits on.
struct SlowProcessingView: View {
  let caption: String

  @State private var isCaptionVisible = false

  var body: some View {
    HStack(spacing: 6) {
      ProcessingActivityView()
        .fixedSize()
      Text(caption)
        .font(.system(size: IndicatorPanelMetrics.slowProcessingCaptionFontSize, weight: .medium, design: .rounded))
        .monospacedDigit()
        .foregroundStyle(.white.opacity(0.6))
        .lineLimit(1)
        .truncationMode(.tail)
        .frame(maxWidth: .infinity, alignment: .leading)
        .opacity(isCaptionVisible ? 1 : 0)
    }
    .frame(maxWidth: .infinity, maxHeight: .infinity)
    .onAppear(perform: fadeInCaption)
  }

  /// Fades in while the pill widens, so the caption never shows cut off.
  private func fadeInCaption() {
    withAnimation(.easeOut(duration: 0.25).delay(IndicatorPanelMetrics.indicatorResizeDuration * 0.5)) {
      isCaptionVisible = true
    }
  }
}

#Preview("Slow processing") {
  SlowProcessingView(caption: "Waiting for Mistral AI…")
    .padding(.horizontal, 9)
    .frame(width: 190, height: IndicatorPanelMetrics.compactBubbleSize.height)
    .background {
      RoundedRectangle(cornerRadius: 18, style: .continuous)
        .fill(Color.black)
        .strokeBorder(.white.opacity(0.18), lineWidth: 1)
    }
    .padding()
}
