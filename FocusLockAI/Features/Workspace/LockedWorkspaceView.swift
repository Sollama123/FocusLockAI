import SwiftUI
import AppKit

struct LockedWorkspaceView: View {
    @Bindable var store: StudyStore

    var body: some View {
        ZStack {
            FL.canvas.ignoresSafeArea()

            VStack(spacing: 0) {
                WorkspaceHUD(store: store)

                Rectangle()
                    .fill(FL.border)
                    .frame(height: 1)

                HSplitView {
                    NotesReaderView(
                        store: store
                    )
                    .frame(
                        minWidth: 340,
                        idealWidth: 600
                    )

                    TutorView(
                        store: store
                    )
                    .frame(
                        minWidth: 420,
                        idealWidth: 570
                    )
                }
            }
            .disabled(
                store.lock.showEmergencyExit
            )

            if store.showScratchpad && !store.lock.showEmergencyExit {
                scratchpad
                    .transition(
                        .scale(
                            scale: 0.96,
                            anchor: .topTrailing
                        )
                        .combined(with: .opacity)
                    )
            }

            if store.lock.showEmergencyExit {
                Group {
                    if store.lock.isDeepFocus {
                        DeepFocusExitView(
                            manager: store.lock
                        )
                    } else {
                        EmergencyExitView(
                            manager: store.lock
                        )
                    }
                }
                .transition(.opacity)
                .zIndex(20)
            }
        }
        .foregroundStyle(FL.primaryText)
        .preferredColorScheme(.dark)
        .tint(FL.accent)
        .animation(
            FL.spring,
            value: store.showScratchpad
        )
        .animation(
            FL.spring,
            value: store.lock.showEmergencyExit
        )
        .alert(
            "FocusLock",
            isPresented: Binding(
                get: { store.errorMessage != nil },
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

    private var scratchpad: some View {
        VStack {
            HStack {
                Spacer()

                VStack(spacing: 14) {
                    HStack {
                        Label(
                            "Quick capture",
                            systemImage: "square.and.pencil"
                        )
                        .font(.headline)

                        Spacer()

                        Text("⌘J")
                            .foregroundStyle(FL.muted)

                        Button {
                            store.showScratchpad = false
                        } label: {
                            Image(systemName: "xmark")
                        }
                        .buttonStyle(IconButtonStyle())
                    }

                    TextEditor(
                        text: $store.scratchpad
                    )
                    .font(.system(size: 15))
                    .scrollContentBackground(.hidden)
                    .padding(12)
                    .background(
                        FL.canvas.opacity(0.6),
                        in: RoundedRectangle(
                            cornerRadius: 10
                        )
                    )
                }
                .padding(18)
                .frame(width: 380, height: 315)
                .background(
                    .ultraThinMaterial,
                    in: RoundedRectangle(
                        cornerRadius: 18
                    )
                )
                .overlay(
                    RoundedRectangle(cornerRadius: 18)
                        .stroke(FL.border)
                )
                .shadow(
                    color: .black.opacity(0.35),
                    radius: 30,
                    y: 14
                )
            }

            Spacer()
        }
        .padding(.top, 82)
        .padding(.trailing, 22)
        .allowsHitTesting(!store.lock.showEmergencyExit)
        .accessibilityHidden(store.lock.showEmergencyExit)
    }
}

struct WorkspaceHUD: View {
    @Bindable var store: StudyStore

    var body: some View {
        VStack(spacing: 0) {
            GeometryReader { geometry in
                ZStack(alignment: .leading) {
                    FL.elevated

                    Capsule()
                        .fill(
                            LinearGradient(
                                colors: [
                                    FL.accent,
                                    FL.accentLight
                                ],
                                startPoint: .leading,
                                endPoint: .trailing
                            )
                        )
                        .frame(
                            width: geometry.size.width
                                * store.lock.progress
                        )
                        .shadow(
                            color: FL.accent,
                            radius: 8
                        )
                        .animation(
                            .linear(duration: 0.35),
                            value: store.lock.progress
                        )
                }
            }
            .frame(height: 3)

            HStack(spacing: 18) {
                FocusLogo()

                Divider()
                    .frame(height: 22)

                HStack(spacing: 10) {
                    Circle()
                        .fill(
                            store.lock.isIdle
                                ? FL.warning
                                : FL.success
                        )
                        .frame(width: 7, height: 7)

                    Text(store.lock.formattedTime)
                        .font(
                            .system(
                                size: 25,
                                weight: .medium,
                                design: .rounded
                            )
                        )
                        .monospacedDigit()
                        .shadow(
                            color: FL.accent.opacity(0.45),
                            radius: 15
                        )
                        .contentTransition(
                            .numericText()
                        )

                    if store.lock.isIdle {
                        Text("Idle · paused")
                            .font(.caption)
                            .foregroundStyle(FL.warning)
                    }
                }

                Spacer()

                if store.lock.isDeepFocus {
                    HStack(spacing: 6) {
                        Image(
                            systemName: "lock.shield.fill"
                        )

                        Text("Deep Focus")
                    }
                    .font(.system(
                        size: 11,
                        weight: .semibold
                    ))
                    .foregroundStyle(FL.accentLight)
                    .padding(.horizontal, 10)
                    .padding(.vertical, 6)
                    .background(
                        FL.accent.opacity(0.14),
                        in: Capsule()
                    )
                    .overlay(
                        Capsule()
                            .stroke(FL.accent.opacity(0.35))
                    )
                    .help(
                        "Ending early requires a cool-down, a reflection, and typing a passage exactly. Emergency recovery: ⌃⇧⌘L."
                    )
                    .accessibilityLabel("Deep Focus is on")
                }

                HStack(spacing: 7) {
                    Image(systemName: "sparkles")
                        .foregroundStyle(FL.accentLight)

                    Text(store.activeModel)
                        .lineLimit(1)
                        .truncationMode(.middle)
                }
                .font(.system(size: 12, weight: .medium))
                .padding(.horizontal, 12)
                .padding(.vertical, 7)
                .background(
                    FL.elevated,
                    in: Capsule()
                )

                Text(store.usageLabel)
                    .font(
                        .system(
                            size: 12,
                            design: .monospaced
                        )
                    )
                    .foregroundStyle(FL.secondaryText)
                    .lineLimit(1)
                    .help(
                        "Approximate token usage only. This is not a billing record."
                    )

                if store.checkpointSaveFailed {
                    Image(systemName: "exclamationmark.triangle.fill")
                        .foregroundStyle(FL.warning)
                        .help(
                            "Autosave failed. FocusLock will try again when the session ends."
                        )
                        .accessibilityLabel("Autosave failed")
                }

                Button {
                    store.showScratchpad.toggle()
                } label: {
                    Image(
                        systemName: "square.and.pencil"
                    )
                }
                .buttonStyle(IconButtonStyle())
                .help("Quick capture · ⌘J")

                Button {
                    store.lock.requestExit()
                } label: {
                    Label(
                        "Exit",
                        systemImage:
                            "rectangle.portrait.and.arrow.right"
                    )
                    .font(.system(size: 12))
                    .foregroundStyle(FL.danger)
                    .padding(.horizontal, 12)
                    .padding(.vertical, 8)
                    .background(
                        FL.danger.opacity(0.07),
                        in: RoundedRectangle(
                            cornerRadius: 8
                        )
                    )
                }
                .buttonStyle(.plain)
            }
            .padding(.horizontal, 24)
            .frame(height: 66)
        }
        .background(FL.canvas)
    }
}

struct NotesReaderView: View {
    @Bindable var store: StudyStore

    private var hiddenForRecall: Bool {
        store.mode == .feynman
    }

    var body: some View {
        VStack(spacing: 0) {
            HStack {
                SectionCaption("Reference notes")

                Spacer()

                Text(
                    "\(store.referenceCharacterCount.formatted()) characters"
                )
                .font(.caption)
                .foregroundStyle(FL.muted)
            }
            .padding(.horizontal, 26)
            .frame(height: 58)

            ZStack {
                MarkdownNotesReader(
                    text: store.referenceText,
                    isHidden: hiddenForRecall
                )
                .padding(.horizontal, 22)
                .blur(
                    radius: hiddenForRecall ? 14 : 0
                )
                .allowsHitTesting(!hiddenForRecall)
                .accessibilityHidden(hiddenForRecall)

                if hiddenForRecall {
                    FL.canvas.opacity(0.38)

                    VStack(spacing: 14) {
                        Image(
                            systemName: "brain.head.profile"
                        )
                        .font(.system(size: 34))
                        .foregroundStyle(FL.accentLight)

                        Text("Trust your memory.")
                            .font(
                                .system(
                                    size: 20,
                                    weight: .semibold
                                )
                            )

                        Text(
                            "Your notes are hidden during recall."
                        )
                        .foregroundStyle(FL.secondaryText)
                    }
                    .padding(30)
                    .background(
                        .ultraThinMaterial,
                        in: RoundedRectangle(
                            cornerRadius: 18
                        )
                    )
                }
            }
            .animation(
                FL.spring,
                value: hiddenForRecall
            )

            HStack {
                Image(systemName: "text.cursor")

                Text(
                    hiddenForRecall
                        ? "Notes hidden during recall"
                        : "Select a passage to explain"
                )

                Spacer()

                Text("⌘E")
                    .font(
                        .system(
                            size: 12,
                            design: .monospaced
                        )
                    )
            }
            .font(.caption)
            .foregroundStyle(FL.muted)
            .padding(.horizontal, 26)
            .frame(height: 44)
        }
        .background(FL.canvas)
    }
}

final class NotesReaderTextView: NSTextView {}

struct MarkdownNotesReader: NSViewRepresentable {
    let text: String
    let isHidden: Bool

    final class Coordinator {
        var displayedText = ""
        var wasHidden = false
        var savedScrollOrigin: NSPoint?
    }

    func makeCoordinator() -> Coordinator {
        Coordinator()
    }

    func makeNSView(
        context: Context
    ) -> NSScrollView {
        let scroll = NSScrollView()

        scroll.hasVerticalScroller = true
        scroll.autohidesScrollers = true
        scroll.drawsBackground = false

        let reader = NotesReaderTextView()

        reader.isEditable = false
        reader.isSelectable = true
        reader.isRichText = true
        reader.drawsBackground = false

        reader.isVerticallyResizable = true
        reader.isHorizontallyResizable = false

        reader.autoresizingMask = [.width]

        reader.minSize = .zero

        reader.maxSize = NSSize(
            width: CGFloat.greatestFiniteMagnitude,
            height: CGFloat.greatestFiniteMagnitude
        )

        reader.textContainerInset = NSSize(
            width: 14,
            height: 16
        )

        reader.textContainer?.widthTracksTextView = true

        reader.textContainer?.containerSize = NSSize(
            width: 600,
            height: CGFloat.greatestFiniteMagnitude
        )

        reader.selectedTextAttributes = [
            .backgroundColor:
                NSColor.systemIndigo.withAlphaComponent(0.45),

            .foregroundColor:
                NSColor.white
        ]

        scroll.documentView = reader

        return scroll
    }

    func updateNSView(
        _ scroll: NSScrollView,
        context: Context
    ) {
        guard
            let reader = scroll.documentView as? NotesReaderTextView
        else {
            return
        }

        if context.coordinator.displayedText != text {
            context.coordinator.displayedText = text
            applyText(text, to: reader)
        }

        context.coordinator.updateVisibility(
            isHidden: isHidden,
            reader: reader,
            scroll: scroll
        )
    }

    private func applyText(
        _ text: String,
        to reader: NotesReaderTextView
    ) {
        let result = NSMutableAttributedString(
            string: ""
        )

        let lines = text.components(
            separatedBy: .newlines
        )

        for line in lines {
            let heading = line.hasPrefix("# ")
            let subheading = line.hasPrefix("## ")

            let displayed: String

            if heading {
                displayed = String(line.dropFirst(2))
            } else if subheading {
                displayed = String(line.dropFirst(3))
            } else {
                displayed = line
            }

            let font: NSFont

            if heading {
                font = .systemFont(
                    ofSize: 24,
                    weight: .semibold
                )
            } else if subheading {
                font = .systemFont(
                    ofSize: 18,
                    weight: .semibold
                )
            } else {
                font = .systemFont(
                    ofSize: 16,
                    weight: .regular
                )
            }

            let paragraph = NSMutableParagraphStyle()

            paragraph.lineSpacing = 6

            paragraph.paragraphSpacing =
                heading || subheading ? 14 : 5

            let attributed = NSMutableAttributedString(
                string: displayed + "\n",
                attributes: [
                    .font: font,

                    .foregroundColor:
                        NSColor(
                            calibratedWhite:
                                heading ? 0.98 : 0.84,
                            alpha: 1
                        ),

                    .paragraphStyle: paragraph
                ]
            )

            result.append(attributed)
        }

        reader.textStorage?.setAttributedString(
            result
        )

        reader.scrollToBeginningOfDocument(nil)
    }
}

private extension MarkdownNotesReader.Coordinator {
    func updateVisibility(
        isHidden: Bool,
        reader: NotesReaderTextView,
        scroll: NSScrollView
    ) {
        guard isHidden != wasHidden else {
            return
        }

        if isHidden {
            savedScrollOrigin = scroll.contentView.bounds.origin

            reader.setSelectedRange(
                NSRange(location: 0, length: 0)
            )

            if reader.window?.firstResponder === reader {
                reader.window?.makeFirstResponder(nil)
            }

            reader.isSelectable = false
            reader.setAccessibilityHidden(true)
        } else {
            reader.isSelectable = true
            reader.setAccessibilityHidden(false)
            reader.setSelectedRange(
                NSRange(location: 0, length: 0)
            )

            if let origin = savedScrollOrigin {
                savedScrollOrigin = nil

                DispatchQueue.main.async { [weak scroll] in
                    guard let scroll else {
                        return
                    }

                    scroll.contentView.scroll(to: origin)
                    scroll.reflectScrolledClipView(
                        scroll.contentView
                    )
                }
            }
        }

        wasHidden = isHidden
    }
}
