# Crash reporting

L'Alfred reports crashes to PostHog error tracking (EU cloud) with the `posthog-ios` SDK, which
also runs on macOS. Setup lives in `dictate/Services/CrashReporting/CrashReporting.swift`.

## What is sent

Only `$exception` events: Mach exceptions, POSIX signals and uncaught `NSException`s, captured by
the SDK's bundled PLCrashReporter. A crash is saved to disk and sent on the next launch.

Each event carries the stack trace, the loaded binary images, the OS and device model, and the app
version and build (`$app_version`, `$app_build`, added by the SDK).

Never sent: dictated text, transcripts, audio, API keys, email or pasted text. The app never
calls `capture`, `identify` or `register`, and a `beforeSend` hook drops every event that is not
`$exception`. Also off: autocapture, screen views, app lifecycle events, session replay, surveys,
feature flags, exception steps (breadcrumbs), person profiles (`personProfiles = .never`, the
user stays an anonymous id) and GeoIP.

## When it runs

PostHog starts only when all of these hold:

- the `PostHogProjectKey` Info.plist entry (build setting `POSTHOG_PROJECT_KEY`) is not empty,
- the build is not Debug,
- the app is not running under tests,
- the user left **Settings → General → Preferences → Send crash reports** on (default on).

The project key is empty in the repository, so local builds, tests and forks send nothing.
`POSTHOG_HOST` defaults to `https://eu.i.posthog.com`.

## Opt-out

Turning **Send crash reports** off calls `PostHogSDK.optOut()` at once: the crash handler is
removed and nothing more is sent. On the next launch PostHog is not started at all. Turning it
back on starts PostHog (if it was not running) and opts back in.

## CI secrets

Release builds (`.github/workflows/publish.yml`) use these repository secrets in the `prod`
environment. Each one is optional; without it the step does nothing.

| Secret | Used by | What it is |
|---|---|---|
| `POSTHOG_PROJECT_KEY` | Archive | Project API key (`phc_…`), from PostHog project settings. Empty means crash reporting is off in the shipped app. |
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
   a debugger), make sure **Send crash reports** is on, and force a crash, for example by running
   `kill -SEGV $(pgrep -x "L'Alfred")` in Terminal.
4. Relaunch the app: the saved crash is sent at launch. It shows up in PostHog → Error tracking
   as a fatal `$exception` with a symbolicated stack trace.
