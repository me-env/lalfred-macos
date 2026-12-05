import SwiftUI
import AppKit

@MainActor
final class IndicatorPanelController {
  private let indicatorController: IndicatorBubblePanelController
  private var delayedHideTask: Task<Void, Never>?

  init() {
    self.indicatorController = IndicatorBubblePanelController(
      viewModel: IndicatorViewModel(),
      size: IndicatorPanelMetrics.compactBubbleSize
    )
  }

  // MARK: - Public API

  func showPreparing() {
    indicatorController.showPreparing()
    showIndicator(autoHideAfter: nil)
  }

  func showListening() {
    indicatorController.showListening()
    showIndicator(autoHideAfter: nil)
  }

  func updateListeningLevels(_ levels: ListeningLevels) {
    indicatorController.updateListeningLevels(levels)
  }

  func showStatus(message: String, autoHideAfter delay: TimeInterval? = nil) {
    indicatorController.showStatus(message: message)
    showIndicator(autoHideAfter: delay)
  }

  /// Captions the processing dots; ignored once the pill shows anything else, like the result.
  func showProcessingCaption(_ caption: String) {
    guard IndicatorPanelLayout.isProcessing(indicatorController.bubbleContent) else { return }
    let previousSize = IndicatorPanelLayout.indicatorSize(for: indicatorController.bubbleContent)
    indicatorController.showSlowProcessing(caption: caption)
    guard IndicatorPanelLayout.indicatorSize(for: indicatorController.bubbleContent) != previousSize else { return }
    indicatorController.resize(to: .small, animated: indicatorController.isVisible)
  }

  func hideIndicator() {
    delayedHideTask?.cancel()
    indicatorController.hide()
  }

  // MARK: - Private

  private func showIndicator(autoHideAfter delay: TimeInterval?) {
    delayedHideTask?.cancel()
    let wasVisible = indicatorController.isVisible
    indicatorController.setShouldAnimateAppearance(!wasVisible)
    indicatorController.resize(
      to: .small,
      animated: wasVisible
    )

    indicatorController.present()

    guard let delay else { return }
    delayedHideTask = Task {
      try? await Task.sleep(for: .seconds(delay))
      guard !Task.isCancelled else { return }
      indicatorController.hide()
    }
  }
}
