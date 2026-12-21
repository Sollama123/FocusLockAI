import SwiftUI
import AppKit
import UniformTypeIdentifiers

struct TutorView: View {
    @Bindable var store: StudyStore

    @State private var showImagePicker = false
    @State private var imageTargeted = false
    @State private var showKeySettings = false
    @State private var preview: NSImage?

    var body: some View {
        VStack(spacing: 0) {
            HStack {
                SectionCaption("AI study partner")

                Spacer()

                if store.isThinking {
                    HStack(spacing: 7) {
                        Image(systemName: "sparkles")
                            .symbolEffect(
                                .pulse,
                                options: .repeating,
                                isActive: true
                            )
                            .foregroundStyle(FL.accentLight)

                        Text("Thinking")
                            .font(.caption)
                            .foregroundStyle(
                                FL.secondaryText
                            )
                    }
                }
            }
            .frame(height: 58)

            tabs

            ScrollViewReader { proxy in
                ScrollView {
                    VStack(
                        alignment: .leading,
                        spacing: 20
                    ) {
                        switch store.mode {
                        case .grade:
                            gradeView

                        case .quiz:
                            quizView

                        case .explain:
                            explainView

                        case .feynman:
                            feynmanView
                        }

                        if store.mode != .quiz,
                           !store.messages.isEmpty {
                            chatTranscript
                        }

                        if store.isThinking {
                            thinkingView
                            StreamingPreview(store: store) {
                                proxy.scrollTo("tutor-bottom", anchor: .bottom)
                            }
                        }

                        Color.clear
                            .frame(height: 1)
                            .id("tutor-bottom")
                    }
                    .padding(.vertical, 24)
                    .frame(
                        maxWidth: .infinity,
                        alignment: .leading
                    )
                }
                .onChange(of: store.messages.count) { _, _ in
                    withAnimation(FL.spring) {
                        proxy.scrollTo(
                            "tutor-bottom",
                            anchor: .bottom
                        )
                    }
                }
                .onChange(of: store.isThinking) { _, thinking in
                    if thinking {
                        withAnimation(FL.spring) {
                            proxy.scrollTo(
                                "tutor-bottom",
                                anchor: .bottom
                            )
                        }
                    }
                }
            }

            if let error = store.errorMessage {
                errorBanner(error)
                    .padding(.bottom, 10)
            }

            if store.mode != .quiz {
                composer
                    .padding(.bottom, 20)
            }
        }
        .padding(.horizontal, 22)
        .background(FL.surface)
        .task(id: store.workImage) {
            // Decode once per photo, not on every redraw.
            preview = store.workImage.flatMap(NSImage.init(data:))
        }
        .sheet(isPresented: $showKeySettings) {
            BYOKSettingsView(store: store)
        }
        .fileImporter(
            isPresented: $showImagePicker,
            allowedContentTypes:
                DocumentImporter.imageTypes
        ) { result in

            switch result {
            case .success(let url):
                Task {
                    await store.importImage(url)
                }

            case .failure(let error):
                store.errorMessage =
                    error.localizedDescription
            }
        }
    }

    private func errorBanner(_ message: String) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Label(message, systemImage: "exclamationmark.triangle.fill")
                .font(.callout)
                .foregroundStyle(FL.danger)
                .textSelection(.enabled)
                .fixedSize(horizontal: false, vertical: true)

            HStack {
                if store.mode == .quiz || !store.prompt.isEmpty || store.workImage != nil {
                    Button("Try again") {
                        store.ask()
                    }
                    .disabled(store.isThinking)
                }

                Button("AI key settings") {
                    showKeySettings = true
                }

                Spacer()

                Button("Dismiss") {
                    store.errorMessage = nil
                }
            }
            .controlSize(.small)
        }
        .padding(12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .flSurface(radius: 10)
    }

    private var tabs: some View {
        HStack(spacing: 4) {
            ForEach(TutorMode.allCases) { mode in
                Button {
                    withAnimation(FL.spring) {
                        store.switchMode(mode)
                    }

                } label: {
                    VStack(spacing: 7) {
                        Image(systemName: mode.icon)
                            .font(.system(size: 15))

                        Text(mode.rawValue)
                            .font(.system(
                                size: 11,
                                weight: .medium
                            ))
                            .lineLimit(1)
                    }
                    .frame(
                        maxWidth: .infinity,
                        minHeight: 55
                    )
                    .background(
                        RoundedRectangle(
                            cornerRadius: 9
                        )
                        .fill(
                            store.mode == mode
                                ? FL.elevated
                                : Color.clear
                        )
                    )
                    .foregroundStyle(
                        store.mode == mode
                            ? FL.accentLight
                            : FL.muted
                    )
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(store.mode == mode ? .isSelected : [])
            }
        }
        .padding(4)
        .background(
            FL.canvas,
            in: RoundedRectangle(cornerRadius: 12)
        )
    }

    private var gradeView: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text("Check my work")
                .font(
                    .system(
                        size: 23,
                        weight: .semibold
                    )
                )

            Text(
                store.messages.isEmpty
                    ? "Upload a photo of your working. I'll compare it against your study library."
                    : "Ask a follow-up about the feedback below, or replace the photo to grade again."
            )
            .foregroundStyle(FL.secondaryText)

            if store.isImportingImage {
                HStack(spacing: 10) {
                    ProgressView()
                        .controlSize(.small)

                    Text("Preparing image…")
                        .font(.caption)
                        .foregroundStyle(FL.secondaryText)

                    Spacer()

                    Button("Cancel") {
                        store.cancelImageImport()
                    }
                    .buttonStyle(.plain)
                    .font(.caption)
                    .foregroundStyle(FL.muted)
                }
                .padding(12)
                .flSurface(radius: 10)
            }

            if store.workImage != nil, let image = preview {

                ZStack(alignment: .topTrailing) {
                    Image(nsImage: image)
                        .resizable()
                        .scaledToFit()
                        .accessibilityLabel("Photo of your work")
                        .frame(
                            maxWidth: .infinity,
                            maxHeight: 300
                        )
                        .padding(12)
                        .background(
                            FL.canvas,
                            in: RoundedRectangle(
                                cornerRadius: 14
                            )
                        )

                    Button {
                        store.removeWorkImage()
                    } label: {
                        Image(systemName: "xmark.circle.fill")
                            .font(.system(size: 21))
                    }
                    .buttonStyle(.plain)
                    .padding(12)
                    .help("Remove image and clear stale grading feedback")
                    .accessibilityLabel("Remove image")
                }

            } else {
                VStack(spacing: 13) {
                    Image(systemName: "camera.viewfinder")
                        .font(.system(size: 34))
                        .foregroundStyle(FL.accentLight)

                    Text("Show me your working")
                        .font(.system(
                            size: 16,
                            weight: .medium
                        ))

                    Text("Drop a photo or paste with ⌘V")
                        .font(.caption)
                        .foregroundStyle(FL.muted)

                    HStack {
                        Button("Choose photo") {
                            showImagePicker = true
                        }
                        .disabled(store.isImportingImage)

                        Button("Paste image") {
                            store.pasteImage()
                        }
                        .disabled(store.isImportingImage)
                    }
                    .buttonStyle(.bordered)
                }
                .frame(maxWidth: .infinity)
                .frame(height: 205)
                .background(
                    RoundedRectangle(cornerRadius: 15)
                        .fill(
                            imageTargeted
                                ? FL.accent.opacity(0.1)
                                : FL.canvas
                        )
                )
                .overlay(
                    RoundedRectangle(cornerRadius: 15)
                        .strokeBorder(
                            imageTargeted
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

                    guard let url = urls.first else {
                        return false
                    }

                    Task {
                        await store.importImage(url)
                    }

                    return true

                } isTargeted: { targeted in
                    imageTargeted = targeted
                }
            }

            if store.workImage != nil {
                Button {
                    store.ask()
                } label: {
                    Label(
                        "Grade my work",
                        systemImage: "sparkles"
                    )
                }
                .buttonStyle(PrimaryButtonStyle())
                .disabled(store.isThinking)
            }
        }
    }

    @ViewBuilder
    private var quizView: some View {
        if let question = store.question {
            InteractiveQuestionView(
                question: question,
                store: store
            )

        } else if !store.isThinking {
            VStack(spacing: 20) {
                Image(systemName: "rectangle.stack.fill")
                    .font(.system(size: 42))
                    .foregroundStyle(FL.accentLight)

                Text("Test your understanding")
                    .font(
                        .system(
                            size: 21,
                            weight: .semibold
                        )
                    )

                Text(
                    "Generate active-recall questions from your study materials."
                )
                .foregroundStyle(FL.secondaryText)
                .multilineTextAlignment(.center)

                Button {
                    store.ask()
                } label: {
                    Label(
                        "Generate question",
                        systemImage: "sparkles"
                    )
                }
                .buttonStyle(PrimaryButtonStyle())
            }
            .padding(.vertical, 40)
            .frame(maxWidth: .infinity)
        }
    }

    private var explainView: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("Make it click.")
                .font(
                    .system(
                        size: 23,
                        weight: .semibold
                    )
                )

            Text(
                "Ask a question or select a passage from your notes and press ⌘E."
            )
            .foregroundStyle(FL.secondaryText)

            if store.messages.isEmpty {
                suggestion(
                    "Explain the key ideas in simple terms."
                )

                suggestion(
                    "Give me an analogy for the hardest concept."
                )

                suggestion(
                    "What are the most important things to remember?"
                )
            }
        }
    }

    private func suggestion(
        _ text: String
    ) -> some View {
        Button {
            store.prompt = text
            store.ask()

        } label: {
            HStack {
                Text(text)
                    .multilineTextAlignment(.leading)

                Spacer()

                Image(systemName: "arrow.up.right")
                    .foregroundStyle(FL.accentLight)
            }
            .font(.system(size: 13))
            .padding(14)
            .background(
                FL.elevated,
                in: RoundedRectangle(
                    cornerRadius: 10
                )
            )
        }
        .buttonStyle(.plain)
        .disabled(store.isThinking)
    }

    private var feynmanView: some View {
        VStack(alignment: .leading, spacing: 14) {
            Image(systemName: "brain.head.profile")
                .font(.system(size: 32))
                .foregroundStyle(FL.accentLight)

            Text("Explain it from memory.")
                .font(
                    .system(
                        size: 23,
                        weight: .semibold
                    )
                )

            Text(
                """
                Imagine you're teaching this topic to someone \
                who has never encountered it before.
                """
            )
            .foregroundStyle(FL.secondaryText)

            if store.messages.isEmpty {
                VStack(
                    alignment: .leading,
                    spacing: 12
                ) {
                    Label(
                        "Use your own words",
                        systemImage: "1.circle"
                    )

                    Label(
                        "Explain why it works",
                        systemImage: "2.circle"
                    )

                    Label(
                        "Include a concrete example",
                        systemImage: "3.circle"
                    )
                }
                .font(.system(size: 14))
                .foregroundStyle(FL.secondaryText)
                .padding(18)
                .frame(
                    maxWidth: .infinity,
                    alignment: .leading
                )
                .background(
                    FL.canvas,
                    in: RoundedRectangle(
                        cornerRadius: 13
                    )
                )
            }
        }
    }

    private var chatTranscript: some View {
        VStack(
            alignment: .leading,
            spacing: 14
        ) {
            ForEach(store.messages) { message in
                switch message.role {
                case .user:
                    userBubble(message)

                case .assistant:
                    assistantBubble(message)
                }
            }
        }
    }

    private func userBubble(
        _ message: TutorMessage
    ) -> some View {
        HStack(alignment: .top, spacing: 0) {
            Spacer(minLength: 36)

            Text(message.text)
                .font(.system(size: 14))
                .lineSpacing(4)
                .multilineTextAlignment(.leading)
                .textSelection(.enabled)
                .padding(.horizontal, 13)
                .padding(.vertical, 10)
                .background(
                    FL.accent.opacity(0.16),
                    in: RoundedRectangle(cornerRadius: 12)
                )
                .overlay(
                    RoundedRectangle(cornerRadius: 12)
                        .stroke(FL.accent.opacity(0.35))
                )
        }
        .frame(
            maxWidth: .infinity,
            alignment: .trailing
        )
    }

    private func assistantBubble(
        _ message: TutorMessage
    ) -> some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack {
                Image(systemName: "sparkles")
                    .foregroundStyle(FL.accentLight)

                Text("Tutor")
                    .font(.headline)

                Spacer()

                Button {
                    NSPasteboard.general.clearContents()

                    NSPasteboard.general.setString(
                        message.text,
                        forType: .string
                    )
                } label: {
                    Image(systemName: "doc.on.doc")
                }
                .buttonStyle(IconButtonStyle())
                .help("Copy feedback as Markdown")
                .accessibilityLabel("Copy feedback")
            }

            MarkdownFeedbackView(text: message.text)
                .textSelection(.enabled)
                .frame(
                    maxWidth: .infinity,
                    alignment: .leading
                )
        }
        .padding(18)
        .background(
            FL.canvas,
            in: RoundedRectangle(cornerRadius: 14)
        )
        .overlay(
            RoundedRectangle(cornerRadius: 14)
                .stroke(FL.border)
        )
    }

    private var thinkingView: some View {
        HStack(spacing: 12) {
            ProgressView()
                .controlSize(.small)

            Text(
                store.mode == .grade
                    ? "Reading your working…"
                    : "Studying your notes…"
            )
            .font(.caption)
            .foregroundStyle(FL.secondaryText)

            Spacer()

            Button("Stop") {
                store.cancelRequest()
            }
            .buttonStyle(.plain)
            .foregroundStyle(FL.muted)
        }
    }

    private var placeholder: String {
        switch store.mode {
        case .grade:
            return store.messages.isEmpty
                ? "Anything specific to check?"
                : "Ask about this feedback…"

        case .quiz:
            return ""

        case .explain:
            return store.messages.isEmpty
                ? "Ask about your notes…"
                : "Ask a follow-up…"

        case .feynman:
            return store.messages.isEmpty
                ? "Explain the topic in your own words…"
                : "Revise your explanation or ask a follow-up…"
        }
    }

    private var composer: some View {
        VStack(spacing: 10) {
            if !store.isThinking,
               let recoverable = store.recoverablePrompt,
               !recoverable.isEmpty {
                HStack(spacing: 10) {
                    Text("Your previous prompt wasn't sent.")
                        .font(.caption)
                        .foregroundStyle(FL.muted)

                    Spacer()

                    Button("Restore prompt") {
                        store.restoreRecoverablePrompt()
                    }
                    .buttonStyle(.plain)
                    .font(.caption)
                    .foregroundStyle(FL.accentLight)
                }
            }

            ZStack(alignment: .topLeading) {
                if store.prompt.isEmpty {
                    Text(placeholder)
                        .foregroundStyle(FL.muted)
                        .padding(.leading, 6)
                        .padding(.top, 8)
                        .allowsHitTesting(false)
                }

                TextEditor(text: $store.prompt)
                    .accessibilityLabel(placeholder)
                    .font(.system(size: 15))
                    .scrollContentBackground(.hidden)
                    .frame(
                        height:
                            store.mode == .feynman
                            ? 145
                            : 68
                    )
            }

            HStack {
                Text("⌘ Return to send")
                    .font(.caption)
                    .foregroundStyle(FL.muted)

                Spacer()

                Button {
                    store.ask()
                } label: {
                    Image(systemName: "arrow.up")
                        .font(.system(
                            size: 15,
                            weight: .semibold
                        ))
                        .foregroundStyle(.white)
                        .frame(width: 33, height: 33)
                        .background(
                            FL.accent,
                            in: Circle()
                        )
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Send")
                .keyboardShortcut(
                    .return,
                    modifiers: .command
                )
                .disabled(store.isThinking)
            }
        }
        .padding(14)
        .background(
            FL.canvas,
            in: RoundedRectangle(
                cornerRadius: 15
            )
        )
        .overlay(
            RoundedRectangle(cornerRadius: 15)
                .stroke(FL.border)
        )
    }
}

/// Its own view, so streamed text redraws only this and not the whole tutor.
struct StreamingPreview: View {
    let store: StudyStore
    let onGrow: () -> Void

    var body: some View {
        if !store.streamingResponse.isEmpty, store.activeRequestMode != .quiz {
            VStack(alignment: .leading, spacing: 8) {
                Text("Receiving response…")
                    .font(.caption)
                    .foregroundStyle(FL.muted)

                Text(store.streamingResponse)
                    .font(.system(size: 14))
                    .lineSpacing(5)
                    .textSelection(.enabled)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
            .padding(14)
            .flSurface(radius: 12)
            .onChange(of: store.streamingResponse) { _, _ in
                onGrow()
            }
        }
    }
}

struct InteractiveQuestionView: View {
    let question: StudyQuestion

    @Bindable var store: StudyStore

    private let letters = ["A", "B", "C", "D"]

    var body: some View {
        VStack(alignment: .leading, spacing: 20) {
            HStack {
                Text(question.concept)
                    .font(.caption)
                    .foregroundStyle(FL.accentLight)
                    .padding(.horizontal, 10)
                    .padding(.vertical, 6)
                    .background(
                        FL.accent.opacity(0.12),
                        in: Capsule()
                    )

                Spacer()

                if let session = store.session {
                    Text(
                        "\(session.correctAnswers) / \(session.totalAnswers) correct"
                    )
                    .font(.caption)
                    .foregroundStyle(FL.secondaryText)
                }
            }

            Text(question.question)
                .font(
                    .system(
                        size: 20,
                        weight: .medium
                    )
                )
                .lineSpacing(5)

            ForEach(
                question.options.indices,
                id: \.self
            ) { index in
                answerButton(index)
            }

            if let answer = store.selectedAnswer {
                let correct =
                    answer == question.correctIndex

                VStack(
                    alignment: .leading,
                    spacing: 12
                ) {
                    Label(
                        correct
                            ? "Correct!"
                            : "Not quite.",
                        systemImage:
                            correct
                            ? "checkmark.circle.fill"
                            : "xmark.circle.fill"
                    )
                    .font(.headline)
                    .foregroundStyle(
                        correct
                            ? FL.success
                            : FL.danger
                    )

                    Text(question.explanation)
                        .lineSpacing(5)
                        .foregroundStyle(
                            FL.secondaryText
                        )
                }
                .padding(16)
                .frame(
                    maxWidth: .infinity,
                    alignment: .leading
                )
                .background(
                    FL.canvas,
                    in: RoundedRectangle(
                        cornerRadius: 12
                    )
                )

                VStack(
                    alignment: .leading,
                    spacing: 10
                ) {
                    SectionCaption(
                        "How confident were you?"
                    )

                    HStack {
                        ForEach(1...3, id: \.self) { value in
                            let labels = [
                                "Unsure",
                                "Okay",
                                "Confident"
                            ]

                            Button {
                                store.setConfidence(value)
                            } label: {
                                Text(labels[value - 1])
                                    .font(.caption)
                                    .frame(
                                        maxWidth: .infinity
                                    )
                                    .padding(.vertical, 10)
                                    .background(
                                        store.currentConfidence == value
                                            ? FL.accent.opacity(0.25)
                                            : FL.elevated,
                                        in: RoundedRectangle(
                                            cornerRadius: 8
                                        )
                                    )
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }

                Button {
                    store.ask()
                } label: {
                    Label(
                        "Next question",
                        systemImage: "arrow.right"
                    )
                }
                .buttonStyle(PrimaryButtonStyle())
                .disabled(store.isThinking)
            }
        }
    }

    private func answerButton(
        _ index: Int
    ) -> some View {
        let selected = store.selectedAnswer

        let correct = index == question.correctIndex

        let color: Color

        if selected == nil {
            color = FL.border
        } else if correct {
            color = FL.success
        } else if selected == index {
            color = FL.danger
        } else {
            color = FL.border
        }

        return Button {
            withAnimation(FL.spring) {
                store.answer(index)
            }

        } label: {
            HStack(spacing: 14) {
                Text(letters[index])
                    .font(
                        .system(
                            size: 13,
                            weight: .semibold,
                            design: .monospaced
                        )
                    )
                    .frame(width: 28, height: 28)
                    .background(
                        FL.elevated,
                        in: RoundedRectangle(
                            cornerRadius: 7
                        )
                    )

                Text(question.options[index])
                    .multilineTextAlignment(.leading)

                Spacer()

                if selected != nil && correct {
                    Image(
                        systemName: "checkmark.circle.fill"
                    )
                    .foregroundStyle(FL.success)
                }
            }
            .padding(14)
            .background(
                FL.canvas,
                in: RoundedRectangle(
                    cornerRadius: 12
                )
            )
            .overlay(
                RoundedRectangle(cornerRadius: 12)
                    .stroke(
                        color,
                        lineWidth: 1
                    )
            )
        }
        .buttonStyle(.plain)
        .disabled(selected != nil)
    }
}

struct MarkdownFeedbackView: View {
    let text: String

    @State private var blocks: [MarkdownBlock] = []

    var body: some View {
        VStack(
            alignment: .leading,
            spacing: 12
        ) {
            if blocks.isEmpty {
                Text(text)
                    .font(.system(size: 15))
                    .lineSpacing(6)
                    .frame(
                        maxWidth: .infinity,
                        alignment: .leading
                    )
            } else {
                ForEach(
                    Array(blocks.enumerated()),
                    id: \.offset
                ) { _, block in
                    blockView(block)
                }
            }
        }
        .task(id: text) {
            blocks = MarkdownBlockParser.parse(text)
        }
    }

    @ViewBuilder
    private func blockView(
        _ block: MarkdownBlock
    ) -> some View {
        switch block {
        case .heading(let level, let text):
            inlineText(text)
                .font(
                    .system(
                        size: level == 1 ? 22 : (level == 2 ? 19 : 16),
                        weight: .semibold
                    )
                )
                .padding(.top, level <= 2 ? 4 : 0)

        case .paragraph(let text):
            inlineText(text)
                .font(.system(size: 15))
                .lineSpacing(6)

        case .bullets(let items):
            VStack(alignment: .leading, spacing: 7) {
                ForEach(Array(items.enumerated()), id: \.offset) { _, item in
                    HStack(alignment: .firstTextBaseline, spacing: 8) {
                        Text("•")
                            .foregroundStyle(FL.accentLight)

                        inlineText(item)
                            .font(.system(size: 15))
                            .lineSpacing(5)
                    }
                }
            }

        case .numbered(let items):
            VStack(alignment: .leading, spacing: 7) {
                ForEach(Array(items.enumerated()), id: \.offset) { index, item in
                    HStack(alignment: .firstTextBaseline, spacing: 8) {
                        Text("\(index + 1).")
                            .monospacedDigit()
                            .foregroundStyle(FL.accentLight)

                        inlineText(item)
                            .font(.system(size: 15))
                            .lineSpacing(5)
                    }
                }
            }

        case .codeBlock(let code):
            Text(code)
                .font(.system(size: 12.5, design: .monospaced))
                .textSelection(.enabled)
                .padding(11)
                .frame(
                    maxWidth: .infinity,
                    alignment: .leading
                )
                .background(
                    FL.elevated,
                    in: RoundedRectangle(cornerRadius: 8)
                )
        }
    }

    private func inlineText(
        _ value: String
    ) -> Text {
        if let attributed = try? AttributedString(
            markdown: value,
            options: .init(
                interpretedSyntax: .inlineOnlyPreservingWhitespace
            )
        ) {
            return Text(attributed)
        }

        return Text(value)
    }
}
