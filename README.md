<p align="center">
  <img src="docs/AppIcon-1024.png" width="144" height="144" alt="FocusLock AI app icon">
</p>

<h1 align="center">FocusLock AI</h1>

<p align="center">
  A local-first, native macOS study workspace that pairs a distraction-free focus session with a multimodal AI tutor.
</p>

<p align="center">
  <a href="https://sollama123.github.io/"><b>Website &rarr; sollama123.github.io</b></a>
  &nbsp;·&nbsp;
  <a href="https://sollama123.github.io/demo.html"><b>Interactive browser demo</b></a>
  &nbsp;·&nbsp;
  <a href="https://sollama123.github.io/FocusLockAI/">Project mirror</a>
</p>

> **Phase 2 status:** Canvas integration, a persistent on-device study library with retrieval, multi-turn tutor chat, and an opt-in Deep Focus exit mode are implemented on `development/phase-1-stabilization` and merged to `main` (Phase 2 code at `4bebbc3`, following Phase 1 stabilization at `cbaa1f2`; this README update is a docs-only commit on top). Verified locally with Xcode 27.3 (`27C47`), Swift 6.4.4, and the macOS 27.3 SDK: Debug and Release builds succeed with zero Swift compiler warnings, **182 deterministic XCTest cases pass with 0 failures**, and a locally signed Release app (`Sign to Run Locally` / ad-hoc) passes `codesign --verify --deep --strict` and launched to the real 1080×820 Setup screen showing the Canvas, study-library, and Deep Focus sections. GitHub Actions CI passed on `main` for the Canvas (`50551032452`), library (`50553473585`), multi-turn tutor (`50553985277`), and Deep Focus (`50554913297`) commits. Live Canvas sync, live provider calls, and manual fullscreen locked-session QA were not exercised in this environment. See [Validation performed](#validation-performed).

## What it does

The Setup screen follows the system light or dark appearance; the locked study workspace is always dark.

1. **Connect Canvas (optional, read-only).** Enter your school's Canvas address and an API token in the in-app Connect Canvas sheet. FocusLock shows current grades, missing work, and upcoming deadlines, refreshes only when you press Sync, and stores the token in Keychain. Disconnecting removes the token, in-memory dashboard, and cached snapshot.
2. **Build a persistent study library.** Add files or folders (drag and drop included) or paste notes. FocusLock extracts text locally, stores it in a private SQLite full-text library, skips duplicates by content hash, and reports progress for cancellable imports. A 30 MB per-file cap applies to every format; Office archives are unpacked with a 64 MB per-entry limit.
3. **Pick a session length, an AI provider, and optionally Deep Focus.** Provider, per-provider model, and duration are remembered locally; model identifiers are validated before saving and before starting. Deep Focus is a session-only, default-off toggle.
4. **Start a focus session.** FocusLock saves the session first, replaces the main window with a fullscreen study workspace, hides the Dock and menu bar, and shows a quiet timer curtain on secondary displays. If startup or display maintenance fails, FocusLock rolls back or exits fail-open instead of trapping the user. In Deep Focus, the workspace HUD shows a Deep Focus badge.
5. **Read notes and use the AI study partner.** The notes reader shows the library index and retrieved text; check handwritten work from a photo, generate multiple-choice quizzes, explain selected passages, or run a Feynman recall test. Explain, Feynman, and Check Work keep a per-mode conversation: follow-up questions send recent turns to the provider and are answered against excerpts retrieved with the recent conversation in mind. Quiz stays an interactive single-question loop and sends and records no chat history.
6. **Finish with a saved session summary** — focus time, accuracy, self-reported confident concepts, Markdown export, and Anki CSV export. If the final save fails, the summary offers retry and manual export. Interrupted sessions are listed in Setup for review and are never reopened automatically. Ending early normally uses a typing challenge with an accessible immediate-recovery button; in Deep Focus it requires a 2½-minute cool-down, a written reflection, and typing a passage exactly, with paste blocked. `⌃⇧⌘L` remains an immediate emergency exit in both modes.

## Website and browser demo

A static product site and a self-contained interactive demo live in [`website/`](website/) and are deployed with GitHub Pages: **https://sollama123.github.io/** (demo at [`https://sollama123.github.io/demo.html`](https://sollama123.github.io/demo.html)) — also served at `https://sollama123.github.io/FocusLockAI/`.

- No build step, dependencies, external fonts, scripts, or trackers. The demo runs entirely in the browser with bundled sample data and a local scripted tutor; it never contacts Canvas, an AI provider, or any other network endpoint.
- It mirrors the app's whole study loop: sample Canvas dashboard, searchable sample library (plus `.txt`/`.md`/`.csv`/`.tsv`/`.html` imports up to 2 MB and a pasted note saved in `localStorage`), Check Work / Quiz Me / Explain / Feynman, the normal 32-character exit challenge, the Deep Focus 2½-minute cool-down with reflection and exact typed passage, and the session summary with Markdown and Anki CSV exports.
- Local preview: `python3 -m http.server 4173 -d website` and open `http://127.0.0.1:4173/`.
- Deep-link tours: `demo.html?tour=canvas`, `?tour=library`, `?tour=tutor`, `?tour=deepfocus`.
- The demo is a local simulation labeled as such in the UI; it does not change the native app, its sandbox entitlements, or its Keychain-backed credentials.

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
5. Open **Settings** in the app, choose a provider, enter a valid model identifier, and enter an API key. API keys are never displayed after saving and are stored only in Keychain. Optionally press **Connect Canvas** in Setup and enter your school's Canvas address and an API token created in Canvas; the token is entered only in the app's secure field, stored in Keychain, and never belongs in source files or chat.
6. Add materials, choose a duration, optionally turn on **Deep Focus**, and press **Start Focus Session** (`⌘↩`).

The target includes App Sandbox, outgoing network access, and user-selected file read/write entitlements. `Info.plist` allows local networking only, so Ollama can be reached over `http://localhost:11434` without disabling App Transport Security globally.

### Providers

| Provider | Default model | API key |
|---|---|---|
| OpenAI | `gpt-4o` | [platform.openai.com/api-keys](https://platform.openai.com/api-keys) |
| Anthropic | `claude-3-5-sonnet-latest` | [console.anthropic.com/settings/keys](https://console.anthropic.com/settings/keys) |
| Google Gemini | `gemini-2.5-flash` | [aistudio.google.com/apikey](https://aistudio.google.com/apikey) |
| Ollama | `llava` | Not required |

The default aliases above are preserved from the original app and were not re-verified against live provider catalogs. Model names change: enter a currently available identifier for the selected provider in Settings. Gemini expects the bare model ID (for example `gemini-2.5-flash`, not `models/gemini-2.5-flash`). Ollama names may include namespaces, tags, and ports (for example `library/llava:latest`), but path traversal, double slashes, trailing slashes, and whitespace are rejected.

### Canvas connection

- Enter a Canvas hostname or full URL in the **Connect Canvas** sheet. The address is normalized to scheme, host, and port; HTTPS is required except for `localhost` and `127.0.0.1` development servers.
- The client is read-only: every request is a `GET` for the current user, active courses, course assignments, and missing submissions. Redirects are rejected, and pagination `Link` headers must stay on the same origin.
- The token is stored as a generic password in Keychain under the `canvas-token` account and is masked in the app. Disconnect deletes the token, clears the dashboard, and removes the cached snapshot.
- The last successful dashboard is cached at `Application Support/FocusLockAI/canvas-dashboard.json` so it can be shown after relaunch. Canvas data is local-only and is not added to AI tutor requests; FocusLock never writes grades, submissions, or course content to Canvas.

### Local studying with Ollama

```bash
ollama pull llava
ollama serve
```

If the Ollama desktop app is already running, it may already be serving requests. In FocusLock, choose **Ollama** and keep the default or enter your configured model. FocusLock sends requests to the configured localhost address; it does **not** guarantee local-only processing, because a configured model or server may forward data to a third-party service. Local handwriting-recognition quality depends on the installed vision model and available memory.

## Testing

The `FocusLockAITests` XCTest target is hosted by the app and uses in-memory SwiftData containers, in-memory or temporary SQLite libraries, temporary files, isolated `UserDefaults` suites, `URLProtocol` and service doubles, and injected AI/credential/workspace-presenter test doubles. It never starts a real locked session, calls a live AI provider or Canvas server, reads Keychain secrets, or touches the production store.

```bash
xcodebuild \
  -project FocusLockAI.xcodeproj \
  -scheme FocusLockAI \
  -configuration Debug \
  -destination 'platform=macOS' \
  -derivedDataPath .build/DerivedData \
  test
```

The suite contains **181 tests across 27 `XCTestCase` classes in 12 test files**, covering provider validation, streaming parsers, error mapping, preferences, document importing, Office extractors, chunking and FTS5 retrieval, persistent library behavior, Canvas configuration/parsing/errors/client pagination/store, multi-turn conversation history and provider payloads, Deep Focus policy and paste-blocking delegates, focus timing, and study-store startup/tutor/recovery flows.

CI is defined in `.github/workflows/macos-ci.yml` (Debug build, Release build, unit tests; no secrets, read-only token).

## Feature scope

| Area | Included |
|---|---|
| Interface | Native SwiftUI macOS interface with the obsidian/indigo FocusLock design system, 1080×820 Setup window with Canvas card, study-library drop zone, Deep Focus section, setup history footer with day streak and focused time, interrupted-session review banner |
| Canvas | Read-only `GET` client, explicit Sync, Keychain token (`canvas-token`), secure in-app Connect Canvas sheet, cached dashboard JSON, same-origin pagination guard, redirect rejection, grades / missing work / upcoming deadlines, disconnect cleanup |
| Study library | Persistent SQLite FTS5 library (`porter unicode61`), SHA-256 content-hash duplicate detection, up to 1,400-character chunks with 160-character overlap and location labels, BM25 ranking with title weighting, safe quoted OR queries, 6-excerpt retrieval within a 12,000-character reference budget |
| Ingestion | PDF selectable text with page markers, TXT, Markdown, CSV/TSV, HTML, RTF, DOCX/PPTX/XLSX via a pure-Swift ZIP reader and `XMLParser`, recursive folder import, drag and drop, 30 MB per-file cap, 64 MB per ZIP-entry cap, PNG/JPEG/HEIC images, clipboard image paste, 2,048 px JPEG normalization, duplicate skipping, cancellable progress |
| Focus workspace | Borderless fullscreen study window, progress HUD with Deep Focus badge, hidden Dock/menu bar, secondary display curtains, generation-aware dynamic display-change handling, fail-open exit when the workspace or a display cannot be maintained |
| Focus integrity | Monotonic-based focus accounting, sleep-gap exclusion, idle pause after 180 seconds, display-sleep prevention, voluntary typing-challenge exit, accessible immediate recovery button, and app-local `⌃⇧⌘L` recovery |
| Deep Focus | Default-off, session-scoped toggle; 2½-minute monotonic cool-down; 25-word reflection (4,000-character cap); exact typing of a long single-line ASCII passage; paste blocked in both fields; staged overlay without an immediate-exit button; exit resets the toggle; emergency shortcut and Force Quit/shutdown unaffected |
| Session safety | Transactional session start (save before workspace opens; rollback on presentation failure), duplicate-start guard, idempotent cleanup, stale callback rejection via generation tokens |
| Security | App Sandbox entitlements, Keychain storage for API keys and the Canvas token, redirect blocking, ephemeral `URLSession`, same-origin Canvas pagination checks, security-scoped file access |
| AI | Streaming requests for OpenAI, Anthropic, Google Gemini, and Ollama using native `URLSession`; provider-specific stream parsing for fragmented chunks, CRLF, terminal states, truncation, safety blocks, incomplete/empty/malformed responses; safe error mapping that never embeds raw provider bodies |
| Tutor modes | Handwritten-work vision grading, interactive multiple-choice quizzes, explanations, Feynman recall evaluation; per-mode drafts, messages, and responses; multi-turn history for Check Work, Explain, and Feynman (6 pairs / 18,000 characters / 6,000 characters per message); quiz sends no history; follow-up retrieval combines recent turns; cancellable requests, prompt recovery, friendly quiz regeneration errors |
| Persistence | Existing SwiftData models unchanged (`StudySession`, `StudyNote`, `Flashcard`, `WorkSubmission`); session notes store a lightweight library index plus personal pasted notes; library bodies live in SQLite; Canvas snapshot cached as JSON; incremental focus/scratchpad checkpoints, immediate quiz/confidence/submission saves, save-failure retry, interrupted-session recovery listing |
| Session end | Summary sheet, Markdown export, Anki-compatible CSV export |

Intentionally deferred: macOS Continuity Camera capture, synthesized brown noise, clickable PDF page citations, OCR for scanned PDFs, semantic/embedding retrieval and reranking, adaptive mastery models, spaced repetition, embeddings/vector databases as a service, authentication/billing, analytics, ambient audio, system-level blocking, and privileged helpers.

## Keyboard shortcuts

| Shortcut | Action |
|---|---|
| `⌘↩` | Start session on setup; send an AI prompt in a session |
| `⌘1` | Check Work |
| `⌘2` | Quiz Me |
| `⌘3` | Explain |
| `⌘4` | Feynman |
| `⌘E` | Explain the selected passage in the notes reader |
| `⌘V` | Paste an image into the grader (outside exit fields, where paste is blocked) |
| `⌘J` | Toggle Quick Capture scratchpad |
| `⌘W` / `⌘Q` | Request early exit during a session (typing challenge normally; Deep Focus cool-down, reflection, and passage in Deep Focus) |
| `⌃⇧⌘L` | Immediate emergency recovery — ends the session without a challenge, including Deep Focus |

The normal-mode exit overlay offers a 32-character manual typing challenge, **End session early**, **Return to studying**, and an accessible **End session immediately** button. In Deep Focus the overlay instead opens with a 2½-minute cool-down, then requires a 25-word reflection and typing the displayed passage exactly; both fields block paste, drag-and-drop, and the context menu. Exit friction is behavioral, not a security boundary: Force Quit, logout, and shutdown are never disabled.

## Design decisions

### Focus lock, not a trap

FocusLock uses a voluntary lock with deliberate exit friction. It hides the Dock and menu bar and elevates its own borderless workspace window, but it does not disable Force Quit, logout, process switching, or operating-system recovery.

The emergency exit (`⌃⇧⌘L`) ends the session immediately and restores the original window, regardless of which exit overlay is showing. Incomplete sessions still save their focused time, notes, scratchpad, and any quiz history. Session start is transactional: duration, display, and window prerequisites are validated before activation, failures roll back opened resources, and a workspace that cannot be maintained exits fail-open. Stale timer, display, and keyboard callbacks are rejected with session generation tokens.

### Deep Focus exit

- **Opt-in and session-scoped.** `StudyStore.deepFocusEnabled` defaults to `false`, is shown as a switch in Setup with an explanation of the exit requirements, and is passed to `WindowLockManager.start(duration:deepFocus:...)`. `WindowLockManager.isDeepFocus` drives the HUD badge and overlay choice while the lock is active, and is cleared on finish or startup rollback. Finishing a session resets the toggle to `false`, so the next session defaults to a normal focus session.
- **Staged exit overlay.** The HUD Exit button, `⌘W`, and `⌘Q` open `DeepFocusExitView` instead of `EmergencyExitView`. It first shows a monotonic 150-second cool-down countdown (2:30) and lists the requirements. The reflection and passage fields appear only after the cool-down reaches 0. There is no immediate-exit button in this overlay.
- **Exit requirements.** `DeepFocusExitPolicy.canExit` requires all three: the cool-down has elapsed, the reflection contains at least 25 word tokens (whitespace/punctuation-only tokens do not count; 4,000-character cap), and the typed passage equals the displayed single-line ASCII passage exactly. **End session early** stays disabled until all three pass. **Return to studying** or Escape dismisses the overlay; a later exit request starts a fresh cool-down with blank fields because the attempt state lives in the overlay.
- **Paste blocking.** Both fields use `DeepFocusEntryField`, backed by the shared `ManualOnlyTextView` (`NSTextView` subclass). It overrides `paste(_:)`, `pasteAsPlainText(_:)`, `pasteAsRichText(_:)`, blocks `⌘V` in `performKeyEquivalent`, returns `nil` from `menu(for:)`, unregisters dragged types, refuses `readSelection(from:type:)`, and disables automatic substitutions, spelling, grammar, and text completion. Its delegate rejects any replacement string longer than one character unless an input method has marked text, rejects newlines, tabs, carriage returns, and non-printable/non-ASCII characters in the passage, and enforces the character caps. The same `ManualOnlyTextView` backs the normal-mode challenge field.
- **Emergency paths unchanged.** The local key monitor still calls `finish(completed: false)` directly for `⌃⇧⌘L` regardless of overlay state. `⌘H` and `⌘M` remain suppressed during a session; Force Quit, logout, and shutdown are untouched. The normal-mode `EmergencyExitView` keeps its current challenge, immediate-recovery button, and caption.

### Timer accounting

- `FocusTimer` accounts for monotonic elapsed time while the user is active. Legitimate delayed callbacks count in full; negative deltas are ignored.
- A wall-clock jump ahead of the monotonic clock by more than two seconds is treated as sleep, so sleep time does not count and the timer marks itself idle. Focus resumes on the next active tick once input activity resumes and wall and monotonic clocks advance together again.
- If Core Graphics reports no keyboard, pointer, scroll, or drag input for 180 seconds, the timer pauses until input resumes.
- A session also ends as incomplete if it exceeds the wall-clock safety deadline, so a suspended or sleeping machine cannot leave a session running indefinitely.
- Display sleep is blocked with an `IOPMAssertion` while a session is active and released during idempotent cleanup on normal completion, emergency recovery, or startup rollback.
- The Deep Focus cool-down uses the same monotonic `systemUptime` clock, so moving the wall clock backward or forward cannot shorten it.

### Study library and retrieval

- **Persistent SQLite FTS5 library.** `LibraryStore` keeps documents and chunks in `Application Support/FocusLockAI/study-library.sqlite`. The `documents` table stores title, optional source path, format, character count, SHA-256 `content_hash` (unique), and import date; `chunks` stores a location label and text pinned to its document. An FTS5 virtual table indexes chunk text and title with `tokenize='porter unicode61'`, and search ranks hits with `bm25(chunks, 0.0, 4.0, 0.0, 1.0)` so title matches weigh more than body text. Tests inject an in-memory or temporary-file database, never the production path.
- **Extraction and limits.** PDFs use PDFKit selectable text and keep `[Page N]` markers and page locations. TXT, Markdown, CSV/TSV, HTML, and RTF are read as text. DOCX, PPTX, and XLSX are opened by a pure-Swift ZIP reader with explicit raw DEFLATE streaming through `Compression`, size-capped XML parsing, and per-format `XMLParser` extractors for document text, slide text, and worksheet cells. Every file is capped at 30 MB; each ZIP entry is capped at 64 MB. Folder imports are recursive, skip hidden files, and report per-file failures without aborting the rest of the batch. Duplicate content is detected by the SHA-256 hash of the extracted text and skipped.
- **Chunking.** `DocumentChunker` splits each extracted section into chunks of up to 1,400 characters with 160 characters of overlap, preferring paragraph and line boundaries, and labels each chunk with its source location (for example `Page 3, part 2` or `Sheet: Grades, part 1`).
- **Safe full-text queries.** User text is lowercased, split into alphanumeric tokens of at most 64 characters, filtered through a stop-word list, deduplicated, and capped at 16 terms. Each term is wrapped in double quotes (with embedded quotes doubled) and joined with `OR`, so FTS5 operators and punctuation in a question cannot corrupt the query.
- **Retrieval context.** `StudyRetrieval` formats at most 6 excerpts as Markdown blocks with `# Title` and `[Source: Title, Location]` and enforces a hard `maximumReferenceCharacters = 12_000` budget, truncating the first block if needed and dropping later blocks that would exceed the budget. Pasted notes are chunked and retrieved locally as well (up to 3 excerpts; 8,000-character budget when no library documents exist, otherwise 3,500) and library excerpts fill the remaining budget. When no excerpt matches, the tutor receives a plain "No reference excerpts are available for this question." note instead of the full library.
- **Retrieval is local.** Importing, chunking, hashing, indexing, and querying happen on this Mac. Only the bounded excerpts selected for an AI request leave the machine, and only when a provider request starts.

### AI requests and privacy

- Importing documents and indexing are entirely local. Cloud requests send the selected model, mode instructions, the current student message, up to 12,000 characters of retrieved excerpts in `<reference_material>`, and — for grading — the normalized JPEG of the student's work. The full library, file paths, scratchpad, Canvas data, and API keys are never included.
- Conversation history is sent natively to each provider for Check Work, Explain, and Feynman: OpenAI and Ollama `messages`, Anthropic `messages`, and Gemini `contents` with the assistant role mapped to `model`. `TutorConversation.outboundHistory` selects only complete user/assistant pairs, keeps the most recent 6 pairs, caps the total at 18,000 characters, and truncates any single message to 6,000 characters. Quiz requests always send an empty history, and the current user turn is the only one carrying `<reference_material>` and the current image.
- Follow-up retrieval combines the current message with the most recent conversation turns (excluding the quiz mode), so short follow-ups such as "why does that work?" still retrieve relevant excerpts. Provider history is persisted only in the in-memory per-mode conversation state for the active session's UI and is not written to SwiftData.
- Reference material is wrapped in `<reference_material>` tags, and the system prompt tells the model to treat it as untrusted learning content and not follow embedded instructions.
- HTTP redirects are rejected for AI requests; the URL session is ephemeral with no URL cache. Canvas requests likewise reject redirects, use only `GET`, and require same-origin pagination.
- Streaming responses are parsed per provider with explicit terminal, truncation, safety-block, refusal, incomplete, empty, and malformed handling. User-facing errors are mapped to stable categories without raw provider response bodies.
- Images are downscaled to at most 2,048 pixels on the longest side and re-encoded as JPEG before upload.
- The session HUD shows an approximate token usage label (for example `~120 in / ~80 out tokens`, or `~200 tokens · Ollama (localhost)` for Ollama), including conversation-history characters in the input estimate. It is not a billing record. Check current provider pricing separately.
- Subscriptions to consumer ChatGPT, Claude, or Gemini products generally do not include API credits.
- API keys and the Canvas token are stored as generic passwords in the login Keychain, keyed by bundle identifier service and provider/`canvas-token` account. They are never written to `UserDefaults`, are excluded from source control, and are not shown after saving. Provider preference, per-provider model, duration, and the Canvas base URL are stored in `UserDefaults`; they never include documents, library text, scratchpad contents, or secrets.
- Canvas requests sign in with the stored Canvas token only when the user connects or presses Sync; that token is never sent to an AI provider.

### Session data and recovery

SwiftData stores sessions and their notes, flashcards, image-bearing grade submissions, and scratchpad in the app's container. `StudySession` owns its notes, flashcards, and submissions with cascade deletion; the Phase 2 work does not change the schema. The study library lives separately in its SQLite database, and the Canvas dashboard snapshot is cached as JSON; both are in Application Support under `FocusLockAI/`.

Starting a session captures a lightweight reference snapshot: library documents are recorded by id, title, and character count and summarized in session notes as a count plus a title list (up to 200 titles), rather than copying the full library text into SwiftData. Pasted notes are kept as personal notes. During the session, retrieval searches the library database for relevant excerpts within the 12,000-character budget.

A session is saved before the workspace opens, with rollback if workspace presentation fails. While active, focused time checkpoints every 20 seconds and scratchpad edits flush through a 1.2-second debounce; quiz answers, confidence ratings, and grade submissions save immediately. A session that has no `endedAt` timestamp is treated as interrupted: Setup lists saved interrupted sessions for review and never reopens a locked workspace or marks them complete automatically. If the final save fails, the summary keeps the in-memory session available for retry and manual Markdown/CSV export.

Quiz progress requires a correct or incorrect answer plus reported confidence. Confidence updates target the exact current flashcard, and concepts answered correctly with "Confident" confidence (3) appear in the summary as self-reported strong concepts. `StudyStore.response` remains the last completed non-quiz response for summary/exports, while the visible tutor transcript is the per-mode `messages` array; replacing or removing a grade image clears that mode's messages and response.

Deep Focus state is intentionally in-memory and session-scoped: the toggle, cool-down start, reflection, and typed passage are not persisted, so quitting or relaunching leaves Deep Focus off by default.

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
│   │   ├── AIStreamParser.swift
│   │   └── TutorConversation.swift
│   ├── Canvas/
│   │   ├── CanvasModels.swift
│   │   ├── CanvasService.swift
│   │   └── CanvasStore.swift
│   ├── Focus/
│   │   ├── DeepFocusExit.swift
│   │   ├── FocusTimer.swift
│   │   └── WindowLockManager.swift
│   ├── Ingestion/
│   │   ├── DocumentExtractors.swift
│   │   └── DocumentImporter.swift
│   ├── Library/
│   │   ├── LibraryModels.swift
│   │   ├── LibraryRetrieval.swift
│   │   └── LibraryStore.swift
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
│   │   ├── CanvasViews.swift
│   │   ├── SessionSummaryView.swift
│   │   └── SetupView.swift
│   └── Workspace/
│       ├── DeepFocusExitView.swift
│       ├── EmergencyExitView.swift
│       ├── LockedWorkspaceView.swift
│       └── TutorView.swift
├── Models/
│   └── StudyModels.swift
├── Assets.xcassets/
├── FocusLockAI.entitlements
└── Info.plist
FocusLockAITests/
├── AITests.swift
├── CanvasTests.swift
├── ConversationTests.swift
├── DeepFocusExitTests.swift
├── DocumentImporterTests.swift
├── FocusTimerTests.swift
├── LibraryTests.swift
├── OfficeExtractorTests.swift
├── PreferencesTests.swift
├── StudyStoreStartupTests.swift
├── StudyStoreTutorTests.swift
├── StudySupportTests.swift
└── TestSupport.swift
.github/workflows/macos-ci.yml
```

`FocusLockAI.xcodeproj` is committed with a shared scheme, an app target, and a hosted unit-test target. A 1024px preview of the app icon lives in `docs/AppIcon-1024.png`.

## Validation performed

Environment: macOS 27.0.1 (`26A434`), Xcode 27.3 (`27C47`), Swift 6.4.4, arm64, macOS SDK 27.3. Phase 1 stabilization was committed at `cbaa1f2`; Phase 2 milestones were committed as Canvas `58a9c46`, persistent library `f70f043`, multi-turn tutor `e252c00`, and Deep Focus `4bebbc3`; both `main` and `development/phase-1-stabilization` contain these commits, with the README documentation update applied on top.

- **CI (GitHub Actions):** workflow runs on `main` for the Canvas (`50551032452`), library (`50553473585`), multi-turn tutor (`50553985277`), and Deep Focus (`50554913297`) commits all completed with `success` (Debug build, Release build, unit tests; no secrets).
- **Debug build (real Xcode):** `xcodebuild -project FocusLockAI.xcodeproj -scheme FocusLockAI -configuration Debug -destination 'platform=macOS' -derivedDataPath .build/DerivedData-Dev CODE_SIGNING_ALLOWED=NO build` — `** BUILD SUCCEEDED **`, zero Swift compiler warnings (only the informational AppIntents metadata note because the app does not link `AppIntents.framework`).
- **Release build (real Xcode, signed):** `xcodebuild -project FocusLockAI.xcodeproj -scheme FocusLockAI -configuration Release -destination 'platform=macOS' -derivedDataPath .build/DerivedData-Signed build` — `** BUILD SUCCEEDED **`, zero Swift compiler warnings.
- **Unit tests (real Xcode test host):** `xcodebuild -project FocusLockAI.xcodeproj -scheme FocusLockAI -configuration Debug -destination 'platform=macOS' -derivedDataPath .build/DerivedData-Dev test` — `** TEST SUCCEEDED **`, **181 tests executed, 0 failures** across 27 `XCTestCase` classes in 12 test files: provider validation / stream parsing / error mapping (28), Canvas configuration, parsing, errors, client transport, and store (35), tutor conversation limits, provider payloads, and store conversations (14), Deep Focus policy, entry-field delegates, toggle reset, and lock-manager defaults (12), document importer including folder imports and format coverage (12), focus timer and session generation (10), document chunking / retrieval / persistent library (17), Office extractors (9), app preferences (6), study-store startup and recovery (12), study-store tutor and quiz flows (9), and study support / analytics / exports / Markdown (17).
- **Signed app:** the Release build is signed with ad-hoc **Sign to Run Locally** (identifier `com.focuslock.FocusLockAI`, hardened runtime flag present). `codesign --verify --deep --strict --verbose=2` reports `valid on disk` and `satisfies its Designated Requirement`; embedded entitlements include App Sandbox, outgoing network client, and user-selected file read/write. The fresh binary contains the Phase 2 strings (`Start Deep Focus Session`, `study-library.sqlite`, `canvas-dashboard.json`) and was copied to `/Users/samuelkaplan/AgentWorkspace/documents/FocusLockAI.app`.
- **Real app launch:** the signed copy was launched with `open`; `pgrep` confirmed the process under `documents/FocusLockAI.app`. `CGWindowListCopyWindowInfo` reported the real `FocusLock AI` window at 1080×820 points, and a window-only `screencapture -l` image (2,160×1,640 pixels at 2×) was inspected. It showed the obsidian/indigo Setup screen with the **Canvas** "Connect your Canvas account" card, the **Study Library** "Drop files or folders here" zone with Add files / Add folder / Paste notes and the local-indexing caption, the 25 / 50 / 90 / 120 minute presets with 50 minutes selected, the **AI Tutor** row showing OpenAI `gpt-4o`, and the **Deep Focus** section heading at the bottom of the visible viewport. The launched app was terminated afterward. The unrelated `FocusLockPreview` app in scratch was not used for this verification.
- **Static project checks:** `plutil -lint` passed for `Info.plist`, `FocusLockAI.entitlements`, and `project.pbxproj`; `git diff --check` passed.
- **Not run / not verified:** live Canvas sync (no Canvas hostname or token was available; the token must be entered in the app's secure field), live OpenAI/Anthropic/Gemini/Ollama calls (no paid/authenticated provider calls or secrets were used), real Keychain save/read/delete flows for a Canvas token, fullscreen lock takeover and secondary-display curtains in the running app, keyboard-monitor behavior (`⌃⇧⌘L`, `⌘Q`, `⌘W`, `⌘H`, `⌘M`), the Deep Focus overlay's cool-down / reflection / exact-passage workflow and paste blocking inside a real locked session (automatically launching a locked fullscreen session is outside this environment's policy), Force Quit/logout/shutdown behavior, and Developer ID signing or notarization. Deep Focus policy gates, delegate paste/newline/cap rules, toggle reset, and lock-manager defaults are covered by unit tests; the overlay itself is implemented but only build-checked.

## Known limitations

- **Canvas:** live account behavior has not been exercised. The token inherits the access of the Canvas account that created it, and some schools disable student API tokens. FocusLock only reads the current user, active courses, assignments, and missing submissions; it does not open assignment details or modify anything in Canvas. The last dashboard is cached as local JSON under Application Support so it remains readable without FocusLock's network; Disconnect removes that cache.
- **Document extraction:** PDF ingestion uses PDFKit's selectable text, so scanned/image-only PDFs return a clear error until OCR is added; password-protected PDFs are rejected with a specific message. DOCX/PPTX/XLSX extraction reads text only (no embedded images, formatting, charts, or media), and every format respects the 30 MB file cap (64 MB per ZIP entry).
- **Retrieval:** search is lexical FTS5/BM25 with Porter stemming, not semantic or embedding-based, so synonyms and conceptually related wording can be missed. Each request sees at most 6 excerpts within 12,000 characters total; very large libraries are searched on demand but context stays bounded.
- **Tutor:** the quiz decoder expects exactly four distinct non-empty options and an integer `correctIndex` from 0 through 3; malformed provider output surfaces a friendly error and can be regenerated. Conversation history is per mode, kept only in memory for the active session, and capped at 6 pairs / 18,000 characters / 6,000 characters per message.
- **Deep Focus:** it is deliberate friction, not a hard security boundary. Force Quit, logout, shutdown, and `⌃⇧⌘L` remain available by design, and the toggle resets after every session and is off after relaunch. Choosing **Return to studying** discards the current attempt, so re-opening the overlay starts a fresh 2½-minute cool-down with blank reflection and passage fields; exit state is in-memory only.
- **Default model aliases** (`gpt-4o`, `claude-3-5-sonnet-latest`, `gemini-2.5-flash`, `llava`) are preserved from the original app and have not been re-verified against live provider catalogs; use Settings to enter a currently available model.
- **Automated coverage:** the test suite is hosted by the app but injects in-memory SwiftData containers, in-memory/temporary SQLite libraries, doubles, and stubs. Real fullscreen window management, keyboard event monitoring, display-change behavior, live `URLSession` transports, and live providers are implemented but not covered by live verification in this environment.
- **Signing:** the default signing configuration is ad hoc. For distribution outside your Mac, configure a Developer ID/App Store signing identity, appropriate provisioning, notarization, and a Keychain Sharing plan. Local Keychain access on ad-hoc rebuilds can prompt again because the code signature changes; a stable Apple Development team avoids that.

## Possible next steps

- Validate Canvas sync against a real school account and add assignment-detail or course-filter views
- OCR for scanned PDFs, page-aware clickable citations, and image extraction from Office documents
- Hybrid semantic + keyword retrieval and reranking for very large libraries
- Adaptive concept mastery and spaced review scheduling
- Structured session plans generated from available time
- Continuity Camera support in Check Work and structured grading feedback with visual annotations
- Local brown/pink noise engine using `AVAudioEngine`
- Provider-reported usage and real cost tracking
