import SwiftUI
import AppKit

struct DeepFocusExitView: View {
    let manager: WindowLockManager

    @State private var startedAtUptime =
        ProcessInfo.processInfo.systemUptime

    @State private var nowUptime =
        ProcessInfo.processInfo.systemUptime

    @State private var reflection = ""

    @State private var typedPassage = ""

    private var remainingSeconds: Int {
        DeepFocusExitPolicy.cooldownRemaining(
            startedAtUptime: startedAtUptime,
            nowUptime: nowUptime
        )
    }

    private var reflectionWords: Int {
        DeepFocusExitPolicy.reflectionWordCount(reflection)
    }

    private var reflectionReady: Bool {
        reflectionWords
            >= DeepFocusExitPolicy.minimumReflectionWords
    }

    private var passageReady: Bool {
        typedPassage == DeepFocusExitPolicy.passage
    }

    private var canExit: Bool {
        DeepFocusExitPolicy.canExit(
            reflection: reflection,
            typedPassage: typedPassage,
            startedAtUptime: startedAtUptime,
            nowUptime: nowUptime
        )
    }

    var body: some View {
        ZStack {
            Color.black.opacity(0.72)
                .ignoresSafeArea()

            ScrollView {
                VStack(spacing: 20) {
                    header

                    if remainingSeconds > 0 {
                        cooldownBlock
                    } else {
                        reflectionSection
                        passageSection
                    }

                    actions
                }
                .padding(30)
                .frame(maxWidth: .infinity)
            }
            .frame(width: 620)
            .frame(maxHeight: 880)
            .background(
                .ultraThinMaterial,
                in: RoundedRectangle(
                    cornerRadius: 22,
                    style: .continuous
                )
            )
            .overlay(
                RoundedRectangle(cornerRadius: 22)
                    .stroke(FL.border)
            )
            .shadow(
                color: .black.opacity(0.45),
                radius: 40,
                y: 16
            )
            .padding(.vertical, 24)
            .animation(
                FL.spring,
                value: remainingSeconds > 0
            )
        }
        .task {
            // Track the cool-down on the monotonic clock and stop
            // ticking once the exit steps unlock.
            while !Task.isCancelled {
                nowUptime = ProcessInfo.processInfo.systemUptime

                if remainingSeconds == 0 {
                    return
                }

                try? await Task.sleep(
                    nanoseconds: 250_000_000
                )
            }
        }
    }

    private var header: some View {
        HStack(spacing: 14) {
            Image(systemName: "lock.shield.fill")
                .font(.system(size: 28))
                .foregroundStyle(FL.accentLight)

            VStack(alignment: .leading, spacing: 4) {
                Text("Deep Focus is on")
                    .font(.system(
                        size: 23,
                        weight: .semibold
                    ))

                Text(
                    "\(manager.formattedTime) remaining in this session"
                )
                .font(.system(size: 13))
                .foregroundStyle(FL.secondaryText)
            }

            Spacer()
        }
    }

    private var cooldownBlock: some View {
        VStack(spacing: 14) {
            Text(
                DeepFocusExitPolicy.formattedCountdown(
                    seconds: remainingSeconds
                )
            )
            .font(
                .system(
                    size: 56,
                    weight: .light,
                    design: .rounded
                )
            )
            .monospacedDigit()
            .foregroundStyle(FL.accentLight)
            .contentTransition(.numericText())

            ProgressView(
                value: Double(
                    DeepFocusExitPolicy.cooldownSeconds
                        - remainingSeconds
                ),
                total: Double(
                    DeepFocusExitPolicy.cooldownSeconds
                )
            )
            .progressViewStyle(.linear)
            .tint(FL.accent)

            Text(
                "Take a breath. Ending this session early unlocks when the cool-down finishes, then you'll write a reflection and type a passage exactly."
            )
            .font(.system(size: 13))
            .multilineTextAlignment(.center)
            .foregroundStyle(FL.secondaryText)
            .fixedSize(
                horizontal: false,
                vertical: true
            )

            VStack(
                alignment: .leading,
                spacing: 8
            ) {
                requirementRow(
                    "Reflect in your own words (\(DeepFocusExitPolicy.minimumReflectionWords)+ words)",
                    systemImage: "square.and.pencil"
                )

                requirementRow(
                    "Type the passage exactly — paste is disabled",
                    systemImage: "keyboard"
                )
            }
            .padding(14)
            .frame(
                maxWidth: .infinity,
                alignment: .leading
            )
            .background(
                FL.canvas.opacity(0.6),
                in: RoundedRectangle(cornerRadius: 10)
            )
        }
        .padding(20)
        .frame(maxWidth: .infinity)
        .background(
            FL.canvas.opacity(0.45),
            in: RoundedRectangle(cornerRadius: 14)
        )
    }

    private func requirementRow(
        _ text: String,
        systemImage: String
    ) -> some View {
        HStack(spacing: 10) {
            Image(systemName: systemImage)
                .foregroundStyle(FL.accentLight)
                .frame(width: 18)

            Text(text)
                .font(.system(size: 13))
                .foregroundStyle(FL.secondaryText)
        }
    }

    private var reflectionSection: some View {
        VStack(alignment: .leading, spacing: 9) {
            stepHeader(
                number: "1",
                title: "Write a short reflection"
            )

            Text(DeepFocusExitPolicy.reflectionPrompt)
                .font(.system(size: 13))
                .foregroundStyle(FL.secondaryText)
                .fixedSize(
                    horizontal: false,
                    vertical: true
                )

            ZStack(alignment: .topLeading) {
                DeepFocusEntryField(
                    kind: .reflection,
                    text: $reflection
                )
                .frame(height: 112)
                .accessibilityLabel("Reflection")

                if reflection.isEmpty {
                    Text(
                        "Write at least \(DeepFocusExitPolicy.minimumReflectionWords) words…"
                    )
                    .font(.system(size: 14))
                    .foregroundStyle(FL.muted)
                    .padding(.horizontal, 15)
                    .padding(.vertical, 12)
                    .allowsHitTesting(false)
                }
            }
            .background(
                FL.canvas,
                in: RoundedRectangle(cornerRadius: 10)
            )
            .overlay(
                RoundedRectangle(cornerRadius: 10)
                    .stroke(
                        reflectionReady
                            ? FL.success
                            : FL.border
                    )
            )

            HStack {
                Text("Manual entry · paste disabled")
                    .foregroundStyle(FL.muted)

                Spacer()

                Text(
                    "\(reflectionWords) / \(DeepFocusExitPolicy.minimumReflectionWords) words"
                )
                .monospacedDigit()
                .foregroundStyle(
                    reflectionReady
                        ? FL.success
                        : FL.muted
                )
            }
            .font(.caption)
        }
    }

    private var passageSection: some View {
        VStack(alignment: .leading, spacing: 9) {
            stepHeader(
                number: "2",
                title: "Type the passage exactly"
            )

            Text(DeepFocusExitPolicy.passage)
                .font(
                    .system(
                        size: 13,
                        weight: .regular,
                        design: .serif
                    )
                )
                .lineSpacing(4)
                .foregroundStyle(FL.accentLight)
                .fixedSize(
                    horizontal: false,
                    vertical: true
                )
                .padding(14)
                .frame(
                    maxWidth: .infinity,
                    alignment: .leading
                )
                .background(
                    FL.canvas.opacity(0.75),
                    in: RoundedRectangle(cornerRadius: 10)
                )
                .overlay(
                    RoundedRectangle(cornerRadius: 10)
                        .stroke(FL.border)
                )
                .textSelection(.disabled)
                .accessibilityLabel("Passage to type")

            ZStack(alignment: .topLeading) {
                DeepFocusEntryField(
                    kind: .passage,
                    text: $typedPassage
                )
                .frame(height: 108)
                .accessibilityLabel("Typed passage")

                if typedPassage.isEmpty {
                    Text("Type the passage here…")
                        .font(.system(size: 14))
                        .foregroundStyle(FL.muted)
                        .padding(.horizontal, 15)
                        .padding(.vertical, 12)
                        .allowsHitTesting(false)
                }
            }
            .background(
                FL.canvas,
                in: RoundedRectangle(cornerRadius: 10)
            )
            .overlay(
                RoundedRectangle(cornerRadius: 10)
                    .stroke(
                        passageReady
                            ? FL.success
                            : FL.border
                    )
            )

            HStack {
                Text("Manual entry · paste disabled")
                    .foregroundStyle(FL.muted)

                Spacer()

                Text(
                    "\(typedPassage.count) / \(DeepFocusExitPolicy.passage.count) characters"
                )
                .monospacedDigit()
                .foregroundStyle(
                    passageReady
                        ? FL.success
                        : FL.muted
                )
            }
            .font(.caption)
        }
    }

    private func stepHeader(
        number: String,
        title: String
    ) -> some View {
        HStack(spacing: 8) {
            Text(number)
                .font(.system(
                    size: 12,
                    weight: .bold
                ))
                .foregroundStyle(FL.accentLight)
                .frame(width: 22, height: 22)
                .background(
                    FL.accent.opacity(0.18),
                    in: Circle()
                )

            Text(title)
                .font(.headline)
        }
    }

    private var actions: some View {
        VStack(spacing: 12) {
            Button {
                manager.showEmergencyExit = false
            } label: {
                Text("Return to studying")
            }
            .buttonStyle(PrimaryButtonStyle())
            .keyboardShortcut(.cancelAction)

            Button(
                "End session early",
                role: .destructive
            ) {
                manager.finish(completed: false)
            }
            .disabled(!canExit)
            .accessibilityLabel(
                "End Deep Focus session early"
            )
            .help(
                canExit
                    ? "Ends this Deep Focus session now. Saved progress is kept."
                    : "Complete the cool-down, reflection, and exact passage first."
            )

            Divider()

            Text(
                "Emergency recovery: ⌃⇧⌘L while FocusLock is active. Force Quit and shutdown are never blocked."
            )
            .font(.caption)
            .foregroundStyle(FL.muted)
            .multilineTextAlignment(.center)
            .fixedSize(
                horizontal: false,
                vertical: true
            )
        }
    }
}

enum DeepFocusEntryKind {
    case reflection
    case passage
}

struct DeepFocusEntryField: NSViewRepresentable {
    let kind: DeepFocusEntryKind

    @Binding var text: String

    final class Coordinator: NSObject, NSTextViewDelegate {
        var parent: DeepFocusEntryField

        init(parent: DeepFocusEntryField) {
            self.parent = parent
        }

        func textDidChange(
            _ notification: Notification
        ) {
            guard
                let editor =
                    notification.object as? NSTextView
            else {
                return
            }

            parent.text = editor.string
        }

        func textView(
            _ textView: NSTextView,
            shouldChangeTextIn affectedCharRange: NSRange,
            replacementString: String?
        ) -> Bool {
            guard let replacementString else {
                return true
            }

            if replacementString.isEmpty {
                return true
            }

            // Input methods may commit composed text as one replacement.
            if textView.hasMarkedText() {
                return true
            }

            guard
                replacementString.count == 1,
                let character = replacementString.first
            else {
                return false
            }

            let newLength =
                (textView.string as NSString).length
                - affectedCharRange.length
                + (replacementString as NSString).length

            switch parent.kind {
            case .reflection:
                return newLength
                    <= DeepFocusExitPolicy
                        .maximumReflectionCharacters

            case .passage:
                guard
                    character != "\n",
                    character != "\r",
                    character != "\t",
                    replacementString.unicodeScalars
                        .allSatisfy({
                            $0.isASCII
                                && $0.value >= 0x20
                                && $0.value != 0x7F
                        })
                else {
                    return false
                }

                return newLength
                    <= DeepFocusExitPolicy.passage.count
            }
        }
    }

    func makeCoordinator() -> Coordinator {
        Coordinator(parent: self)
    }

    func makeNSView(
        context: Context
    ) -> NSScrollView {
        let scroll = NSScrollView()

        scroll.hasVerticalScroller = true
        scroll.hasHorizontalScroller = false
        scroll.autohidesScrollers = true
        scroll.drawsBackground = false
        scroll.borderType = .noBorder

        let view = ManualOnlyTextView()

        view.delegate = context.coordinator
        view.isEditable = true
        view.isSelectable = true
        view.isRichText = false
        view.drawsBackground = false
        view.font = .systemFont(ofSize: 14)
        view.textColor = NSColor(
            calibratedWhite: 0.94,
            alpha: 1
        )
        view.insertionPointColor = .white

        view.isAutomaticQuoteSubstitutionEnabled = false
        view.isAutomaticDashSubstitutionEnabled = false
        view.isAutomaticTextReplacementEnabled = false
        view.isAutomaticSpellingCorrectionEnabled = false
        view.isAutomaticTextCompletionEnabled = false
        view.isContinuousSpellCheckingEnabled = false
        view.isGrammarCheckingEnabled = false
        view.smartInsertDeleteEnabled = false

        view.isVerticallyResizable = true
        view.isHorizontallyResizable = false
        view.autoresizingMask = [.width]
        view.minSize = .zero
        view.maxSize = NSSize(
            width: CGFloat.greatestFiniteMagnitude,
            height: CGFloat.greatestFiniteMagnitude
        )
        view.textContainerInset = NSSize(
            width: 10,
            height: 10
        )
        view.textContainer?.widthTracksTextView = true
        view.textContainer?.containerSize = NSSize(
            width: 520,
            height: CGFloat.greatestFiniteMagnitude
        )

        view.unregisterDraggedTypes()

        scroll.documentView = view

        return scroll
    }

    func updateNSView(
        _ scroll: NSScrollView,
        context: Context
    ) {
        context.coordinator.parent = self

        guard
            let view =
                scroll.documentView as? ManualOnlyTextView,
            view.string != text
        else {
            return
        }

        view.string = text
    }
}
