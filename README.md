<p align="center">
  <img src="docs/AppIcon-1024.png" width="144" height="144" alt="FocusLock AI app icon">
</p>

<h1 align="center">FocusLock AI</h1>

<p align="center">
  A local-first, native macOS study workspace that pairs a distraction-free focus session with a multimodal AI tutor.
</p>

> **Build status:** This repository is a source-complete Step 1 implementation for macOS 14+ / Xcode 15+. The source files parse cleanly, and all non-app sources pass a validation-copy type-check using SwiftUI/SwiftData shims. The app has **not** been compiled with full Xcode or launched in the authoring environment. Open `FocusLockAI.xcodeproj` in Xcode to build and run it.

## What it does

1. Choose study materials — PDF (selectable text), Markdown, plain text, or pasted notes.
2. Pick a session length and an AI provider.
3. Start a focus session. The main window is replaced by a fullscreen study workspace, the Dock and menu bar hide, and secondary displays show a quiet timer curtain.
4. Read notes and use the AI study partner: check handwritten work from a photo, generate multiple-choice quizzes, explain selected passages, or run a Feynman recall test.
5. Finish with a saved session summary, including focus time, accuracy, confident concepts, Markdown export, and Anki CSV export.

## Quick start

Requirements:

- macOS 14 Sonoma or newer
- Xcode 15 or newer
- Swift 5.9 or newer (the project uses Swift 5 language mode)
- An API key for OpenAI, Anthropic, or Google Gemini — **or** a local [Ollama](https://ollama.com) installation

Steps:

1. Open `FocusLockAI.xcodeproj`.
2. Select the **FocusLockAI** scheme and **My Mac**.
3. In **Signing & Capabilities**, either choose your Development Team or keep the ad-hoc **Sign to Run Locally** default. A stable Development Team gives the most predictable local Keychain access across rebuilds.
4. Build and run with `⌘R`.
5. Open **Settings** in the app, choose a provider, enter a model identifier, and paste an API key. API keys are never displayed after saving.
6. Add materials, choose a duration, and press **Start Focus Session** (`⌘↩`).

The target already includes App Sandbox, outgoing network access, and user-selected file read/write entitlements. `Info.plist` allows local networking only, so Ollama can be reached over `http://localhost:11434` without disabling App Transport Security globally.

### Providers

| Provider | Default model | API key |
|---|---|---|
| OpenAI | `gpt-4o` | [platform.openai.com/api-keys](https://platform.openai.com/api-keys) |
| Anthropic | `claude-3-5-sonnet-latest` | [console.anthropic.com/settings/keys](https://console.anthropic.com/settings/keys) |
| Google Gemini | `gemini-2.5-flash` | [aistudio.google.com/apikey](https://aistudio.google.com/apikey) |
| Ollama | `llava` | Not required |

Model names change. Override the **Model identifier** in Settings at any time; the bare model ID is expected (for example `gemini-2.5-flash`, not `models/gemini-2.5-flash`).

### Local studying with Ollama

```bash
ollama pull llava
ollama serve
```

If the Ollama desktop app is already running, it may already be serving requests. In FocusLock, choose **Ollama** and keep the model as `llava`. Local handwriting-recognition quality depends on the installed vision model and available memory.

## Feature scope

| Area | Included |
|---|---|
| Interface | Native SwiftUI macOS interface with the obsidian/indigo FocusLock design system, setup history footer with day streak and focused time |
| Focus workspace | Borderless fullscreen study window, progress HUD, hidden Dock/menu bar, secondary display curtains, dynamic display-change handling |
| Focus integrity | Display-sleep prevention, idle detection with timer pause, voluntary typing-challenge exit, immediate emergency recovery shortcut |
| Security | App Sandbox entitlements, local Keychain API-key storage, redirect blocking, security-scoped file access |
| Ingestion | PDF selectable text with page markers, Markdown, TXT, pasted notes, PNG/JPEG/HEIC images, clipboard image paste |
| AI | Streaming requests for OpenAI, Anthropic, Google Gemini, and local Ollama using native `URLSession` |
| Tutor modes | Handwritten-work vision grading, interactive multiple-choice quizzes, explanations, Feynman recall evaluation |
| Study tools | Notes reader with selection-to-explain, scratchpad, quiz confidence tracking, flashcard generation |
| Persistence | SwiftData models for sessions, notes, flashcards, submissions, and scratchpad |
| Session end | Summary sheet, Markdown export, Anki-compatible CSV export |

Intentionally deferred: macOS Continuity Camera capture, synthesized brown noise, clickable PDF page citations, exact provider-reported billing, OCR for scanned PDFs, retrieval over large textbooks, and adaptive mastery models.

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

The typing challenge intentionally blocks paste, drag-and-drop, and the context menu. It is behavioral friction, not a security boundary.

## Design decisions

### Focus lock, not a trap

FocusLock uses a voluntary lock with deliberate exit friction. It hides the Dock and menu bar and elevates its own borderless workspace window, but it does not disable Force Quit, logout, process switching, or operating-system recovery.

The emergency exit (`⌃⇧⌘L`) closes the session immediately and restores the original window. Incomplete sessions still save their focused time, notes, scratchpad, and any quiz history.

### Timer accounting

- The timer ticks four times per second and accounts for elapsed wall time only while the user is active.
- If Core Graphics reports no keyboard, pointer, scroll, or drag input for three minutes, the timer is marked idle and paused until input resumes.
- A session also ends as incomplete if it exceeds a wall-clock safety limit, so a suspended or sleeping machine cannot leave a session running indefinitely.
- Display sleep is blocked with an `IOPMAssertion` while a session is active and released on exit.

### API-key storage

Keys are stored as generic passwords through Apple's Security framework, keyed by bundle identifier service and provider account. They are never written to `UserDefaults`, are excluded from source control, and are not shown after saving. Cloud requests sign in with the stored key only when the user initiates an AI action.

This repository uses macOS's non-synchronizing file-based login keychain rather than the data protection keychain. The data protection keychain requires a provisioning-profile-backed keychain access group; ad-hoc and "Sign to Run Locally" builds get `errSecMissingEntitlement` without one. Moving to the data protection keychain is a deliberate shipping step once the app has a proper Keychain Sharing entitlement and provisioning profile.

### AI requests and privacy

- Importing documents is entirely local. Materials are sent only when an AI request starts.
- Each cloud request sends the selected model, mode instructions, reference notes, the student's message, and — for grading only — the normalized JPEG of their work.
- Images are downscaled to at most 2,048 pixels on the longest side and re-encoded as JPEG before upload.
- Reference material is wrapped in `<reference_material>` tags, and the system prompt tells the model to treat it as untrusted learning content and not follow embedded instructions.
- HTTP redirects are rejected for AI requests.
- The session HUD shows an approximate token-based cost estimate for cloud providers. It is illustrative only and is not a billing record. Check current provider pricing separately.
- Subscriptions to consumer ChatGPT, Claude, or Gemini products generally do not include API credits.

### Session data

SwiftData stores sessions and their notes, flashcards, image-bearing grade submissions, and scratchpad in the app's container. `StudySession` owns its notes, flashcards, and submissions with cascade deletion. A session is saved before the workspace opens and again when it finishes.

Quiz progress requires a correct or incorrect answer plus reported confidence. Concepts marked correct with "Confident" confidence appear in the summary as strong concepts.

## Project layout

```text
FocusLockAI/
├── App/
│   ├── FocusLockAIApp.swift
│   └── StudyStore.swift
├── Core/
│   ├── AI/
│   │   ├── AIProvider.swift
│   │   └── AIService.swift
│   ├── Focus/
│   │   └── WindowLockManager.swift
│   ├── Ingestion/
│   │   └── DocumentImporter.swift
│   └── Security/
│       └── KeychainHelper.swift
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
```

`FocusLockAI.xcodeproj` is committed with a shared scheme and all source/resource references. A 1024px preview of the app icon lives in `docs/AppIcon-1024.png`.

## Validation performed

The authoring environment has Swift 6.4 Command Line Tools but no full Xcode installation, so these checks were run without starting the app:

- `swiftc -frontend -parse` across every Swift source file: passed.
- Type-check of all non-entry-point sources against a validation-only copy that substitutes inert shims for SwiftUI/SwiftData property-wrapper and model macros: passed with no type errors.
- The entry point was checked manually against the SDK's SwiftUI/SwiftData interface declarations.
- `plutil -lint` on `project.pbxproj`, `Info.plist`, `FocusLockAI.entitlements`, and asset JSON: passed.
- Xcode project uses Xcode 14-era object format (`objectVersion = 56`) so Xcode 15 can open it.
- **Not run:** `xcodebuild`, asset-catalog compilation, code signing, app launch, live provider calls, or UI/runtime testing. Those require a full Xcode installation.

## Known limitations

- PDF ingestion uses PDFKit's selectable text. Scanned/image-only PDFs return a clear error until OCR is added.
- A session's combined reference material is capped at 100,000 characters to avoid oversized requests.
- Tutor requests are single-turn. A "follow-up" is a new request with the notes attached; it does not include prior chat turns in the prompt.
- The quiz decoder expects four options and an integer `correctIndex` from 0 through 3. Malformed provider output surfaces an error and can be retried.
- Model aliases and provider API behavior evolve. Use Settings to point at a currently available model.
- The default signing configuration is ad hoc. For distribution outside your Mac, configure a Developer ID/App Store signing identity, appropriate provisioning, notarization, and a Keychain Sharing plan.
- Local Keychain access on ad-hoc rebuilds can prompt again because the code signature changes. A stable Apple Development team avoids that.

## Possible next steps

- Adaptive concept mastery and spaced review scheduling
- Structured session plans generated from available time
- Continuity Camera support in Check Work
- Vision OCR, page-aware chunking, local retrieval, and clickable `[Page X]` citations
- Structured grading feedback with normalized image regions for visual annotations
- Local brown/pink noise engine using `AVAudioEngine`
- Provider-reported usage and real cost tracking
