import Foundation


/// Why a dictation could not start recording.
nonisolated enum DictationStartFailure: Sendable, Equatable {
  case microphonePermissionMissing
  case noMicrophone
  case alreadyRecording
  case other

  var diagnosticLabel: StaticString {
    switch self {
    case .microphonePermissionMissing: "microphone_permission_missing"
    case .noMicrophone: "no_microphone"
    case .alreadyRecording: "already_recording"
    case .other: "other"
    }
  }
}

extension DictationStartFailure {
  init(_ error: Error) {
    switch error as? AudioRecordingService.RecordingError {
    case .microphonePermissionMissing: self = .microphonePermissionMissing
    case .failedToCreateRecorder: self = .noMicrophone
    case .alreadyRecording: self = .alreadyRecording
    case .notRecording, nil: self = .other
    }
  }
}

/// What went wrong with a transcription, without the provider's error message, which can quote the request.
nonisolated struct TranscriptionFailure: Sendable, Equatable {
  enum Category: Sendable, Equatable {
    case missingAPIKey
    case invalidResponse
    case httpError
    case network
    case recording
    case other
  }

  let category: Category
  let httpStatus: Int?
  let networkErrorCode: Int?

  var categoryLabel: StaticString {
    switch category {
    case .missingAPIKey: "missing_api_key"
    case .invalidResponse: "invalid_response"
    case .httpError: "http_error"
    case .network: "network"
    case .recording: "recording"
    case .other: "other"
    }
  }
}

extension TranscriptionFailure {
  init(_ error: Error) {
    switch error {
    case let transcriptionError as TranscriptionError:
      self = Self(transcriptionError)
    case let urlError as URLError:
      self = Self(category: .network, httpStatus: nil, networkErrorCode: urlError.errorCode)
    case is AudioRecordingService.RecordingError:
      self = Self(category: .recording, httpStatus: nil, networkErrorCode: nil)
    default:
      self = Self(category: .other, httpStatus: nil, networkErrorCode: nil)
    }
  }

  private init(_ error: TranscriptionError) {
    switch error {
    case .missingAPIKey:
      self = Self(category: .missingAPIKey, httpStatus: nil, networkErrorCode: nil)
    case .invalidResponse:
      self = Self(category: .invalidResponse, httpStatus: nil, networkErrorCode: nil)
    case let .requestFailed(_, statusCode, _):
      self = Self(category: .httpError, httpStatus: statusCode, networkErrorCode: nil)
    }
  }
}

extension TranscriptionFailure {
  var diagnosticAttributes: DiagnosticAttributes {
    var attributes: DiagnosticAttributes = [.errorCategory: .label(categoryLabel)]
    attributes[.httpStatus] = httpStatus.map(DiagnosticValue.int)
    attributes[.networkErrorCode] = networkErrorCode.map(DiagnosticValue.int)
    return attributes
  }
}

/// Why dictated text was not inserted.
nonisolated enum PasteFailure: Sendable, Equatable {
  case accessibilityMissing
  case insertionFailed(TextInsertionMethod)

  var diagnosticAttributes: DiagnosticAttributes {
    switch self {
    case .accessibilityMissing:
      [.reason: .label("accessibility_missing")]
    case let .insertionFailed(method):
      [.reason: .label("insertion_failed"), .insertionMethod: .label(method.diagnosticLabel)]
    }
  }
}
