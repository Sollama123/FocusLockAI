import SwiftUI
import AppKit
import UniformTypeIdentifiers

struct SessionSummaryView: View {
    let session: StudySession
    let store: StudyStore?
    let isInterruptedReview: Bool
    let isPastReview: Bool

    @Environment(\.dismiss)
    private var dismiss

    @State private var exportError = ""

    init(
        session: StudySession,
        store: StudyStore? = nil,
        isInterruptedReview: Bool = false,
        isPastReview: Bool = false
    ) {
        self.session = session
        self.store = store
        self.isInterruptedReview = isInterruptedReview
        self.isPastReview = isPastReview
    }

    private var confidentConcepts: [String] {
        StudyAnalytics.confidentConcepts(
            from: session.flashcards
        )
    }

    private var saveFailed: Bool {
        guard !isInterruptedReview, !isPastReview, let store else {
            return false
        }

        return !store.summarySaved
    }

    private var headline: String {
        if isInterruptedReview {
            return "Interrupted session"
        }

        if saveFailed {
            return "Session not saved yet"
        }

        if isPastReview {
            return session.startedAt.formatted(date: .abbreviated, time: .shortened)
        }

        return session.completed
            ? "Session complete."
            : "Progress saved."
    }

    private var subheadline: String {
        if isInterruptedReview {
            return "Saved progress from a session that did not finish. It was not marked complete."
        }

        if saveFailed {
            return "Your desktop was restored. Retry saving or export a copy."
        }

        return session.completed
            ? "You finished the full \(session.plannedSeconds / 60) minutes."
            : "Ended before the planned \(session.plannedSeconds / 60) minutes."
    }

    private var iconName: String {
        if isInterruptedReview {
            return "clock.badge.exclamationmark"
        }

        if saveFailed {
            return "exclamationmark.triangle.fill"
        }

        return session.completed
            ? "checkmark.seal.fill"
            : "clock.badge.checkmark"
    }

    private var iconColor: Color {
        if isInterruptedReview {
            return FL.accentLight
        }

        if saveFailed {
            return FL.warning
        }

        return session.completed
            ? FL.success
            : FL.accentLight
    }

    var body: some View {
        VStack(spacing: 22) {
            ZStack {
                Circle()
                    .fill(FL.accent.opacity(0.12))
                    .frame(width: 84, height: 84)

                Image(systemName: iconName)
                    .font(.system(size: 36))
                    .foregroundStyle(iconColor)
            }

            VStack(spacing: 8) {
                Text(headline)
                    .font(
                        .system(
                            size: 28,
                            weight: .semibold
                        )
                    )
                    .multilineTextAlignment(.center)

                Text(subheadline)
                    .foregroundStyle(FL.secondaryText)
                    .multilineTextAlignment(.center)
            }

            if saveFailed {
                saveFailureCard
            }

            if isInterruptedReview {
                HStack(alignment: .top, spacing: 10) {
                    Image(systemName: "info.circle")
                        .foregroundStyle(FL.accentLight)

                    Text(
                        "This session is preserved as interrupted. FocusLock did not reopen a locked workspace, mark it complete, or change its saved progress."
                    )
                    .font(.caption)
                    .foregroundStyle(FL.secondaryText)
                }
                .padding(14)
                .frame(
                    maxWidth: .infinity,
                    alignment: .leading
                )
                .flSurface(radius: 12)
            }

            HStack(spacing: 12) {
                statistic(
                    value: "\(session.focusedSeconds / 60)m",
                    label: "Focused"
                )

                statistic(
                    value: session.totalAnswers > 0
                        ? "\(Int(session.accuracy * 100))%"
                        : "—",
                    label: "Accuracy"
                )

                statistic(
                    value: "\(confidentConcepts.count)",
                    label: "Confident concepts"
                )
            }

            if !confidentConcepts.isEmpty {
                VStack(alignment: .leading, spacing: 8) {
                    SectionCaption("Confident concepts")

                    Text(
                        "Self-reported after correct answers."
                    )
                    .font(.caption)
                    .foregroundStyle(FL.muted)

                    ForEach(
                        confidentConcepts.prefix(6),
                        id: \.self
                    ) { concept in
                        Label(
                            concept,
                            systemImage: "checkmark.circle"
                        )
                        .foregroundStyle(FL.success)
                    }
                }
                .frame(
                    maxWidth: .infinity,
                    alignment: .leading
                )
            }

            HStack {
                Button {
                    exportMarkdown()
                } label: {
                    Label(
                        "Export Markdown",
                        systemImage: "doc.text"
                    )
                }

                Button {
                    exportAnki()
                } label: {
                    Label(
                        "Anki CSV",
                        systemImage: "rectangle.stack"
                    )
                }
                .disabled(session.flashcards.isEmpty)
            }
            .buttonStyle(.bordered)

            if !exportError.isEmpty {
                Text(exportError)
                    .font(.caption)
                    .foregroundStyle(FL.danger)
            }

            Button {
                dismiss()
            } label: {
                Text(isInterruptedReview || isPastReview ? "Close" : "Done")
            }
            .buttonStyle(PrimaryButtonStyle())
        }
        .padding(32)
        .frame(width: 540)
        .background(FL.canvas)
    }

    private var saveFailureCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            Label(
                "Saving failed",
                systemImage: "exclamationmark.triangle.fill"
            )
            .font(.headline)
            .foregroundStyle(FL.warning)

            if let message = store?.summarySaveError,
               !message.isEmpty {
                Text(message)
                    .font(.caption)
                    .foregroundStyle(FL.secondaryText)
                    .textSelection(.enabled)
            }

            Text(
                "Your session information is still available in memory. Retry the save, or use manual export below to keep your notes, scratchpad, and feedback."
            )
            .font(.caption)
            .foregroundStyle(FL.secondaryText)

            Button("Retry save") {
                store?.retrySummarySave()
            }
            .buttonStyle(.bordered)
        }
        .padding(16)
        .frame(
            maxWidth: .infinity,
            alignment: .leading
        )
        .background(
            FL.warning.opacity(0.08),
            in: RoundedRectangle(cornerRadius: 12)
        )
        .overlay(
            RoundedRectangle(cornerRadius: 12)
                .stroke(FL.warning.opacity(0.35))
        )
    }

    private func statistic(
        value: String,
        label: String
    ) -> some View {
        VStack(spacing: 7) {
            Text(value)
                .font(
                    .system(
                        size: 24,
                        weight: .semibold
                    )
                )
                .monospacedDigit()

            Text(label)
                .font(.caption)
                .foregroundStyle(FL.secondaryText)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 19)
        .flSurface(radius: 12)
    }

    private func exportMarkdown() {
        save(
            StudyExport.markdown(for: session),
            filename: "FocusLock-Session.md",
            type: UTType(filenameExtension: "md")
                ?? .plainText
        )
    }

    private func exportAnki() {
        save(
            StudyExport.ankiCSV(for: session),
            filename: "FocusLock-Flashcards.csv",
            type: .commaSeparatedText
        )
    }

    private func save(
        _ text: String,
        filename: String,
        type: UTType
    ) {
        let panel = NSSavePanel()

        panel.nameFieldStringValue = filename
        panel.allowedContentTypes = [type]
        panel.canCreateDirectories = true

        guard
            panel.runModal() == .OK,
            let url = panel.url
        else {
            return
        }

        do {
            try text.write(
                to: url,
                atomically: true,
                encoding: .utf8
            )
        } catch {
            exportError = error.localizedDescription
        }
    }
}
