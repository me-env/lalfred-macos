enum IndicatorBubbleContent: Equatable {
  case preparing
  case listening(levels: ListeningLevels)
  case status(message: String)
  /// The processing dots with a discreet caption, once a transcription is slow.
  case slowProcessing(caption: String)
}
