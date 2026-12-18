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

    @State private var showImporter = false

    @State private var isTargeted = false

    @State private var pastingNotes = false

    @State private var starting = false

    private let presets = [25, 50, 90, 120]

    var body: some View {
        ZStack {
            FL.canvas.ignoresSafeArea()

            RadialGradient(
                colors: [
                    FL.accent.opacity(0.09),
                    Color.clear
                ],
                center: .top,
                startRadius: 0,
                endRadius: 620
            )
            .ignoresSafeArea()
            .allowsHitTesting(false)

            VStack(spacing: 0) {
                header

                ScrollView {
                    VStack(
                        alignment: .leading,
                        spacing: 26
                    ) {
                        introduction

                        materialSection

                        durationSection

                        providerSection

                        startButton

                        historyFooter
                    }
                    .frame(maxWidth: 610)
                    .padding(.horizontal, 40)
                    .padding(.vertical, 42)
                    .frame(maxWidth: .infinity)
                }
            }
        }
        .foregroundStyle(FL.primaryText)
        .preferredColorScheme(.dark)
        .tint(FL.accent)
        .frame(
            minWidth: 820,
            minHeight: 680
        )
        .sheet(isPresented: $showSettings) {
            BYOKSettingsView(store: store)
        }
        .sheet(
            isPresented: Binding(
                get: { store.summary != nil },
                set: { visible in
                    if !visible {
                        store.summary = nil
                    }
                }
            )
        ) {
            if let session = store.summary {
                SessionSummaryView(
                    session: session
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
                Task {
                    await store.importDocuments(urls)
                }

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
        }
        .padding(.horizontal, 28)
        // Leaves the window's traffic lights clear in the hidden-title-bar window.
        .padding(.top, 22)
        .frame(height: 88)
        .overlay(alignment: .bottom) {
            FL.border.frame(height: 1)
        }
    }

    private var introduction: some View {
        VStack(alignment: .leading, spacing: 9) {
            Text("What are we studying today?")
                .font(
                    .system(
                        size: 30,
                        weight: .semibold
                    )
                )
                .tracking(-0.8)

            Text(
                "Build a quiet space for deliberate practice."
            )
            .font(.system(size: 15))
            .foregroundStyle(FL.secondaryText)
        }
    }

    private var materialSection: some View {
        VStack(alignment: .leading, spacing: 12) {
            SectionCaption("Study materials")

            VStack(spacing: 14) {
                Image(systemName: "doc.badge.plus")
                    .font(.system(size: 31))
                    .foregroundStyle(
                        isTargeted
                            ? FL.accentLight
                            : FL.secondaryText
                    )

                VStack(spacing: 6) {
                    Text("Drop your notes here")
                        .font(.system(
                            size: 16,
                            weight: .medium
                        ))

                    Text("PDF, Markdown or plain text")
                        .foregroundStyle(FL.muted)
                }

                HStack(spacing: 16) {
                    Button("Browse files") {
                        showImporter = true
                    }

                    Button(
                        pastingNotes
                            ? "Hide editor"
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
            .frame(height: 185)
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
                            : Color.white.opacity(0.15),
                        style: StrokeStyle(
                            lineWidth: 1,
                            dash: [6, 5]
                        )
                    )
            )
            .dropDestination(for: URL.self) {
                urls, _ in

                Task {
                    await store.importDocuments(urls)
                }

                return !urls.isEmpty

            } isTargeted: { hovering in
                withAnimation(FL.spring) {
                    isTargeted = hovering
                }
            }

            ForEach(store.documents) { document in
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
                            "\(document.text.count.formatted()) characters"
                        )
                        .font(.caption)
                        .foregroundStyle(FL.muted)
                    }

                    Spacer()

                    Button {
                        store.documents.removeAll {
                            $0.id == document.id
                        }
                    } label: {
                        Image(systemName: "xmark")
                    }
                    .buttonStyle(IconButtonStyle())
                }
                .padding(.horizontal, 14)
                .padding(.vertical, 9)
                .flSurface(radius: 10)
            }

            if pastingNotes {
                TextEditor(text: $store.pastedNotes)
                    .font(.system(size: 14))
                    .scrollContentBackground(.hidden)
                    .frame(minHeight: 140)
                    .padding(12)
                    .flSurface(radius: 12)
                    .transition(
                        .opacity.combined(
                            with: .move(edge: .top)
                        )
                    )
            }
        }
    }

    private var durationSection: some View {
        VStack(alignment: .leading, spacing: 12) {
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
                            .frame(height: 43)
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
        VStack(alignment: .leading, spacing: 12) {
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
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 10)
            .flSurface(radius: 12)
        }
    }

    private var startButton: some View {
        VStack(spacing: 12) {
            Button {
                starting = true

                Task {
                    await store.begin(
                        context: context
                    )

                    starting = false
                }

            } label: {
                HStack(spacing: 9) {
                    if starting {
                        ProgressView()
                            .controlSize(.small)
                    } else {
                        Image(
                            systemName: "lock.fill"
                        )
                    }

                    Text("Start Focus Session")
                }
            }
            .buttonStyle(PrimaryButtonStyle())
            .disabled(!store.hasNotes || starting)
            .keyboardShortcut(.return, modifiers: .command)

            Text(
                store.provider == .ollama
                    ? "Your AI requests stay on this Mac."
                    : "AI requests send selected materials to \(store.provider.rawValue)."
            )
            .font(.caption)
            .foregroundStyle(FL.muted)

            Text(
                "Emergency recovery: ⌃⇧⌘L"
            )
            .font(.caption)
            .foregroundStyle(FL.muted)
        }
    }

    private var streak: Int {
        let calendar = Calendar.current
        let completedDays = Set(
            history
                .filter { $0.completed }
                .map { calendar.startOfDay(for: $0.startedAt) }
        )

        guard !completedDays.isEmpty else {
            return 0
        }

        var cursor = calendar.startOfDay(for: Date())

        if !completedDays.contains(cursor) {
            guard let yesterday = calendar.date(
                byAdding: .day,
                value: -1,
                to: cursor
            ) else {
                return 0
            }

            cursor = yesterday
        }

        var count = 0

        while completedDays.contains(cursor) {
            count += 1

            guard let previous = calendar.date(
                byAdding: .day,
                value: -1,
                to: cursor
            ) else {
                break
            }

            cursor = previous
        }

        return count
    }

    private var historyFooter: some View {
        let seconds = history.reduce(0) {
            $0 + $1.focusedSeconds
        }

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
            .disabled(working)

            VStack(alignment: .leading, spacing: 10) {
                SectionCaption("Model identifier")

                TextField(
                    "Model",
                    text: $store.model
                )
                .textFieldStyle(.plain)
                .font(
                    .system(
                        size: 13,
                        design: .monospaced
                    )
                )
                .padding(13)
                .flSurface(radius: 10)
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
                        "Local AI",
                        systemImage: "desktopcomputer"
                    )
                    .foregroundStyle(FL.success)

                    Text("http://localhost:11434")
                        .font(
                            .system(
                                size: 13,
                                design: .monospaced
                            )
                        )

                    Text(
                        "Start Ollama and install a compatible vision model to grade photographs."
                    )
                    .foregroundStyle(FL.secondaryText)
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
                   !apiKey.isEmpty {
                    Task {
                        await saveKey()
                    }
                } else {
                    dismiss()
                }
            } label: {
                Text(
                    !apiKey.isEmpty
                        ? "Save API Key"
                        : "Done"
                )
            }
            .buttonStyle(PrimaryButtonStyle())
            .disabled(working || store.model.isEmpty)
        }
        .padding(30)
        .frame(width: 520)
        .background(FL.canvas)
        .preferredColorScheme(.dark)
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
