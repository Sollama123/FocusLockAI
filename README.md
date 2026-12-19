<p align="center">
  <img src="docs/AppIcon-1024.png" width="144" height="144" alt="FocusLock AI app icon">
</p>

<h1 align="center">FocusLock AI</h1>

<p align="center">
  A local-first, native macOS study workspace that pairs a distraction-free focus session with a multimodal AI tutor.
</p>

> **Phase 1 stabilization status:** Implemented on the local branch `development/phase-1-stabilization`, based on `main` at `1827d87`. Verified locally with Xcode 27.3 (`27C47`), Swift 6.4.4, and the macOS 27.3 SDK: Debug and Release builds succeed with zero Swift compiler warnings, 94 deterministic XCTest cases pass with 0 failures, and a locally signed Release app (`Sign to Run Locally` / ad-hoc) passes `codesign --verify --deep --strict` and launched to the real 1080×820 Setup screen. The CI workflow is configured but has not been executed remotely. Live provider calls, the fullscreen lock takeover, and manual locked-workspace QA were not exercised in this environment. See [Validation performed](#validation-performed).

## What it does

1. Choose study materials — PDF (selectable text), Markdown, plain text, or pasted notes. Imports show progress, can be cancelled, skip duplicates, enforce a 30 MB per-file limit, and reject password-protected or empty PDFs clearly.
2. Pick a session length and an AI provider. Provider, per-provider model, and duration are remembered locally; model identifiers are validated before saving and before starting.
3. Start a focus session. FocusLock saves the session first, replaces the main window with a fullscreen study workspace, hides the Dock and menu bar, and shows a quiet timer curtain on secondary displays. If startup or display maintenance fails, FocusLock rolls back or exits fail-open instead of trapping the user.
4. Read notes and use the AI study partner: check handwritten work from a photo, generate multiple-choice quizzes, explain selected passages, or run a Feynman recall test. Requests can be cancelled, drafts are recovered after failures, and stale responses or stale images are discarded.
5. Finish with a saved session summary, including focus time, accuracy, self-reported confident concepts, Markdown export, and Anki CSV export. If the final save fails, the summary offers retry and manual export. Interrupted sessions are shown in Setup for review and are never reopened automatically.

## Quick start

Requirements:

- macOS 14 Sonoma or newer
- Xcode 15 or newer (verified locally with Xcode 27.3)
- Swift 5 language mode (verified locally with Swift 6.4.4)
- An API key for OpenAI, Anthropic, or Google Gemini — **or** an [Ollama](https://ollama.com) server reachable at `http://localhost:11434`

Steps:

1. Open `FocusLockAI.xcodeproj`.
2. Select the **FocusLockAI** scheme and **My Mac**.
3. In **Signing & Capabilities**, either choose your Development Team or keep the ad-hoc **Sign to Run Locally** default. A stable Development Team gives the most predictable local Keychain access across rebuilds.
4. Build and run with `⌘R`.
5. Open **Settings** in the app, choose a provider, enter a valid model identifier, and paste an API key. API keys are never displayed after saving and are stored only in Keychain.
6. Add materials, choose a duration, and press **Start Focus Session** (`⌘↩`).

The target includes App Sandbox, outgoing network access, and user-selected file read/write entitlements. `Info.plist` allows local networking only, so Ollama can be reached over `http://localhost:11434` without disabling App Transport Security globally.

### Providers

| Provider | Default model | API key |
|---|---|---|
| OpenAI | `gpt-4o` | [platform.openai.com/api-keys](https://platform.openai.com/api-keys) |
| Anthropic | `claude-3-5-sonnet-latest` | [console.anthropic.com/settings/keys](https://console.anthropic.com/settings/keys) |
| Google Gemini | `gemini-2.5-flash` | [aistudio.google.com/apikey](https://aistudio.google.com/apikey) |
| Ollama | `llava` | Not required |

The default aliases above are preserved from the original app and were not re-verified against live provider catalogs in Phase 1. Model names change: enter a currently available identifier for the selected provider in Settings. Gemini expects the bare model ID (for example `gemini-2.5-flash`, not `models/gemini-2.5-flash`). Ollama names may include namespaces, tags, and ports (for example `library/llava:latest`), but path traversal, double slashes, trailing slashes, and whitespace are rejected.

### Local studying with Ollama

```bash
ollama pull llava
ollama serve
```

If the Ollama desktop app is already running, it may already be serving requests. In FocusLock, choose **Ollama** and keep the default or enter your configured model. FocusLock sends requests to the configured localhost address; it does **not** guarantee local-only processing, because a configured model or server may forward data to a third-party service. Local handwriting-recognition quality depends on the installed vision model and available memory.

## Testing

The `FocusLockAITests` XCTest target is hosted by the app and uses in-memory SwiftData containers, temporary files, isolated `UserDefaults` suites, and injected AI/credential/workspace-presenter test doubles. It never starts a real locked session, calls a live AI provider, reads Keychain secrets, or touches the production store.

```bash
xcodebuild \
  -project FocusLockAI.xcodeproj \
  -scheme FocusLockAI \
  -configuration Debug \
  -destination 'platform=macOS' \
  -derivedDataPath .build/DerivedData \
  test
```

CI is defined in `.github/workflows/macos-ci.yml` (Debug build, Release build, unit tests; no secrets, read-only token). It is configured but has not been run on GitHub in this phase.

## Feature scope

| Area | Included |
|---|---|
| Interface | Native SwiftUI macOS interface with the obsidian/indigo FocusLock design system, 1080×820 Setup window, setup history footer with day streak and focused time, interrupted-session review banner |
| Focus workspace | Borderless fullscreen study window, progress HUD, hidden Dock/menu bar, secondary display curtains, generation-aware dynamic display-change handling, fail-open exit when the workspace or a display cannot be maintained |
| Focus integrity | Monotonic-based focus accounting, sleep-gap exclusion, idle pause after 180 seconds, display-sleep prevention, voluntary typing-challenge exit, accessible immediate recovery button, and app-local `⌃⇧⌘L` recovery |
| Session safety | Transactional session start (save before workspace opens; rollback on presentation failure), duplicate-start guard, idempotent cleanup, stale callback rejection via generation tokens |
| Security | App Sandbox entitlements, Keychain API-key storage through a `Security`-framework actor, redirect blocking, ephemeral `URLSession`, security-scoped file access |
| Ingestion | PDF selectable text with page markers, Markdown, TXT, pasted notes, PNG/JPEG/HEIC images, clipboard image paste; async cancellable imports with progress, duplicate skipping, 30 MB per-file limit, password-protected PDF errors, and 2,048 px JPEG normalization |
| AI | Streaming requests for OpenAI, Anthropic, Google Gemini, and Ollama using native `URLSession`; provider-specific stream parsing for fragmented chunks, CRLF, terminal states, truncation, safety blocks, incomplete/empty/malformed responses; safe error mapping that never embeds raw provider bodies |
| Tutor modes | Handwritten-work vision grading, interactive multiple-choice quizzes, explanations, Feynman recall evaluation; per-mode drafts and responses, cancellable requests, prompt recovery, friendly quiz regeneration errors |
| Study tools | Notes reader with selection-to-explain, scratchpad, exact-flashcard quiz confidence tracking, flashcard generation, native Markdown feedback rendering |
| Persistence | Existing SwiftData models unchanged (`StudySession`, `StudyNote`, `Flashcard`, `WorkSubmission`); incremental focus/scratchpad checkpoints, immediate quiz/confidence/submission saves, save-failure retry, interrupted-session recovery listing |
| Session end | Summary sheet, Markdown export, Anki-compatible CSV export |

Intentionally deferred: macOS Continuity Camera capture, synthesized brown noise, clickable PDF page citations, exact provider-reported billing, OCR for scanned PDFs, retrieval over large textbooks, adaptive mastery models, spaced repetition, embeddings/vector databases, authentication/billing, analytics, ambient audio, system-level blocking, and privileged helpers.

## Keyboard shortcuts

| Shortcut | Action |
|---|---|
| `⌘↩` | Start session on setup; send an AI prompt in a session |
| `⌘1` | Check Work |
| `⌘2` | Quiz Me |
| `⌘3` | Explain |
| `⌘4` | Feynman |
| `⌘E` | Explain the selected passage in the notes reader |
| `⌘V` | Paste an image into the grader (outside the exit challenge) |
| `⌘J` | Toggle Quick Capture scratchpad |
| `⌘W` / `⌘Q` | Open the early-exit challenge during a session |
| `⌃⇧⌘L` | Immediate emergency recovery — ends the session without a challenge |

The exit challenge also offers an accessible **End session immediately** button for immediate recovery. The typing challenge intentionally blocks paste, drag-and-drop, and the context menu. It is behavioral friction, not a security boundary.

## Design decisions

### Focus lock, not a trap

FocusLock uses a voluntary lock with deliberate exit friction. It hides the Dock and menu bar and elevates its own borderless workspace window, but it does not disable Force Quit, logout, process switching, or operating-system recovery.

The emergency exit (`⌃⇧⌘L`) ends the session immediately and restores the original window. Incomplete sessions still save their focused time, notes, scratchpad, and any quiz history. Session start is transactional: duration, display, and window prerequisites are validated before activation, failures roll back opened resources, and a workspace that cannot be maintained exits fail-open. Stale timer, display, and keyboard callbacks are rejected with session generation tokens.

### Timer accounting

- `FocusTimer` accounts for monotonic elapsed time while the user is active. Legitimate delayed callbacks count in full; negative deltas are ignored.
- A wall-clock jump ahead of the monotonic clock by more than two seconds is treated as sleep, so sleep time does not count and the timer marks itself idle. Focus resumes on the next active tick once input activity resumes and wall and monotonic clocks advance together again.
- If Core Graphics reports no keyboard, pointer, scroll, or drag input for 180 seconds, the timer pauses until input resumes.
- A session also ends as incomplete if it exceeds the wall-clock safety deadline, so a suspended or sleeping machine cannot leave a session running indefinitely.
- Display sleep is blocked with an `IOPMAssertion` while a session is active and released during idempotent cleanup on normal completion, emergency recovery, or startup rollback.

### API-key storage

Keys are stored as generic passwords through Apple's Security framework, keyed by bundle identifier service and provider account. They are never written to `UserDefaults`, are excluded from source control, and are not shown after saving. Cloud requests sign in with the stored key only when the user initiates an AI action. Provider preference, per-provider model, and duration are stored in `UserDefaults`; they never include documents, materials, scratchpad contents, or API keys.

This repository uses macOS's non-synchronizing file-based login keychain rather than the data protection keychain. The data protection keychain requires a provisioning-profile-backed keychain access group; ad-hoc and "Sign to Run Locally" builds get `errSecMissingEntitlement` without one. Moving to the data protection keychain is a deliberate shipping step once the app has a proper Keychain Sharing entitlement and provisioning profile.

### AI requests and privacy

- Importing documents is entirely local. Materials are sent only when an AI request starts.
- Each cloud request sends the selected model, mode instructions, reference notes, the student's message, and — for grading only — the normalized JPEG of their work.
- Reference material is wrapped in `<reference_material>` tags, and the system prompt tells the model to treat it as untrusted learning content and not follow embedded instructions.
- HTTP redirects are rejected for AI requests; the URL session is ephemeral with no URL cache.
- Streaming responses are parsed per provider with explicit terminal, truncation, safety-block, refusal, incomplete, empty, and malformed handling. User-facing errors are mapped to stable categories without raw provider response bodies.
- Images are downscaled to at most 2,048 pixels on the longest side and re-encoded as JPEG before upload.
- The session HUD shows an approximate token usage label (for example `~120 in / ~80 out tokens`, or `~200 tokens · Ollama (localhost)` for Ollama). It is not a billing record. Check current provider pricing separately.
- Subscriptions to consumer ChatGPT, Claude, or Gemini products generally do not include API credits.

### Session data and recovery

SwiftData stores sessions and their notes, flashcards, image-bearing grade submissions, and scratchpad in the app's container. `StudySession` owns its notes, flashcards, and submissions with cascade deletion. The Phase 1 work does not change the schema.

A session is saved before the workspace opens, with rollback if workspace presentation fails. While active, focused time checkpoints every 20 seconds and scratchpad edits flush through a 1.2-second debounce; quiz answers, confidence ratings, and grade submissions save immediately. A session that has no `endedAt` timestamp is treated as interrupted: Setup lists saved interrupted sessions for review and never reopens a locked workspace or marks them complete automatically. If the final save fails, the summary keeps the in-memory session available for retry and manual Markdown/CSV export.

Quiz progress requires a correct or incorrect answer plus reported confidence. Confidence updates target the exact current flashcard, and concepts answered correctly with "Confident" confidence (3) appear in the summary as self-reported strong concepts.

## Project layout

```text
FocusLockAI/
├── App/
│   ├── FocusLockAIApp.swift
│   └── StudyStore.swift
├── Core/
│   ├── AI/
│   │   ├── AIProvider.swift
│   │   ├── AIService.swift
│   │   └── AIStreamParser.swift
│   ├── Focus/
│   │   ├── FocusTimer.swift
│   │   └── WindowLockManager.swift
│   ├── Ingestion/
│   │   └── DocumentImporter.swift
│   ├── Preferences/
│   │   └── AppPreferences.swift
│   ├── Security/
│   │   └── KeychainHelper.swift
│   └── Study/
│       └── StudySupport.swift
├── Design/
│   └── DesignSystem.swift
├── Features/
│   ├── Setup/
│   │   ├── SetupView.swift
│   │   └── SessionSummaryView.swift
│   └── Workspace/
│       ├── LockedWorkspaceView.swift
│       ├── TutorView.swift
│       └── EmergencyExitView.swift
├── Models/
│   └── StudyModels.swift
├── Assets.xcassets/
├── FocusLockAI.entitlements
└── Info.plist
FocusLockAITests/
├── AITests.swift
├── DocumentImporterTests.swift
├── FocusTimerTests.swift
├── PreferencesTests.swift
├── StudyStoreStartupTests.swift
├── StudyStoreTutorTests.swift
├── StudySupportTests.swift
└── TestSupport.swift
.github/workflows/macos-ci.yml
```

`FocusLockAI.xcodeproj` is committed with a shared scheme, an app target, and a hosted unit-test target. A 1024px preview of the app icon lives in `docs/AppIcon-1024.png`.

## Validation performed

Environment: macOS 27.0.1 (`26A434`), Xcode 27.3 (`27C47`), Swift 6.4.4, arm64, macOS SDK 27.3. Branch `development/phase-1-stabilization` starts from `main`/`origin/main` at `1827d87510bf908d9911e2cf6d81da87fe6a815e`; Phase 1 changes are local only and were not pushed.

- **Debug build (real Xcode):** `xcodebuild -project FocusLockAI.xcodeproj -scheme FocusLockAI -configuration Debug -destination 'platform=macOS' -derivedDataPath .build/DerivedData CODE_SIGNING_ALLOWED=NO build` — `** BUILD SUCCEEDED **`, zero Swift compiler warnings. The only build log warning is AppIntents metadata extraction being skipped because the app does not link `AppIntents.framework`.
- **Release build (real Xcode):** the same command with `-configuration Release` and `-derivedDataPath .build/DerivedData-Release` — `** BUILD SUCCEEDED **`, zero Swift compiler warnings (same informational AppIntents metadata note).
- **Unit tests (real Xcode test host):** `xcodebuild -project FocusLockAI.xcodeproj -scheme FocusLockAI -configuration Debug -destination 'platform=macOS' -derivedDataPath .build/DerivedData test` — `** TEST SUCCEEDED **`, **94 tests executed, 0 failures** across 10 test classes: AI provider validation (8), AI stream parser (14), AI error mapper (6), app preferences (6), document importer (12), focus timer (9), focus session generation (1), study store startup/persistence/recovery (12), study store tutor/quiz/cancellation (9), study support/analytics/exports/markdown (17).
- **Signed app:** `xcodebuild ... -configuration Release -derivedDataPath .build/DerivedData-Signed build` produced `FocusLockAI.app` signed with **Sign to Run Locally** (ad-hoc, hardened runtime flag present). `codesign --verify --deep --strict --verbose=2` reported `valid on disk` and `satisfies its Designated Requirement`; embedded entitlements include App Sandbox, outgoing network client, and user-selected file read/write. The app was copied to `/Users/samuelkaplan/AgentWorkspace/documents/FocusLockAI.app`.
- **Real app launch:** the signed app was launched with `open`; `pgrep` confirmed the process path under `documents/FocusLockAI.app`, and `CGWindowListCopyWindowInfo` reported the real `FocusLock AI` window as on-screen at 1080×820 points. A window-only `screencapture -l` image was inspected and showed the obsidian/indigo Setup screen (materials drop zone, 50-minute preset, OpenAI `gpt-4o`, disabled Start button, `⌃⇧⌘L` recovery caption, 0-day streak footer). The unrelated `FocusLockPreview` app was not used for this verification; the real app was terminated afterward.
- **Static project checks:** `plutil -lint` passed for `Info.plist`, `FocusLockAI.entitlements`, and `project.pbxproj`; `xmllint --noout` passed for the shared scheme and workspace metadata; asset JSON and PNG icon dimensions were checked; `git diff --check` passed.
- **Not run / not verified:** live OpenAI, Anthropic, Gemini, or Ollama requests (no paid/authenticated provider calls or secrets were used); fullscreen lock takeover, display-change curtains, keyboard monitor, and manual emergency-recovery flows in the running app; Force Quit/logout/OS recovery; Keychain save/delete UI flows with real keys; remote GitHub Actions execution; Developer ID signing or notarization.

## Known limitations

- PDF ingestion uses PDFKit's selectable text. Scanned/image-only PDFs return a clear error until OCR is added. Password-protected PDFs are rejected with a specific message.
- A session's combined reference material is capped at 100,000 characters to avoid oversized requests.
- Tutor requests are single-turn. A "follow-up" is a new request with the notes attached; it does not include prior chat turns in the prompt.
- The quiz decoder expects exactly four distinct non-empty options and an integer `correctIndex` from 0 through 3. Malformed provider output surfaces a friendly error and can be regenerated.
- Default model aliases are preserved from the original app and have not been re-verified against live provider catalogs; use Settings to enter a currently available model.
- The automated test suite is hosted by the app but injects an in-memory SwiftData container, an `AIService` double, a credential-checker double, and a no-op workspace presenter. Real fullscreen window management, keyboard event monitoring, display-change behavior, `URLSession` transport, and live providers are therefore implemented but not covered by automated tests or live verification in Phase 1.
- The default signing configuration is ad hoc. For distribution outside your Mac, configure a Developer ID/App Store signing identity, appropriate provisioning, notarization, and a Keychain Sharing plan.
- Local Keychain access on ad-hoc rebuilds can prompt again because the code signature changes. A stable Apple Development team avoids that.
- CI (`.github/workflows/macos-ci.yml`) is configured but has not been pushed or run remotely.

## Possible next steps

- Adaptive concept mastery and spaced review scheduling
- Structured session plans generated from available time
- Continuity Camera support in Check Work
- Vision OCR, page-aware chunking, local retrieval, and clickable `[Page X]` citations
- Structured grading feedback with normalized image regions for visual annotations
- Local brown/pink noise engine using `AVAudioEngine`
- Provider-reported usage and real cost tracking
