import SwiftUI

struct CanvasSectionView: View {
    @Bindable var canvas: CanvasStore

    @State private var showSettings = false

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            SectionCaption("Canvas")

            if canvas.isConnected {
                connectedCard
            } else {
                connectCard
            }

            if let error = canvas.errorMessage {
                Text(error)
                    .font(.caption)
                    .foregroundStyle(FL.danger)
                    .fixedSize(horizontal: false, vertical: true)
            } else if let status = canvas.statusMessage,
                      !status.isEmpty {
                Text(status)
                    .font(.caption)
                    .foregroundStyle(FL.muted)
            }
        }
        .task {
            await canvas.refreshCredentialState()
        }
        .sheet(isPresented: $showSettings) {
            CanvasSettingsView(canvas: canvas)
        }
    }

    private var connectCard: some View {
        HStack(spacing: 14) {
            Image(systemName: "graduationcap.fill")
                .font(.system(size: 21))
                .foregroundStyle(FL.accentLight)
                .frame(width: 32)

            VStack(alignment: .leading, spacing: 4) {
                Text("Connect your Canvas account")
                    .font(.system(size: 15, weight: .medium))

                Text("See current grades, missing work, and upcoming deadlines from your school's Canvas.")
                    .font(.caption)
                    .foregroundStyle(FL.secondaryText)
                    .fixedSize(horizontal: false, vertical: true)
            }

            Spacer(minLength: 12)

            Button("Connect Canvas") {
                showSettings = true
            }
            .buttonStyle(.bordered)
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .flSurface(radius: 12)
    }

    private var connectedCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 12) {
                Image(systemName: "graduationcap.fill")
                    .foregroundStyle(FL.accentLight)

                VStack(alignment: .leading, spacing: 2) {
                    Text(canvas.dashboard?.user.name ?? "Canvas")
                        .font(.system(size: 15, weight: .medium))
                        .lineLimit(1)

                    Text(syncSubtitle)
                        .font(.caption)
                        .foregroundStyle(FL.muted)
                        .lineLimit(1)
                }

                Spacer()

                if canvas.isLoading {
                    ProgressView()
                        .controlSize(.small)
                }

                Button {
                    Task {
                        await canvas.sync()
                    }
                } label: {
                    Image(systemName: "arrow.clockwise")
                }
                .buttonStyle(IconButtonStyle())
                .disabled(canvas.isLoading)
                .help("Sync Canvas")

                Button {
                    showSettings = true
                } label: {
                    Image(systemName: "slider.horizontal.3")
                }
                .buttonStyle(IconButtonStyle())
                .help("Canvas settings")
            }

            if let dashboard = canvas.dashboard {
                Divider()
                    .overlay(FL.border)

                if !dashboard.openMissing.isEmpty {
                    missingSummary(dashboard.openMissing)
                }

                if dashboard.courses.isEmpty {
                    Text("No active courses found.")
                        .font(.caption)
                        .foregroundStyle(FL.muted)
                } else {
                    VStack(spacing: 8) {
                        ForEach(
                            Array(dashboard.courses.prefix(6))
                        ) { course in
                            courseRow(course)
                        }
                    }

                    if dashboard.courses.count > 6 {
                        Text(
                            "Plus \(dashboard.courses.count - 6) more courses."
                        )
                        .font(.caption2)
                        .foregroundStyle(FL.muted)
                    }
                }

                let upcoming = dashboard.upcoming()

                if !upcoming.isEmpty {
                    VStack(alignment: .leading, spacing: 8) {
                        SectionCaption("Upcoming")

                        ForEach(upcoming) { assignment in
                            upcomingRow(
                                assignment,
                                courseName: dashboard.courseName(
                                    for: assignment.courseID
                                )
                            )
                        }
                    }
                    .padding(.top, 4)
                }
            } else {
                Text("Connected. Press Sync to pull courses and grades.")
                    .font(.caption)
                    .foregroundStyle(FL.secondaryText)
            }
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .flSurface(radius: 12)
    }

    private var syncSubtitle: String {
        guard let syncedAt = canvas.dashboard?.syncedAt else {
            return "Connected"
        }

        return "Last synced \(syncedAt.formatted(date: .abbreviated, time: .shortened))"
    }

    private func missingSummary(
        _ missing: [CanvasAssignment]
    ) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Label(
                "\(missing.count) missing assignment\(missing.count == 1 ? "" : "s")",
                systemImage: "exclamationmark.triangle.fill"
            )
            .font(.caption.weight(.semibold))
            .foregroundStyle(FL.warning)

            Text(
                missing.prefix(3).map(\.name).joined(separator: " · ")
            )
            .font(.caption2)
            .foregroundStyle(FL.secondaryText)
            .lineLimit(2)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(10)
        .background(
            FL.warning.opacity(0.08),
            in: RoundedRectangle(cornerRadius: 8)
        )
    }

    private func courseRow(
        _ course: CanvasCourse
    ) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 12) {
            VStack(alignment: .leading, spacing: 1) {
                Text(course.name)
                    .font(.system(size: 13, weight: .medium))
                    .lineLimit(1)

                if course.courseCode != course.name {
                    Text(course.courseCode)
                        .font(.caption2)
                        .foregroundStyle(FL.muted)
                        .lineLimit(1)
                }
            }

            Spacer(minLength: 12)

            Text(course.gradeLabel)
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(gradeColor(course))
        }
    }

    private func upcomingRow(
        _ assignment: CanvasAssignment,
        courseName: String
    ) -> some View {
        HStack(alignment: .top, spacing: 10) {
            Image(systemName: "circle.fill")
                .font(.system(size: 5))
                .foregroundStyle(FL.accent)
                .padding(.top, 5)

            VStack(alignment: .leading, spacing: 2) {
                Text(assignment.name)
                    .font(.system(size: 13))
                    .lineLimit(1)

                Text(upcomingDetail(assignment, courseName: courseName))
                    .font(.caption2)
                    .foregroundStyle(FL.muted)
                    .lineLimit(1)
            }

            Spacer(minLength: 8)
        }
    }

    private func upcomingDetail(
        _ assignment: CanvasAssignment,
        courseName: String
    ) -> String {
        var parts: [String] = [courseName]

        if let due = assignment.dueAt {
            parts.append(
                "due \(due.formatted(date: .abbreviated, time: .shortened))"
            )
        }

        if let points = assignment.pointsPossible {
            parts.append("\(points.formatted(.number.precision(.fractionLength(0...1)))) pts")
        }

        return parts.joined(separator: " · ")
    }

    private func gradeColor(
        _ course: CanvasCourse
    ) -> Color {
        guard let score = course.currentScore else {
            return FL.secondaryText
        }

        return score < 70 ? FL.warning : FL.primaryText
    }
}

struct CanvasSettingsView: View {
    @Bindable var canvas: CanvasStore

    @Environment(\.dismiss)
    private var dismiss

    @State private var urlText = ""

    @State private var tokenText = ""

    @State private var message = ""

    @State private var failed = false

    @State private var working = false

    @State private var loaded = false

    var body: some View {
        VStack(alignment: .leading, spacing: 22) {
            HStack {
                VStack(alignment: .leading, spacing: 6) {
                    Text("Canvas connection")
                        .font(.system(size: 23, weight: .semibold))

                    Text("Read-only access to your school's Canvas.")
                        .foregroundStyle(FL.secondaryText)
                }

                Spacer()

                Button {
                    dismiss()
                } label: {
                    Image(systemName: "xmark")
                }
                .buttonStyle(IconButtonStyle())
                .disabled(working)
            }

            VStack(alignment: .leading, spacing: 10) {
                SectionCaption("Canvas address")

                TextField(
                    "yourschool.instructure.com",
                    text: $urlText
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
                .disabled(working)

                Text("Use the address in your browser when Canvas is open, for example yourschool.instructure.com.")
                    .font(.caption)
                    .foregroundStyle(FL.muted)
                    .fixedSize(horizontal: false, vertical: true)
            }

            VStack(alignment: .leading, spacing: 10) {
                HStack {
                    SectionCaption("API token")

                    Spacer()

                    if canvas.hasToken {
                        Label(
                            "Saved in Keychain",
                            systemImage: "checkmark.shield.fill"
                        )
                        .font(.caption)
                        .foregroundStyle(FL.success)
                    }
                }

                SecureField(
                    canvas.hasToken
                        ? "Enter a replacement token"
                        : "Paste your Canvas API token",
                    text: $tokenText
                )
                .textFieldStyle(.plain)
                .padding(13)
                .flSurface(radius: 10)
                .disabled(working)

                Text("In Canvas, open Account → Settings → + New Access Token, then paste it here. FocusLock stores the token only in Keychain and sends only GET requests to your Canvas server.")
                    .font(.caption)
                    .foregroundStyle(FL.muted)
                    .fixedSize(horizontal: false, vertical: true)
            }

            if !message.isEmpty {
                Text(message)
                    .font(.caption)
                    .foregroundStyle(
                        failed ? FL.danger : FL.success
                    )
                    .fixedSize(horizontal: false, vertical: true)
            }

            HStack(alignment: .top, spacing: 10) {
                Image(systemName: "lock.shield")
                    .foregroundStyle(FL.accentLight)

                Text("Canvas tokens inherit your Canvas access. FocusLock only reads courses, assignments, grades, and missing work.")
                    .font(.caption)
                    .foregroundStyle(FL.secondaryText)
                    .fixedSize(horizontal: false, vertical: true)
            }

            Button {
                Task {
                    await connect()
                }
            } label: {
                HStack(spacing: 8) {
                    if working {
                        ProgressView()
                            .controlSize(.small)
                    }

                    Text(working ? "Connecting…" : "Save & Connect")
                }
            }
            .buttonStyle(PrimaryButtonStyle())
            .disabled(!canSubmit || working)

            if canvas.hasToken {
                Button("Disconnect Canvas", role: .destructive) {
                    Task {
                        await disconnect()
                    }
                }
                .disabled(working)
            }
        }
        .padding(30)
        .frame(width: 540)
        .background(FL.canvas)
        .preferredColorScheme(.dark)
        .task {
            await load()
        }
    }

    private var canSubmit: Bool {
        let hasAddress = !urlText.trimmingCharacters(
            in: .whitespacesAndNewlines
        ).isEmpty
        let hasNewToken = !tokenText.trimmingCharacters(
            in: .whitespacesAndNewlines
        ).isEmpty

        return hasAddress && (hasNewToken || canvas.hasToken)
    }

    private func load() async {
        await canvas.refreshCredentialState()

        if !loaded {
            urlText = canvas.savedBaseURLText
            loaded = true
        }
    }

    private func connect() async {
        working = true

        defer {
            working = false
        }

        let connected = await canvas.saveConnection(
            baseURLText: urlText,
            token: tokenText
        )

        if connected {
            tokenText = ""
            message = ""
            failed = false
            dismiss()
        } else {
            message = canvas.errorMessage
                ?? "Could not connect to Canvas."
            failed = true
        }
    }

    private func disconnect() async {
        working = true

        defer {
            working = false
        }

        await canvas.disconnect()
        await canvas.refreshCredentialState()

        if let error = canvas.errorMessage {
            message = error
            failed = true
        } else {
            urlText = ""
            tokenText = ""
            message = "Canvas disconnected."
            failed = false
        }
    }
}
