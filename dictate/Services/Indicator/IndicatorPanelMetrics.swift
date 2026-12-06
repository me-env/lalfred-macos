import Foundation
import CoreGraphics

enum IndicatorPanelMetrics {
  static let compactBubbleSize = CGSize(width: 55, height: 22.5)
  static let retryingBubbleSize = CGSize(width: 96, height: 22.5)
  static let slowProcessingCaptionFontSize: CGFloat = 10
  /// Half the pill's height, so the dots and the caption's end sit as far from the rounded ends.
  static let slowProcessingHorizontalPadding: CGFloat = 11
  static let processingDotsWidth: CGFloat = 16.5
  static let slowProcessingCaptionGap: CGFloat = 6
  static let slowProcessingChromeWidth = (2 * slowProcessingHorizontalPadding) + processingDotsWidth + slowProcessingCaptionGap
  static let slowProcessingBubbleMaxWidth: CGFloat = 260
  static let expandedIndicatorScale: CGFloat = 1.3
  static let indicatorResizeDuration: TimeInterval = 0.24

  static let expandedTextBubbleMinWidth: CGFloat = 176
  static let expandedTextBubbleMaxWidth: CGFloat = 300
  static let expandedTextBubbleMaxHeight: CGFloat = 112
  static let expandedTextBubbleMinHeight: CGFloat = 58

  static let commandPanelWidth: CGFloat = 230
  static let commandPanelInitialHeight: CGFloat = 200
  static let commandPanelMinHeight: CGFloat = 88
  static let commandPanelMaxHeight: CGFloat = 700
  static let commandPanelSize = CGSize(width: commandPanelWidth, height: commandPanelInitialHeight)
  static let panelGap: CGFloat = 6
  static let topInset: CGFloat = 20
}
