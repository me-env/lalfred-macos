# Diagnostics

L'Alfred sends crash reports, a few diagnostic logs, one usage metric and a few product events to
PostHog (EU cloud) with
the `posthog-ios` SDK (pinned 4.1.1), which also runs on macOS. Setup lives in
`dictate/Services/Diagnostics/DiagnosticsReporting.swift`, sending in `Diagnostics.swift` next to it.

Never sent: dictated text, transcripts, audio, pasted text, the clipboard, API keys, tokens, email,
account names, microphone names, window titles or anything read from the target app. Log bodies
come from a fixed list (`DiagnosticMessage`) and attributes from a fixed list of keys
(`DiagnosticKey`) whose values can only be numbers, booleans or labels written in the code
(`StaticString`). Provider error messages are not sent, only the HTTP status. Microphones are
described by how they connect (`built_in`, `bluetooth`, `usb`, `virtual`, `other`). Unit tests in
`dictateTests/DiagnosticsTests.swift` and `dictateTests/ProductEventsTests.swift` check every log,
the metric and every product event against these rules.

## Crash reports

`$exception` events: Mach exceptions, POSIX signals and uncaught `NSException`s, captured by the
SDK's bundled PLCrashReporter. A crash is saved to disk and sent on the next launch. Each carries
the stack trace, loaded binary images, OS and device model, app version and build.

## Logs

Sent with `PostHogSDK.shared.captureLog(_:level:attributes:)`, the SDK's native logs API. Records go
to the OTLP endpoint `/i/v1/logs` and show up in PostHog → Logs under the service name
`fr.lalfred.dictate`. The SDK keeps them on disk and sends them in batches (every 30 s or 20
records, and at the next launch if the app quits first). They don't go through the event
`beforeSend`: a separate `config.logs` `beforeSend` drops any record whose body is not one of the
messages below.

| Message | Level | Attributes |
|---|---|---|
| Dictation started | info | `mic_transport` |
| Dictation could not start | error | `reason`: `microphone_permission_missing`, `no_microphone`, `already_recording`, `other` |
| Dictation cancelled | info | `stage`: `listening`, `processing` |
| Microphone switched after a disruption | warn | `disruption`, `mic_transport`, `next_mic_transport` |
| Microphone lost, recording ended early | error | `disruption`, `mic_transport` |
| Recording was silent | warn | `was_capture_lost`, `mic_transport` |
| Transcription failed | warn when retried, else error | `error_category`, `http_status`, `network_error_code`, `provider`, `model`, `will_retry` |
| Voice activity detector unavailable, recording not segmented | warn | none |
| Paste failed | error | `reason`: `accessibility_missing`, `insertion_failed`; `insertion_method` |

`disruption` is one of `device_lost`, `format_changed`, `start_timed_out`, `stalled`, `silent`.
`error_category` is one of `missing_api_key`, `invalid_response`, `http_error`, `network` (with the
`URLError` code), `recording`, `other`. `provider` is `elevenlabs` or `mistral`, `model` is
`scribe_v3` or `voxtral-small-transcribe-3-0`.

The SDK adds to each record the anonymous distinct id (`posthogDistinctId`), the session id,
`app.state`, and per batch the OS name and version, app version and SDK version.

## Usage metric

PostHog's metrics product only takes OTLP metrics; the iOS SDK has no metrics API (its docs list
iOS metrics as "OpenTelemetry"). Adding an OpenTelemetry SDK for one measurement per dictation is
not worth it, so the metric is one event, `dictation_finished`, captured with `capture(_:properties:)`
once per dictation. Trends on its properties give counts, averages and percentiles.

| Property | Value |
|---|---|
| `outcome` | `success`, `no_speech`, `silent_audio`, `paste_failed`, `failed`, `cancelled` |
| `audio_duration_s` | Recording length, to 0.1 s |
| `latency_ms` | From stopping the recording to the final text, before pasting |
| `segment_count` | Transcription requests the recording was cut into |
| `upload_ms` | Network side: from stopping the recording (or the request's start, if later, as for an automatic retry) to the audio fully sent |
| `server_ms` | Server side: from the audio fully sent to the first byte of the response, i.e. queueing and inference |
| `provider`, `model` | As in the logs |
| `mic_transport` | Microphone the recording ended on |
| `is_retry` | True for the retry-last-recording shortcut |

Missing measurements are left out (a dictation cancelled while listening has no duration or
latency). `upload_ms` and `server_ms` are only sent for a transcription that got its text, and
describe one request: the one whose response came last, which is what the user waited on. A
segmented dictation's earlier requests usually finished while the user still spoke, so they are not
summed. Scribe streams the audio while the user speaks, so its `upload_ms` is only the tail of the
recording; Voxtral sends the whole recording after the stop. Both come from URLSession's
`didSendBodyData` (body fully sent) and the response headers arriving. The SDK adds its usual event properties (OS, app version, device model). The event
`beforeSend` lets through only `$exception`, `dictation_finished` and the product events below.

## Product events

Milestones from install to an active user, for a PostHog funnel. Each is sent at most once per
install (`ProductEvents` in `dictate/Services/Diagnostics/ProductEvents.swift`): the ids already
sent are kept in UserDefaults under `privacy.sentProductEvents`. An event is marked even when
diagnostics are off, so turning them on later never sends old milestones.

| Event | Properties | When |
|---|---|---|
| `app_first_launched` | none | First launch of an install, right after PostHog starts. Installs that had already finished onboarding before this event existed are marked without sending. |
| `onboarding_step_completed` | `step`: `microphone`, `accessibility` | The onboarding screen sees the permission granted, including one already granted when it opens. |
| `onboarding_completed` | none | The user clicks **Continue** on the onboarding completion sheet. |

Suggested funnel, by unique users: `app_first_launched` → `onboarding_step_completed`
(`step = microphone`) → `onboarding_step_completed` (`step = accessibility`) →
`onboarding_completed` → `dictation_finished` (`outcome = success`). A funnel step counts a user's
first matching event after the previous step, so there is no separate `first_dictation_succeeded`
event: it would repeat what `dictation_finished` already says.

There is no `app_updated` event either: every event carries `$app_version`, which is enough to
break any of them down by version. The website's `$pageview` and `download_clicked` come from a
different anonymous id (the app never calls `identify`), so they form their own funnel and cannot
be joined to these per user.

## Turned off

Autocapture, screen views, app lifecycle events, session replay, surveys, feature flags,
exception steps (breadcrumbs), person profiles (`personProfiles = .never`, the user stays an
anonymous id) and GeoIP. The app never calls `identify` or `register`.

## When it runs

PostHog starts only when all of these hold:

- the `PostHogProjectKey` Info.plist entry (build setting `POSTHOG_PROJECT_KEY`) is not empty,
- the build is not Debug,
- the app is not running under tests,
- the user left **Settings → General → Preferences → Send diagnostics** on (default on).

The project key is empty in the repository, so local builds, tests and forks send nothing.
`POSTHOG_HOST` defaults to `https://eu.i.posthog.com`. `Diagnostics.log` and `Diagnostics.record`
do nothing while PostHog is not started or opted out. `app_first_launched` is sent before the user
has seen the setting, which is on by default.

## Opt-out

Turning **Send diagnostics** off calls `PostHogSDK.optOut()` at once: the crash handler is removed
and no log or event is sent anymore. On the next launch PostHog is not started at all. Turning it
back on starts PostHog (if it was not running) and opts back in. The setting is stored under the
original `privacy.sendCrashReports` key, so opt-outs from before it covered logs carry over.

## PostHog project settings

- Logs: the Logs product must be on for the project for records to show up in PostHog → Logs.
- The `dictation_finished` event and the product events need nothing; they land in product
  analytics.

## CI secrets

Release builds (`.github/workflows/publish.yml`) use these repository secrets in the `prod`
environment. Each one is optional; without it the step does nothing.

| Secret | Used by | What it is |
|---|---|---|
| `POSTHOG_PROJECT_KEY` | Archive | Project API key (`phc_…`), from PostHog project settings. Empty means diagnostics are off in the shipped app. |
| `POSTHOG_CLI_API_KEY` | Upload dSYMs | Personal API key with the `error tracking write` and `organization read` scopes. |
| `POSTHOG_CLI_PROJECT_ID` | Upload dSYMs | Numeric project id, the `12345` in `https://eu.posthog.com/project/12345`. |

`ci/upload-dsyms.sh` installs a pinned `posthog-cli` with npm and runs `posthog-cli dsym upload`
on `build/LAlfred.xcarchive/dSYMs` against `https://eu.posthog.com`. It runs after the archive
step and skips itself when either CLI secret is missing. A failed upload does not block the
release. Release builds use `DEBUG_INFORMATION_FORMAT = dwarf-with-dsym`.

## Verifying

1. Set the three secrets and publish a release, or archive locally with
   `POSTHOG_PROJECT_KEY=phc_… ./ci/archive.sh` and export it.
2. Check the dSYM upload under PostHog → Error tracking → Configuration → Symbol sets.
3. Launch the release build **without a debugger attached** (the SDK disables crash capture under
   a debugger) and make sure **Send diagnostics** is on.
4. Dictate once: within about 30 s a `dictation_finished` event appears in Activity, and
   "Dictation started" in Logs.
5. Force a crash, for example with `kill -SEGV $(pgrep -x "L'Alfred")` in Terminal, and relaunch:
   the saved crash is sent at launch and shows up in Error tracking as a fatal `$exception` with a
   symbolicated stack trace.
