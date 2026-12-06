import SwiftUI

/// The processing dots followed by a discreet caption saying what a slow transcription waits on.
struct SlowProcessingView: View {
  let caption: String

  @State private var isCaptionVisible = false

  var body: some View {
    HStack(spacing: IndicatorPanelMetrics.slowProcessingCaptionGap) {
      ProcessingActivityView()
        .frame(width: IndicatorPanelMetrics.processingDotsWidth)
      SlowProcessingCaptionText(caption: caption)
        .truncationMode(.tail)
        .opacity(isCaptionVisible ? 1 : 0)
    }
    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
    .onAppear(perform: fadeInCaption)
  }

  /// Fades in while the pill widens, so the caption never shows cut off.
  private func fadeInCaption() {
    withAnimation(.easeOut(duration: 0.25).delay(IndicatorPanelMetrics.indicatorResizeDuration * 0.5)) {
      isCaptionVisible = true
    }
  }
}

/// The caption as drawn in the pill; also what the pill's width is measured from.
struct SlowProcessingCaptionText: View {
  let caption: String

  var body: some View {
    Text(caption)
      .font(.system(size: IndicatorPanelMetrics.slowProcessingCaptionFontSize, weight: .medium, design: .rounded))
      .monospacedDigit()
      .foregroundStyle(.white.opacity(0.6))
      .lineLimit(1)
  }
}

#Preview("Slow processing") {
  IndicatorBubbleView(viewModel: {
    let viewModel = IndicatorViewModel()
    viewModel.bubbleContent = .slowProcessing(caption: "Waiting for Mistral AI…")
    return viewModel
  }())
  .frame(
    width: IndicatorPanelLayout.indicatorSize(for: .slowProcessing(caption: "Waiting for Mistral AI…")).width,
    height: IndicatorPanelMetrics.compactBubbleSize.height
  )
  .padding()
}
