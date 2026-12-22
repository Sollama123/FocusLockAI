import SwiftUI
import SwiftData
import UniformTypeIdentifiers

struct SetupView: View {
    @Bindable var store: StudyStore

    @Environment(\.modelContext)
    private var context

    @Query(
        sort: \StudySession.startedAt,
        order: .reverse
    )
    private var history: [StudySession]

    @State private var showSettings = false

    @State private var canvas: CanvasStore

    @State private var showImporter = false

    @State private var showFolderImporter = false

    @State private var showAllLibrary = false

    @State private var isTargeted = false

    @State private var pastingNotes = false

    @State private var interruptedReview: StudySession?

    @State private var pastReview: StudySession?

    @State private var documentToRemove: LibraryDocument?

    private let presets = [25, 50, 90, 120]

    init(store: StudyStore, canvas: CanvasStore? = nil) {
        self.store = store
        _canvas = State(initialValue: canvas ?? CanvasStore())
    }

    var body: some View {
        ZStack {
            FL.canvas.ignoresSafeArea()

            VStack(spacing: 0) {
                header

                ScrollView {
                    VStack(
                        alignment: .leading,
                        spacing: 24
                    ) {
                        introduction

                        if !interruptedSessions.isEmpty,
                           !store.lock.isActive,
                           !store.isStarting {
                            interruptedBanner
                        }

                        durationSection

                        materialSection

                        providerSection

                        deepFocusSection

                        CanvasSectionView(canvas: canvas)

                        recentSessions
                    }
                    .frame(maxWidth: 610)
                    .padding(.horizontal, 40)
                    .padding(.vertical, 24)
                    .frame(maxWidth: .infinity)
                }

                Divider()

                VStack(spacing: 8) {
                    startButton
                    historyFooter
                }
                .frame(maxWidth: 610)
                .padding(.horizontal, 40)
                .padding(.vertical, 14)
            }
        }
        .foregroundStyle(FL.primaryText)
        .tint(FL.accent)
        .frame(
            minWidth: 820,
            minHeight: 680
        )
        .task(id: store.provider) {
            await store.refreshTutorKey()
        }
        .onChange(of: showSettings) { _, visible in
            if !visible {
                Task { await store.refreshTutorKey() }
            }
        }
        .sheet(item: $pastReview) { session in
            SessionSummaryView(session: session, isPastReview: true)
        }
        .confirmationDialog(
            "Remove “\(documentToRemove?.title ?? "")” from your library?",
            isPresented: Binding(
                get: { documentToRemove != nil },
                set: { if !$0 { documentToRemove = nil } }
            )
        ) {
            Button("Remove", role: .destructive) {
                if let id = documentToRemove?.id {
                    store.removeLibraryDocument(id)
                }
            }
        } message: {
            Text("The original file on your Mac is not touched.")
        }
        .sheet(isPresented: $showSettings) {
            BYOKSettingsView(store: store)
        }
        .sheet(
            isPresented: Binding(
                get: { store.summary != nil },
                set: { visible in
                    if !visible {
                        store.dismissSummary()
                    }
                }
            )
        ) {
            if let session = store.summary {
                SessionSummaryView(
                    session: session,
                    store: store
                )
            }
        }
        .sheet(
            isPresented: Binding(
                get: { interruptedReview != nil },
                set: { visible in
                    if !visible {
                        interruptedReview = nil
                    }
                }
            )
        ) {
            if let session = interruptedReview {
                SessionSummaryView(
                    session: session,
                    store: store,
                    isInterruptedReview: true
                )
            }
        }
        .fileImporter(
            isPresented: $showImporter,
            allowedContentTypes:
                DocumentImporter.documentTypes,
            allowsMultipleSelection: true
        ) { result in

            switch result {
            case .success(let urls):
                store.importDocuments(urls)

            case .failure(let error):
                store.errorMessage =
                    error.localizedDescription
            }
        }
        .fileImporter(
            isPresented: $showFolderImporter,
            allowedContentTypes: [.folder],
            allowsMultipleSelection: true
        ) { result in

            switch result {
            case .success(let urls):
                store.importDocuments(urls)

            case .failure(let error):
                store.errorMessage =
                    error.localizedDescription
            }
        }
        .alert(
            "FocusLock",
            isPresented: Binding(
                get: {
                    store.errorMessage != nil
                    && !store.lock.isActive
                },
                set: { visible in
                    if !visible {
                        store.errorMessage = nil
                    }
                }
            )
        ) {
            Button("OK", role: .cancel) {
                store.errorMessage = nil
            }
        } message: {
            Text(store.errorMessage ?? "")
        }
    }

    private var header: some View {
        HStack {
            FocusLogo()

            Spacer()

            Button {
                showSettings = true
            } label: {
                Image(systemName: "gearshape")
            }
            .buttonStyle(IconButtonStyle())
            .help("API Keys and Model Settings")
            .accessibilityLabel("Settings")
        }
        .padding(.horizontal, 28)
        // Leaves the window's traffic lights clear in the hidden-title-bar window.
        .padding(.top, 18)
        .frame(height: 80)
        .overlay(alignment: .bottom) {
            FL.border.frame(height: 1)
        }
    }

    private var introduction: some View {
        VStack(alignment: .leading, spacing: 9) {
            Text("Start a focus session")
                .font(
                    .system(
                        size: 30,
                        weight: .semibold
                    )
                )
                .tracking(-0.8)

            Text(
                "Pick a length and press Start. Everything below is optional."
            )
            .font(.system(size: 15))
            .foregroundStyle(FL.secondaryText)
        }
    }

    private var visibleLibraryDocuments: [LibraryDocument] {
        let documents = store.library.documents

        return showAllLibrary
            ? documents
            : Array(documents.prefix(6))
    }

    private var materialSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            SectionCaption("Study material (optional)")

            VStack(spacing: 10) {
                Image(systemName: "books.vertical")
                    .font(.system(size: 30))
                    .foregroundStyle(
                        isTargeted
                            ? FL.accentLight
                            : FL.secondaryText
                    )

                VStack(spacing: 6) {
                    Text("Drop files or folders here")
                        .font(.system(
                            size: 16,
                            weight: .medium
                        ))

                    Text(
                        "PDF, Word, PowerPoint, Excel, HTML, RTF, CSV, Markdown, or text"
                    )
                    .font(.caption)
                    .foregroundStyle(FL.muted)
                    .multilineTextAlignment(.center)
                }

                HStack(spacing: 14) {
                    Button("Add files") {
                        showImporter = true
                    }

                    Button("Add folder") {
                        showFolderImporter = true
                    }

                    Button(
                        pastingNotes
                            ? "Hide notes"
                            : "Paste notes"
                    ) {
                        withAnimation(FL.spring) {
                            pastingNotes.toggle()
                        }
                    }
                }
                .buttonStyle(.bordered)
            }
            .frame(maxWidth: .infinity)
            .frame(height: 166)
            .background(
                RoundedRectangle(cornerRadius: 16)
                    .fill(
                        isTargeted
                            ? FL.accent.opacity(0.08)
                            : FL.surface
                    )
            )
            .overlay(
                RoundedRectangle(cornerRadius: 16)
                    .strokeBorder(
                        isTargeted
                            ? FL.accent
                            : Color.primary.opacity(0.15),
                        style: StrokeStyle(
                            lineWidth: 1,
                            dash: [6, 5]
                        )
                    )
            )
            .dropDestination(for: URL.self) {
                urls, _ in

                store.importDocuments(urls)

                return !urls.isEmpty

            } isTargeted: { hovering in
                withAnimation(FL.spring) {
                    isTargeted = hovering
                }
            }

            Text(
                "Files are indexed on this Mac in a private study library. The tutor only receives excerpts relevant to your request."
            )
            .font(.caption)
            .foregroundStyle(FL.muted)
            .fixedSize(horizontal: false, vertical: true)

            if let libraryError = store.library.loadError {
                Text(libraryError)
                    .font(.caption)
                    .foregroundStyle(FL.danger)
                    .fixedSize(horizontal: false, vertical: true)
            }

            if store.isImportingDocuments {
                HStack(spacing: 10) {
                    ProgressView()
                        .controlSize(.small)

                    Text(importProgressText)
                        .font(.caption)
                        .foregroundStyle(FL.secondaryText)
                        .lineLimit(1)

                    Spacer()

                    Button("Cancel") {
                        store.cancelDocumentImports()
                    }
                    .buttonStyle(.plain)
                    .font(.caption)
                    .foregroundStyle(FL.muted)
                }
                .padding(.horizontal, 14)
                .padding(.vertical, 9)
                .flSurface(radius: 10)
            }

            if let feedback = store.importFeedback,
               !feedback.isEmpty {
                Text(feedback)
                    .font(.caption)
                    .foregroundStyle(
                        feedback.contains("Could not import")
                            || feedback.contains("could not be used")
                            ? FL.danger
                            : FL.secondaryText
                    )
                    .fixedSize(horizontal: false, vertical: true)
                    .textSelection(.enabled)
            }

            if !store.library.documents.isEmpty {
                HStack {
                    Text("Saved library")

                    Spacer()

                    Text(
                        "\(store.library.documents.count) file\(store.library.documents.count == 1 ? "" : "s")"
                    )
                }
                .font(.caption)
                .foregroundStyle(FL.muted)
                .padding(.top, 2)

                ForEach(visibleLibraryDocuments) { document in
                    HStack(spacing: 12) {
                        Image(systemName: "doc.text")
                            .foregroundStyle(FL.accentLight)

                        VStack(
                            alignment: .leading,
                            spacing: 3
                        ) {
                            Text(document.title)
                                .lineLimit(1)

                            Text(
                                "\(document.format) · \(document.characterCount.formatted()) characters"
                            )
                            .font(.caption)
                            .foregroundStyle(FL.muted)
                        }

                        Spacer()

                        Button {
                            documentToRemove = document
                        } label: {
                            Image(systemName: "xmark")
                        }
                        .buttonStyle(IconButtonStyle())
                        .help("Remove \(document.title) from your library")
                        .accessibilityLabel("Remove \(document.title)")
                    }
                    .padding(.horizontal, 14)
                    .padding(.vertical, 9)
                    .flSurface(radius: 10)
                }

                if store.library.documents.count > 6 {
                    Button(
                        showAllLibrary
                            ? "Show fewer"
                            : "Show all \(store.library.documents.count) files"
                    ) {
                        withAnimation(FL.spring) {
                            showAllLibrary.toggle()
                        }
                    }
                    .buttonStyle(.plain)
                    .font(.caption)
                    .foregroundStyle(FL.accentLight)
                }
            }

            if pastingNotes {
                TextEditor(text: $store.pastedNotes)
                    .font(.system(size: 14))
                    .scrollContentBackground(.hidden)
                    .accessibilityLabel("Pasted notes")
                    .frame(minHeight: 140)
                    .padding(12)
                    .flSurface(radius: 12)
                    .transition(
                        .opacity.combined(
                            with: .move(edge: .top)
                        )
                    )
            }

            if store.hasNotes {
                HStack {
                    Text(
                        "Reference material: \(store.referenceCharacterCount.formatted()) characters"
                    )

                    Spacer()
                }
                .font(.caption)
                .foregroundStyle(FL.muted)
            }
        }
    }

    private var importProgressText: String {
        guard let progress = store.importProgress else {
            return "Preparing import…"
        }

        if let title = progress.currentTitle,
           !title.isEmpty {
            return "Importing \(min(progress.completed + 1, progress.total)) of \(progress.total): \(title)"
        }

        return "Preparing import… \(progress.completed) of \(progress.total)"
    }

    private var interruptedSessions: [StudySession] {
        StudyRecovery.interruptedSessions(
            from: history.filter {
                $0.id != store.session?.id
            }
        )
    }

    private var interruptedBanner: some View {
        VStack(alignment: .leading, spacing: 10) {
            Label(
                interruptedSessions.count == 1
                    ? "Interrupted session found"
                    : "\(interruptedSessions.count) interrupted sessions found",
                systemImage: "clock.badge.exclamationmark"
            )
            .font(.headline)
            .foregroundStyle(FL.accentLight)

            Text(
                "Saved progress was preserved. Interrupted sessions are not marked complete and are never reopened in a locked workspace automatically."
            )
            .font(.caption)
            .foregroundStyle(FL.secondaryText)

            ForEach(
                interruptedSessions.prefix(3),
                id: \.id
            ) { session in
                HStack(spacing: 10) {
                    VStack(
                        alignment: .leading,
                        spacing: 2
                    ) {
                        Text(
                            session.startedAt.formatted(
                                date: .abbreviated,
                                time: .shortened
                            )
                        )
                        .font(.caption)

                        Text(
                            "\(session.focusedSeconds / 60)m focused saved"
                        )
                        .font(.caption2)
                        .foregroundStyle(FL.muted)
                    }

                    Spacer()

                    Button("Review") {
                        interruptedReview = session
                    }
                    .buttonStyle(.bordered)

                    Button("Dismiss") {
                        store.closeInterrupted(session, context: context)
                    }
                    .buttonStyle(.bordered)
                    .help("Stop flagging this session. It moves to Recent sessions.")
                }
            }

            if interruptedSessions.count > 3 {
                Text(
                    "Plus \(interruptedSessions.count - 3) older interrupted session\(interruptedSessions.count - 3 == 1 ? "" : "s")."
                )
                .font(.caption2)
                .foregroundStyle(FL.muted)
            }
        }
        .padding(16)
        .frame(
            maxWidth: .infinity,
            alignment: .leading
        )
        .flSurface(radius: 12)
    }

    private var durationSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            SectionCaption("Session length")

            HStack(spacing: 9) {
                ForEach(presets, id: \.self) { minutes in
                    Button {
                        withAnimation(FL.spring) {
                            store.durationMinutes = minutes
                        }
                    } label: {
                        Text("\(minutes) min")
                            .font(.system(
                                size: 13,
                                weight: .medium
                            ))
                            .frame(maxWidth: .infinity)
                            .frame(height: 40)
                            .foregroundStyle(
                                store.durationMinutes == minutes
                                    ? FL.accentLight
                                    : FL.secondaryText
                            )
                            .background(
                                RoundedRectangle(
                                    cornerRadius: 10
                                )
                                .fill(
                                    store.durationMinutes == minutes
                                        ? FL.accent.opacity(0.16)
                                        : FL.surface
                                )
                            )
                            .overlay(
                                RoundedRectangle(
                                    cornerRadius: 10
                                )
                                .stroke(
                                    store.durationMinutes == minutes
                                        ? FL.accent.opacity(0.7)
                                        : FL.border
                                )
                            )
                    }
                    .buttonStyle(.plain)
                    .accessibilityAddTraits(store.durationMinutes == minutes ? .isSelected : [])
                }
            }

            HStack {
                Text("Custom duration")
                    .foregroundStyle(FL.secondaryText)

                Spacer()

                Stepper(
                    "\(store.durationMinutes) minutes",
                    value: $store.durationMinutes,
                    in: 1...240
                )
                .fixedSize()
            }
            .font(.caption)
        }
    }

    private var providerSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            SectionCaption("AI tutor")

            HStack(spacing: 12) {
                Image(systemName: "sparkles")
                    .foregroundStyle(FL.accentLight)

                Picker(
                    "Provider",
                    selection: Binding(
                        get: { store.provider },
                        set: {
                            store.selectProvider($0)
                        }
                    )
                ) {
                    ForEach(AIProvider.allCases) { provider in
                        Text(provider.rawValue)
                            .tag(provider)
                    }
                }
                .labelsHidden()
                .frame(width: 175)

                Spacer()

                Text(store.model)
                    .font(
                        .system(
                            size: 12,
                            design: .monospaced
                        )
                    )
                    .foregroundStyle(FL.secondaryText)
                    .lineLimit(1)

                Button {
                    showSettings = true
                } label: {
                    Image(
                        systemName: "key.horizontal"
                    )
                }
                .buttonStyle(IconButtonStyle())
                .help("API key and model")
                .accessibilityLabel("API key and model")
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 10)
            .flSurface(radius: 12)

            if let error = store.modelValidationError {
                Text(error)
                    .font(.caption)
                    .foregroundStyle(FL.danger)
                    .fixedSize(horizontal: false, vertical: true)
            } else if store.tutorKeyMissing == true {
                Text("No \(store.provider.rawValue) API key saved. You can still focus; add a key to use the tutor.")
                    .font(.caption)
                    .foregroundStyle(FL.warning)
                    .fixedSize(horizontal: false, vertical: true)
            }

            Text(
                store.provider == .ollama
                    ? "Ollama requests go to http://localhost:11434 using your configured model. A model may forward data to a third-party service; FocusLock does not guarantee local-only processing."
                    : "When you ask the tutor, your question, relevant excerpts and any work photo are sent to \(store.provider.rawValue)."
            )
            .font(.caption)
            .foregroundStyle(FL.muted)
            .fixedSize(horizontal: false, vertical: true)
        }
    }

    private var deepFocusSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            SectionCaption("Deep Focus")

            VStack(alignment: .leading, spacing: 12) {
                HStack(spacing: 12) {
                    Image(systemName: "lock.shield")
                        .font(.system(size: 18))
                        .foregroundStyle(
                            store.deepFocusEnabled
                                ? FL.accentLight
                                : FL.secondaryText
                        )
                        .frame(width: 24)

                    VStack(
                        alignment: .leading,
                        spacing: 3
                    ) {
                        Text("Hard-to-exit focus session")
                            .font(.system(
                                size: 14,
                                weight: .medium
                            ))

                        Text(
                            "Optional for this session. Off by default."
                        )
                        .font(.caption)
                        .foregroundStyle(FL.secondaryText)
                    }

                    Spacer()

                    Toggle(
                        "Deep Focus",
                        isOn: $store.deepFocusEnabled
                    )
                    .labelsHidden()
                    .toggleStyle(.switch)
                }

                if store.deepFocusEnabled {
                    Divider()

                    VStack(
                        alignment: .leading,
                        spacing: 8
                    ) {
                        deepFocusDetail(
                            "Wait out a 2½-minute cool-down before the exit steps appear.",
                            systemImage: "timer"
                        )

                        deepFocusDetail(
                            "Write a reflection of at least \(DeepFocusExitPolicy.minimumReflectionWords) words.",
                            systemImage: "square.and.pencil"
                        )

                        deepFocusDetail(
                            "Type a long passage exactly. Paste is blocked in both fields.",
                            systemImage: "keyboard"
                        )
                    }

                    Text(
                        "Applies only to the next session. Emergency recovery ⌃⇧⌘L still ends a session immediately, and Force Quit or shutdown is never blocked."
                    )
                    .font(.caption)
                    .foregroundStyle(FL.muted)
                    .fixedSize(
                        horizontal: false,
                        vertical: true
                    )
                }
            }
            .padding(16)
            .frame(
                maxWidth: .infinity,
                alignment: .leading
            )
            .flSurface(radius: 12)
        }
    }

    private func deepFocusDetail(
        _ text: String,
        systemImage: String
    ) -> some View {
        HStack(alignment: .top, spacing: 10) {
            Image(systemName: systemImage)
                .foregroundStyle(FL.accentLight)
                .frame(width: 18)

            Text(text)
                .font(.system(size: 13))
                .foregroundStyle(FL.secondaryText)
                .fixedSize(
                    horizontal: false,
                    vertical: true
                )
        }
    }

    private var startButton: some View {
        VStack(spacing: 8) {
            Button {
                Task {
                    _ = await store.begin(
                        context: context
                    )
                }

            } label: {
                HStack(spacing: 9) {
                    if store.isStarting {
                        ProgressView()
                            .controlSize(.small)
                    } else {
                        Image(
                            systemName: store.deepFocusEnabled
                                ? "lock.shield.fill"
                                : "lock.fill"
                        )
                    }

                    Text(
                        store.deepFocusEnabled
                            ? "Start Deep Focus Session"
                            : "Start Focus Session"
                    )
                }
            }
            .buttonStyle(PrimaryButtonStyle())
            .disabled(
                store.isStarting
                || store.isImportingDocuments
            )
            .keyboardShortcut(.return, modifiers: .command)

            if store.isImportingDocuments {
                Text("Wait for imports to finish, or cancel them before starting.")
                    .font(.caption)
                    .foregroundStyle(FL.warning)
            }

            if store.deepFocusEnabled {
                Text(
                    "Deep Focus is on for this session: ending early takes a cool-down, a written reflection, and typing a passage exactly."
                )
                .font(.caption)
                .foregroundStyle(FL.warning)
                .multilineTextAlignment(.center)
                .fixedSize(
                    horizontal: false,
                    vertical: true
                )
            }

            Text(
                "⌘↩ starts · ⌃⇧⌘L ends a session at any time"
            )
            .font(.caption)
            .foregroundStyle(FL.muted)
        }
    }

    private var pastSessions: [StudySession] {
        Array(
            history
                .lazy
                .filter { $0.endedAt != nil && $0.id != store.session?.id }
                .prefix(5)
        )
    }

    private var recentSessions: some View {
        VStack(alignment: .leading, spacing: 10) {
            SectionCaption("Recent sessions")

            if pastSessions.isEmpty {
                Text("Finished sessions appear here, with notes, quiz results and export.")
                    .font(.caption)
                    .foregroundStyle(FL.muted)
            }

            ForEach(pastSessions, id: \.id) { session in
                Button {
                    pastReview = session
                } label: {
                    HStack {
                        Text(session.startedAt.formatted(date: .abbreviated, time: .shortened))

                        Spacer()

                        Text(
                            "\(session.focusedSeconds / 60) of \(session.plannedSeconds / 60) min"
                                + (session.completed ? " · completed" : "")
                        )
                        .foregroundStyle(FL.secondaryText)

                        Image(systemName: "chevron.right")
                            .foregroundStyle(FL.muted)
                    }
                    .font(.callout)
                    .padding(.horizontal, 14)
                    .padding(.vertical, 10)
                    .flSurface(radius: 10)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
            }
        }
    }

    private var streak: Int {
        StudyAnalytics.streak(
            completedDates: history
                .filter { $0.completed }
                .map(\.startedAt),
            calendar: .current,
            now: Date()
        )
    }

    private var historyFooter: some View {
        let seconds = StudyAnalytics.totalFocusedSeconds(
            sessions: history
        )

        return HStack(spacing: 16) {
            Spacer()

            Label(
                "\(streak) day streak",
                systemImage: "flame"
            )

            Circle()
                .fill(FL.muted)
                .frame(width: 3, height: 3)

            Label(
                "\(seconds / 3600)h \((seconds % 3600) / 60)m focused",
                systemImage: "clock"
            )

            Spacer()
        }
        .font(.caption)
        .foregroundStyle(FL.muted)
    }
}

struct BYOKSettingsView: View {
    @Bindable var store: StudyStore

    @Environment(\.dismiss)
    private var dismiss

    @State private var apiKey = ""

    @State private var hasKey = false

    @State private var message = ""

    @State private var failed = false

    @State private var working = false

    var body: some View {
        VStack(alignment: .leading, spacing: 24) {
            HStack {
                VStack(
                    alignment: .leading,
                    spacing: 6
                ) {
                    Text("AI connection")
                        .font(
                            .system(
                                size: 23,
                                weight: .semibold
                            )
                        )

                    Text("Bring your own API key.")
                        .foregroundStyle(FL.secondaryText)
                }

                Spacer()

                Button {
                    dismiss()
                } label: {
                    Image(systemName: "xmark")
                }
                .buttonStyle(IconButtonStyle())
                .keyboardShortcut(.cancelAction)
                .accessibilityLabel("Close")
            }

            Picker(
                "Provider",
                selection: Binding(
                    get: { store.provider },
                    set: {
                        store.selectProvider($0)

                        apiKey = ""
                        message = ""
                        hasKey = false
                    }
                )
            ) {
                ForEach(AIProvider.allCases) { provider in
                    Text(provider.rawValue)
                        .tag(provider)
                }
            }
            .pickerStyle(.segmented)
            .labelsHidden()
            .disabled(working || store.session != nil)

            VStack(alignment: .leading, spacing: 10) {
                SectionCaption("Model identifier")

                TextField(
                    "Model",
                    text: Binding(
                        get: { store.model },
                        set: { store.setModel($0) }
                    )
                )
                .textFieldStyle(.plain)
                .disabled(store.session != nil)
                .font(
                    .system(
                        size: 13,
                        design: .monospaced
                    )
                )
                .padding(13)
                .flSurface(radius: 10)

                if let error = store.modelValidationError {
                    Text(error)
                        .font(.caption)
                        .foregroundStyle(FL.danger)
                        .fixedSize(horizontal: false, vertical: true)
                }

                Text(
                    "Model names change. Enter a currently available identifier for the selected provider."
                )
                .font(.caption)
                .foregroundStyle(FL.muted)
                .fixedSize(horizontal: false, vertical: true)
            }

            if store.provider.requiresAPIKey {
                VStack(
                    alignment: .leading,
                    spacing: 10
                ) {
                    HStack {
                        SectionCaption("API key")

                        Spacer()

                        if hasKey {
                            Label(
                                "Saved in Keychain",
                                systemImage:
                                    "checkmark.shield.fill"
                            )
                            .font(.caption)
                            .foregroundStyle(FL.success)
                        }
                    }

                    SecureField(
                        hasKey
                            ? "Enter a replacement key"
                            : "Paste your API key",
                        text: $apiKey
                    )
                    .textFieldStyle(.plain)
                    .padding(13)
                    .flSurface(radius: 10)

                    HStack {
                        if let url = store.provider.keyURL {
                            Link(
                                "Get an API key ↗",
                                destination: url
                            )
                        }

                        Spacer()

                        if hasKey {
                            Button(
                                "Remove key",
                                role: .destructive
                            ) {
                                Task {
                                    await deleteKey()
                                }
                            }
                            .disabled(working)
                        }
                    }
                    .font(.caption)
                }

            } else {
                VStack(
                    alignment: .leading,
                    spacing: 10
                ) {
                    Label(
                        "Ollama via localhost",
                        systemImage: "desktopcomputer"
                    )
                    .foregroundStyle(FL.accentLight)

                    Text("http://localhost:11434")
                        .font(
                            .system(
                                size: 13,
                                design: .monospaced
                            )
                        )

                    Text(
                        "FocusLock sends requests to your Ollama server at this localhost address. Depending on the configured model, requests may stay on this Mac or be forwarded to a third-party service. Start Ollama and install a compatible vision model to grade photographs."
                    )
                    .foregroundStyle(FL.secondaryText)
                    .fixedSize(horizontal: false, vertical: true)
                }
                .padding(16)
                .frame(
                    maxWidth: .infinity,
                    alignment: .leading
                )
                .flSurface()
            }

            if !message.isEmpty {
                Text(message)
                    .font(.caption)
                    .foregroundStyle(
                        failed ? FL.danger : FL.success
                    )
            }

            HStack(alignment: .top, spacing: 10) {
                Image(systemName: "lock.shield")
                    .foregroundStyle(FL.accentLight)

                Text(
                    "Credentials are stored locally in Apple Keychain. Cloud AI usage is billed directly by your provider."
                )
                .font(.caption)
                .foregroundStyle(FL.secondaryText)
            }

            Button {
                if store.provider.requiresAPIKey,
                   !apiKey.trimmingCharacters(
                    in: .whitespacesAndNewlines
                   ).isEmpty {
                    Task {
                        await saveKey()
                    }
                } else {
                    store.normalizeModelForEditing()
                    dismiss()
                }
            } label: {
                Text(
                    store.provider.requiresAPIKey
                        && !apiKey.trimmingCharacters(
                            in: .whitespacesAndNewlines
                        ).isEmpty
                        ? "Save API Key"
                        : "Done"
                )
            }
            .buttonStyle(PrimaryButtonStyle())
            .disabled(working || store.modelValidationError != nil)
        }
        .padding(30)
        .frame(width: 520)
        .background(FL.canvas)
        .task(id: store.provider) {
            await refreshStatus()
        }
    }

    private func refreshStatus() async {
        guard store.provider.requiresAPIKey else {
            hasKey = false
            return
        }

        let provider = store.provider

        do {
            let exists =
                try await KeychainHelper.shared.contains(
                    account: provider.keychainAccount
                )

            if store.provider == provider {
                hasKey = exists
            }

        } catch {
            message = error.localizedDescription
            failed = true
        }
    }

    private func saveKey() async {
        working = true

        defer {
            working = false
        }

        do {
            try await KeychainHelper.shared.save(
                apiKey,
                account: store.provider.keychainAccount
            )

            apiKey = ""
            hasKey = true
            store.normalizeModelForEditing()

            message = "API key saved securely."
            failed = false

        } catch {
            message = error.localizedDescription
            failed = true
        }
    }

    private func deleteKey() async {
        working = true

        defer {
            working = false
        }

        do {
            try await KeychainHelper.shared.delete(
                account: store.provider.keychainAccount
            )

            apiKey = ""
            hasKey = false

            message = "API key removed."
            failed = false

        } catch {
            message = error.localizedDescription
            failed = true
        }
    }
}
