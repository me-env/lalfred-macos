import Foundation
import os
import Testing
@testable import L_Alfred

struct TranscriptionPhaseTests {
  @Test func phaseFollowsTheBytesSent() {
    #expect(TranscriptionPhase.afterSending(0, of: 200) == .uploading(fractionSent: 0))
    #expect(TranscriptionPhase.afterSending(50, of: 200) == .uploading(fractionSent: 0.25))
    #expect(TranscriptionPhase.afterSending(200, of: 200) == .waitingForServer)
    #expect(TranscriptionPhase.afterSending(260, of: 200) == .waitingForServer)
  }

  @Test func unknownBodyLengthIsUploadingWithoutFraction() {
    #expect(TranscriptionPhase.afterSending(5_000, of: nil) == .uploading(fractionSent: nil))
    #expect(TranscriptionPhase.afterSending(5_000, of: 0) == .uploading(fractionSent: nil))
  }

  @Test func timeoutBlamesTheNetworkOrTheServerByPhase() {
    let timeout = URLError(.timedOut)
    #expect(RetryCause.of(timeout, during: .uploading(fractionSent: 0.4)) == .slowNetwork)
    #expect(RetryCause.of(timeout, during: nil) == .slowNetwork)
    #expect(RetryCause.of(timeout, during: .waitingForServer) == .serverTimedOut)
  }

  @Test func classifiesOtherRetryCauses() {
    #expect(RetryCause.of(URLError(.notConnectedToInternet), during: .waitingForServer) == .noConnection)
    #expect(RetryCause.of(URLError(.networkConnectionLost), during: nil) == .networkError)
    let serverError = TranscriptionError.requestFailed(.mistral, statusCode: 503, message: nil)
    #expect(RetryCause.of(serverError, during: .waitingForServer) == .serverError)
  }

  @Test func captionsNameTheProvider() {
    #expect(TranscriptionPhase.uploading(fractionSent: 0.643).caption(serviceName: "Mistral AI") == "Uploading audio… 64%")
    #expect(TranscriptionPhase.uploading(fractionSent: 0.999).caption(serviceName: "Mistral AI") == "Uploading audio… 99%")
    #expect(TranscriptionPhase.uploading(fractionSent: nil).caption(serviceName: "Mistral AI") == "Uploading audio…")
    #expect(TranscriptionPhase.waitingForServer.caption(serviceName: "Mistral AI") == "Waiting for Mistral AI…")
    #expect(TranscriptionPhase.receiving.caption(serviceName: "ElevenLabs") == "Receiving from ElevenLabs…")
    #expect(TranscriptionPhase.retrying(.slowNetwork).caption(serviceName: "Mistral AI") == "Network is slow, retrying…")
    #expect(TranscriptionPhase.retrying(.serverTimedOut).caption(serviceName: "Mistral AI") == "Mistral AI timed out, retrying…")
    #expect(TranscriptionPhase.retrying(.noConnection).caption(serviceName: "Mistral AI") == "No internet, retrying…")
  }
}

struct RequestTimelineTests {
  private let stop = ContinuousClock.now

  @Test func uploadCountsFromTheStopForARequestStreamedDuringSpeech() {
    let timeline = RequestTimeline(started: stop - .seconds(20), bodySent: stop + .milliseconds(300), responseStarted: stop + .seconds(2))
    #expect(timeline.uploadDuration(since: stop) == .milliseconds(300))
    #expect(timeline.serverDuration == .milliseconds(1_700))
  }

  @Test func uploadCountsFromTheRequestStartForARetry() {
    let timeline = RequestTimeline(started: stop + .seconds(61), bodySent: stop + .seconds(62), responseStarted: stop + .seconds(65))
    #expect(timeline.uploadDuration(since: stop) == .seconds(1))
    #expect(timeline.serverDuration == .seconds(3))
  }

  @Test func bodySentBeforeTheStopUploadsInNoTime() {
    let timeline = RequestTimeline(started: stop - .seconds(9), bodySent: stop - .seconds(1), responseStarted: stop + .seconds(1))
    #expect(timeline.uploadDuration(since: stop) == .zero)
  }

  @Test func missingBodySentCountsTheWholeWaitAsUpload() {
    let timeline = RequestTimeline(started: stop, bodySent: nil, responseStarted: stop + .seconds(4))
    #expect(timeline.uploadDuration(since: stop) == .seconds(4))
    #expect(timeline.serverDuration == .zero)
  }
}

struct RequestPhaseTrackerTests {
  private let task = URLSession.shared.dataTask(with: URL(string: "https://example.invalid")!)

  private func send(_ tracker: RequestPhaseTracker, total: Int64, expected: Int64) {
    tracker.urlSession(.shared, task: task, didSendBodyData: 0, totalBytesSent: total, totalBytesExpectedToSend: expected)
  }

  @Test func reportsUploadThenServerWait() {
    let progress = TranscriptionProgress()
    let tracker = RequestPhaseTracker(progress: progress, bodyLength: 1_000)
    #expect(progress.latestPhase == .uploading(fractionSent: 0))

    send(tracker, total: 640, expected: 1_000)
    #expect(progress.latestPhase == .uploading(fractionSent: 0.64))

    send(tracker, total: 1_000, expected: 1_000)
    #expect(progress.latestPhase == .waitingForServer)

    tracker.responseStarted()
    #expect(progress.latestPhase == .receiving)
    #expect(progress.lastResponse?.bodySent != nil)
  }

  @Test func streamedBodyWaitsForItsLengthBeforeTheServerWait() {
    let progress = TranscriptionProgress()
    let tracker = RequestPhaseTracker(progress: progress, bodyLength: nil)

    send(tracker, total: 4_000, expected: NSURLSessionTransferSizeUnknown)
    #expect(progress.latestPhase == .uploading(fractionSent: nil))

    tracker.bodyLengthIsKnown(8_000)
    #expect(progress.latestPhase == .uploading(fractionSent: 0.5))

    send(tracker, total: 8_000, expected: NSURLSessionTransferSizeUnknown)
    #expect(progress.latestPhase == .waitingForServer)
  }

  @Test func ignoresBodyUpdatesAfterTheResponse() {
    let progress = TranscriptionProgress()
    let tracker = RequestPhaseTracker(progress: progress, bodyLength: nil)
    tracker.responseStarted()
    tracker.bodyLengthIsKnown(8_000)
    #expect(progress.latestPhase == .receiving)
    #expect(progress.lastResponse?.bodySent == nil)
  }
}

@MainActor
struct SlowTranscriptionCaptionTests {
  @MainActor
  private final class Display {
    var shown: [TranscriptionPhase] = []
  }

  /// A sleep that records what it was asked for and returns once `open` yields.
  private static func gatedSleep() -> (sleep: SlowTranscriptionCaption.Sleep, open: () -> Void, requested: () -> Duration?) {
    let (gate, opener) = AsyncStream<Void>.makeStream()
    let requested = OSAllocatedUnfairLock<Duration?>(initialState: nil)
    let sleep: SlowTranscriptionCaption.Sleep = { duration in
      requested.withLock { $0 = duration }
      for await _ in gate { break }
      try Task.checkCancellation()
    }
    return (sleep, { opener.yield(()) }, { requested.withLock { $0 } })
  }

  private static func settle() async {
    for _ in 0..<20 { await Task.yield() }
  }

  @Test func showsNothingBeforeTheDelayThenTheLatestPhase() async {
    let progress = TranscriptionProgress()
    let display = Display()
    let gate = Self.gatedSleep()
    let showing = Task {
      await SlowTranscriptionCaption.show(progress.phases, sleep: gate.sleep) { display.shown.append($0) }
    }

    progress.report(.uploading(fractionSent: 0.2))
    progress.report(.waitingForServer)
    await Self.settle()
    #expect(display.shown.isEmpty)
    #expect(gate.requested() == .milliseconds(2_500))

    gate.open()
    while display.shown.isEmpty { await Task.yield() }
    progress.report(.receiving)
    progress.finish()
    await showing.value

    #expect(display.shown == [.waitingForServer, .receiving])
  }

  @Test func cancelledBeforeTheDelayShowsNothing() async {
    let progress = TranscriptionProgress()
    let display = Display()
    let gate = Self.gatedSleep()
    let showing = Task {
      await SlowTranscriptionCaption.show(progress.phases, sleep: gate.sleep) { display.shown.append($0) }
    }

    progress.report(.waitingForServer)
    await Self.settle()
    showing.cancel()
    gate.open()
    await showing.value

    #expect(display.shown.isEmpty)
  }
}
