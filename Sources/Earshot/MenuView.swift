import SwiftUI
import UniformTypeIdentifiers

/// The popover under the menu bar icon: apps playing sound, one click to start.
struct MenuView: View {
    @Environment(AppState.self) private var state
    @Environment(\.openWindow) private var openWindow
    @Environment(\.openSettings) private var openSettings
    @ViewState private var showQuiet = false
    @AppStorage(Pref.includeMic) private var includeMic = false
    @AppStorage(Pref.mode) private var mode = TranscriptionMode.afterCall.rawValue
    @AppStorage(Pref.subtitles) private var subtitles = false

    private var playing: [AudioApp] { state.apps.filter(\.isPlaying) }
    private var quiet: [AudioApp] { state.apps.filter { !$0.isPlaying } }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            header
            if state.recorder.isActive {
                RecordingCard()
            } else {
                if let event = state.event { EventChip(title: event.title, end: event.end) }
                appList
                modePicker
                VStack(alignment: .leading, spacing: 6) {
                    Toggle("Include my microphone", isOn: $includeMic)
                        .help("Also transcribe what you say, under your name.")
                    if includeMic { MicPicker().padding(.leading, 20) }
                    Toggle("Show live subtitles", isOn: $subtitles)
                        .help("Show the last two lines said in a small window")
                }
                .toggleStyle(.checkbox).font(.callout).padding(.horizontal, 8)
            }
            if state.queue.current != nil { QueueCard() }
            if let error = state.recorder.error {
                Label(error, systemImage: "exclamationmark.triangle.fill")
                    .font(.callout).foregroundStyle(.orange).fixedSize(horizontal: false, vertical: true)
            }
            if let version = state.updates.available { UpdateCard(version: version) }
            footer
        }
        .padding(16)
        .frame(width: 340)
        .task {
            // Refresh while the popover is open; `.task` stops when it closes.
            if !state.demo { state.event = await CalendarLookup.currentEvent().map { ($0.title, $0.end) } }
            while !Task.isCancelled {
                if !state.demo { state.apps = AudioApp.all() }
                try? await Task.sleep(for: .seconds(1))
            }
        }
    }

    private var header: some View {
        HStack(spacing: 10) {
            AppMark(size: 30)
            VStack(alignment: .leading, spacing: 1) {
                Text("Earshot").font(.headline)
                Text(state.recorder.isActive ? (state.recorder.mode == .live ? "Transcribing on this Mac" : "Recording on this Mac") : "Pick an app to transcribe")
                    .font(.caption).foregroundStyle(.secondary)
            }
            Spacer()
            IconButton(icon: "gearshape") { NSApp.activate(); openSettings() }
                .help("Settings")
        }
    }

    @ViewBuilder private var appList: some View {
        VStack(alignment: .leading, spacing: 2) {
            if playing.isEmpty {
                VStack(spacing: 6) {
                    Image(systemName: "speaker.slash").font(.title2).foregroundStyle(.tertiary)
                    Text("No app is playing sound").font(.callout.weight(.medium))
                    Text("Join your call: it will show up here.").font(.caption).foregroundStyle(.secondary)
                }
                .frame(maxWidth: .infinity).padding(.vertical, 18)
            } else {
                SectionTitle("Playing now")
                ForEach(playing) { app in AppRow(app: app) { start(app) } }
            }
            if !quiet.isEmpty {
                Button {
                    withAnimation(.smooth(duration: 0.25)) { showQuiet.toggle() }
                } label: {
                    HStack(spacing: 4) {
                        SectionTitle("Other apps")
                        Image(systemName: "chevron.right").font(.caption2.weight(.semibold)).foregroundStyle(.tertiary)
                            .rotationEffect(.degrees(showQuiet ? 90 : 0))
                        Spacer()
                    }
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain).padding(.top, 6)
                if showQuiet { ForEach(quiet) { app in AppRow(app: app) { start(app) }.opacity(0.8) } }
            }
            FileRow { pickFiles() }.padding(.top, 2)
        }
    }

    /// After the call (the default) or live, for the next recording.
    private var modePicker: some View {
        VStack(alignment: .leading, spacing: 5) {
            Picker("Transcribe", selection: $mode) {
                Text("After the call").tag(TranscriptionMode.afterCall.rawValue)
                Text("Live").tag(TranscriptionMode.live.rawValue)
            }
            .pickerStyle(.segmented)
            .labelsHidden()
            Text(mode == TranscriptionMode.live.rawValue ? "Words appear as they are said." : "Only the sound is saved during the call. The transcript follows, with each voice.")
                .font(.caption).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
                .padding(.horizontal, 4)
        }
        .padding(.horizontal, 4)
    }

    /// Audio or video files to transcribe, like a recording.
    private func pickFiles() {
        let panel = NSOpenPanel()
        panel.allowsMultipleSelection = true
        panel.allowedContentTypes = [.audio, .movie]
        panel.message = String(localized: "Choose audio or video files to transcribe.")
        panel.prompt = String(localized: "Transcribe")
        NSApp.activate()
        guard panel.runModal() == .OK, !panel.urls.isEmpty else { return }
        state.importFiles(panel.urls)
        show("library")
    }

    private var footer: some View {
        HStack(spacing: 8) {
            PillButton("Library", icon: "books.vertical") { show("library") }
            if state.recorder.isActive || !state.recorder.segments.isEmpty {
                PillButton("Transcript", icon: "text.bubble") { show("transcript") }
            }
            Spacer()
            PillButton("Quit", icon: "power", shortcut: "q") { quit() }
                .help("Quit Earshot (⌘Q)")
        }
    }

    /// Stops a running recording, lets it save its transcript, then quits.
    private func quit() {
        let recorder = state.recorder
        recorder.stop()
        Task { @MainActor in
            let deadline = Date.now.addingTimeInterval(15)
            while recorder.isActive && Date.now < deadline { try? await Task.sleep(for: .milliseconds(100)) }
            NSApp.terminate(nil)
            // `terminate` can be held back while a panel or window is busy; never leave the app running.
            try? await Task.sleep(for: .seconds(1))
            exit(0)
        }
    }

    private func start(_ app: AudioApp) {
        Task {
            await state.recorder.start(app)
            if state.recorder.isActive { show("transcript") }
        }
    }

    private func show(_ id: String) {
        NSApp.activate()
        openWindow(id: id)
    }
}

private struct SectionTitle: View {
    let text: LocalizedStringKey
    init(_ text: LocalizedStringKey) { self.text = text }
    var body: some View {
        Text(text).font(.caption.weight(.semibold)).foregroundStyle(.secondary).padding(.horizontal, 8).padding(.bottom, 2)
    }
}

/// A pill that reads as a button even though the popover never becomes the active window.
private struct PillButton: View {
    let title: LocalizedStringKey
    let icon: String
    var shortcut: KeyEquivalent?
    let action: () -> Void
    @ViewState private var hover = false

    init(_ title: LocalizedStringKey, icon: String, shortcut: KeyEquivalent? = nil, action: @escaping () -> Void) {
        self.title = title
        self.icon = icon
        self.shortcut = shortcut
        self.action = action
    }

    var body: some View {
        Button(action: action) {
            Label(title, systemImage: icon)
                .font(.callout.weight(.medium))
                .foregroundStyle(.primary)
                .padding(.horizontal, 12).padding(.vertical, 5)
                .background(hover ? AnyShapeStyle(.tertiary) : AnyShapeStyle(.quaternary), in: Capsule())
                .contentShape(Capsule())
        }
        .buttonStyle(.plain)
        .keyboardShortcut(shortcut.map { KeyboardShortcut($0) })
        .onHover { h in withAnimation(.easeOut(duration: 0.15)) { hover = h } }
    }
}

/// A round icon button that lights up under the pointer.
private struct IconButton: View {
    let icon: String
    let action: () -> Void
    @ViewState private var hover = false

    var body: some View {
        Button(action: action) {
            Image(systemName: icon)
                .font(.system(size: 15, weight: .medium))
                .foregroundStyle(hover ? AnyShapeStyle(.primary) : AnyShapeStyle(.secondary))
                .frame(width: 30, height: 30)
                .background(hover ? AnyShapeStyle(.quaternary) : AnyShapeStyle(.clear), in: Circle())
                .contentShape(Circle())
        }
        .buttonStyle(.plain)
        .onHover { h in withAnimation(.easeOut(duration: 0.15)) { hover = h } }
    }
}

private struct AppRow: View {
    let app: AudioApp
    let action: () -> Void
    @ViewState private var hover = false

    var body: some View {
        Button(action: action) {
            HStack(spacing: 10) {
                Image(nsImage: app.icon).resizable().frame(width: 30, height: 30)
                VStack(alignment: .leading, spacing: 1) {
                    Text(app.name).font(.body.weight(.medium)).lineLimit(1)
                    Text(app.isPlaying ? "Playing sound" : "Quiet").font(.caption).foregroundStyle(.secondary)
                }
                Spacer()
                if hover {
                    Label("Transcribe", systemImage: "record.circle")
                        .font(.caption.weight(.semibold)).foregroundStyle(.white)
                        .padding(.horizontal, 9).padding(.vertical, 4)
                        .background(.red.gradient, in: Capsule())
                        .transition(.opacity.combined(with: .scale(scale: 0.9)))
                } else if app.isPlaying {
                    Equalizer().frame(width: 18, height: 14)
                }
            }
            .padding(.horizontal, 8).padding(.vertical, 6)
            .background(hover ? AnyShapeStyle(.quaternary) : AnyShapeStyle(.clear), in: RoundedRectangle(cornerRadius: 10))
            .contentShape(RoundedRectangle(cornerRadius: 10))
        }
        .buttonStyle(.plain)
        .onHover { h in withAnimation(.easeOut(duration: 0.15)) { hover = h } }
    }
}

/// Small animated bars for an app that is playing sound.
struct Equalizer: View {
    var color: Color = .green
    var body: some View {
        TimelineView(.animation) { context in
            let t = context.date.timeIntervalSinceReferenceDate
            HStack(alignment: .center, spacing: 2) {
                ForEach(0..<4) { i in
                    let phase = sin(t * (5.0 + Double(i) * 1.7) + Double(i) * 1.3)
                    Capsule().fill(color.gradient).frame(width: 3).frame(height: 4 + 10 * (0.5 + 0.5 * phase))
                }
            }
            .frame(maxHeight: .infinity)
        }
    }
}

/// Live level of the captured sound.
struct LevelMeter: View {
    let level: Float
    var body: some View {
        let db = 20 * log10(max(Double(level), 0.000_01))       // -100...0
        let fill = min(1, max(0, (db + 60) / 50))                // -60 dB -> empty, -10 dB -> full
        HStack(spacing: 2) {
            ForEach(0..<8) { i in
                Capsule().fill(Double(i) / 8 < fill ? AnyShapeStyle(Color.green.gradient) : AnyShapeStyle(.quaternary))
                    .frame(width: 3, height: 6 + CGFloat(i))
            }
        }
        .animation(.easeOut(duration: 0.12), value: fill)
    }
}

/// The last row of the app list: a file instead of an app.
private struct FileRow: View {
    let action: () -> Void
    @ViewState private var hover = false

    var body: some View {
        Button(action: action) {
            HStack(spacing: 10) {
                Image(systemName: "doc.badge.plus")
                    .font(.system(size: 15, weight: .medium)).foregroundStyle(.secondary)
                    .frame(width: 30, height: 30)
                    .background(.quaternary, in: RoundedRectangle(cornerRadius: 8))
                VStack(alignment: .leading, spacing: 1) {
                    Text("Transcribe a file…").font(.body.weight(.medium))
                    Text("Audio or video, with each voice").font(.caption).foregroundStyle(.secondary)
                }
                Spacer()
            }
            .padding(.horizontal, 8).padding(.vertical, 6)
            .background(hover ? AnyShapeStyle(.quaternary) : AnyShapeStyle(.clear), in: RoundedRectangle(cornerRadius: 10))
            .contentShape(RoundedRectangle(cornerRadius: 10))
        }
        .buttonStyle(.plain)
        .onHover { h in withAnimation(.easeOut(duration: 0.15)) { hover = h } }
    }
}

/// A newer release is out on GitHub: one click opens its page, where the new version is downloaded.
private struct UpdateCard: View {
    let version: String

    var body: some View {
        HStack(spacing: 8) {
            Image(systemName: "arrow.down.circle.fill").foregroundStyle(.tint)
            Text("Earshot \(version) is available").font(.callout.weight(.medium)).lineLimit(1)
            Spacer(minLength: 4)
            PillButton("Download", icon: "arrow.up.right") { NSWorkspace.shared.open(UpdateCheck.releasesPage) }
                .help("Open the release page on GitHub")
        }
        .padding(12)
        .glassEffect(.regular, in: RoundedRectangle(cornerRadius: 16))
    }
}

/// The session being transcribed (or whose voices are being told apart), and how many wait.
private struct QueueCard: View {
    @Environment(AppState.self) private var state

    var body: some View {
        let queue = state.queue
        if let job = queue.current, let kind = queue.currentKind {
            VStack(alignment: .leading, spacing: 7) {
                HStack(spacing: 8) {
                    Image(systemName: kind == .voices ? "person.2.wave.2" : kind == .summary ? "sparkles" : "text.word.spacing")
                        .foregroundStyle(.tint)
                    Text(job.title).font(.callout.weight(.medium)).lineLimit(1)
                    Spacer(minLength: 4)
                    Text(queue.progress, format: .percent.precision(.fractionLength(0)))
                        .font(.caption.monospacedDigit()).foregroundStyle(.secondary)
                }
                ProgressView(value: queue.progress).progressViewStyle(.linear).animation(.smooth, value: queue.progress)
                Group {
                    if queue.paused {
                        Text("Waits for the recording to end, so nothing heavy runs meanwhile")
                    } else if queue.jobs.count > 1 {
                        switch kind {
                        case .voices: Text("Telling voices apart · \(queue.jobs.count - 1) waiting")
                        case .summary: Text("Summarizing · \(queue.jobs.count - 1) waiting")
                        case .transcribe: Text("Transcribing · \(queue.jobs.count - 1) waiting")
                        }
                    } else {
                        switch kind {
                        case .voices: Text("Telling voices apart")
                        case .summary: Text("Summarizing")
                        case .transcribe: Text("Transcribing")
                        }
                    }
                }
                .font(.caption).foregroundStyle(.secondary)
            }
            .padding(12)
            .glassEffect(.regular, in: RoundedRectangle(cornerRadius: 16))
        }
    }
}

private struct RecordingCard: View {
    @Environment(AppState.self) private var state
    @Environment(\.openWindow) private var openWindow

    var body: some View {
        let rec = state.recorder
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 10) {
                if let icon = rec.app?.icon { Image(nsImage: icon).resizable().frame(width: 34, height: 34) }
                VStack(alignment: .leading, spacing: 2) {
                    Text(rec.title).font(.headline).lineLimit(1)
                    TimelineView(.periodic(from: .now, by: 1)) { _ in
                        HStack(spacing: 5) {
                            if rec.state == .finishing {
                                ProgressView().controlSize(.mini)
                                Text("Finishing…")
                            } else if rec.away != nil {
                                Image(systemName: "pause.circle.fill")
                                Text("Waiting for \(rec.app?.name ?? "") to come back")
                                    .help("Nothing is recorded until it plays sound again. The session ends if it is not back within 3 minutes.")
                            } else {
                                PulsingDot()
                                Text("Recording · \(rec.elapsed.clock)").monospacedDigit()
                                if rec.includesMic { Image(systemName: "mic.fill").help("Your microphone is included") }
                            }
                        }
                        .font(.caption).foregroundStyle(.secondary)
                    }
                }
                Spacer()
                LevelMeter(level: rec.level)
            }
            if rec.includesMic { MicPicker() }
            // Same choice as before starting, switchable at any time without starting a new session.
            Picker("Transcribe", selection: Binding(get: { rec.mode }, set: { rec.switchMode(to: $0) })) {
                Text("After the call").tag(TranscriptionMode.afterCall)
                Text("Live").tag(TranscriptionMode.live)
            }
            .pickerStyle(.segmented)
            .labelsHidden()
            .disabled(rec.state != .recording)
            if rec.mode == .afterCall {
                Label("Transcribed when the call ends, with each voice", systemImage: "clock")
                    .font(.callout).foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
                    .frame(maxWidth: .infinity, alignment: .leading)
            } else if let last = rec.preview.isEmpty ? rec.segments.last?.text : rec.preview {
                Text(last).font(.callout).foregroundStyle(.secondary).lineLimit(2)
                    .fixedSize(horizontal: false, vertical: true)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .contentTransition(.opacity)
            } else {
                Label("Text appears as soon as someone speaks", systemImage: "waveform")
                    .font(.callout).foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
            HStack {
                Button { NSApp.activate(); openWindow(id: "transcript") } label: { Label("Show transcript", systemImage: "text.bubble") }
                    .buttonStyle(.glass)
                SubtitlesToggle(compact: true)
                Spacer()
                Button { rec.stop() } label: { Label("Stop", systemImage: "stop.fill") }
                    .buttonStyle(.glassProminent).tint(.red).disabled(rec.state != .recording)
            }
        }
        .padding(14)
        .glassEffect(.regular, in: RoundedRectangle(cornerRadius: 18))
    }
}

private struct EventChip: View {
    let title: String
    let end: Date
    var body: some View {
        HStack(spacing: 6) {
            Image(systemName: "calendar").foregroundStyle(.red)
            Text(title).lineLimit(1)
            Spacer(minLength: 4)
            Text("until \(end.formatted(date: .omitted, time: .shortened))").foregroundStyle(.secondary)
        }
        .font(.caption)
        .padding(.horizontal, 10).padding(.vertical, 6)
        .background(.quaternary.opacity(0.6), in: Capsule())
    }
}

/// Which microphone to record: the Mac's default input, or one picked here. Switches at once, even mid-call.
struct MicPicker: View {
    @AppStorage(Pref.micDevice) private var device = ""
    private var devices: [InputDevice] { InputDevices.shared.list }

    var body: some View {
        Picker(selection: $device) {
            Text("System default").tag("")
            Divider()
            ForEach(devices) { d in Text(d.name).tag(d.uid) }
            if !device.isEmpty, !devices.contains(where: { $0.uid == device }) {
                Text("Unplugged microphone").tag(device)
            }
        } label: {
            Label("Microphone", systemImage: "mic")
        }
        .pickerStyle(.menu)
        .font(.callout)
    }
}

struct PulsingDot: View {
    @ViewState private var on = false
    var body: some View {
        // The repeating animation only drives the opacity: applied to the whole view, it also replayed the dot's
        // first layout forever, and the dot kept sliding in from the left.
        Circle().fill(.red).frame(width: 7, height: 7)
            .animation(.easeInOut(duration: 0.9).repeatForever()) { $0.opacity(on ? 1 : 0.35) }
            .onAppear { on = true }
    }
}

/// The app's mark: an ear on a soft gradient, used in the popover and the empty states.
struct AppMark: View {
    var size: CGFloat
    var body: some View {
        RoundedRectangle(cornerRadius: size * 0.28, style: .continuous)
            .fill(LinearGradient(colors: [Color(red: 0.36, green: 0.42, blue: 1), Color(red: 0.62, green: 0.32, blue: 0.95)], startPoint: .topLeading, endPoint: .bottomTrailing))
            .overlay(Image(systemName: "ear.badge.waveform").font(.system(size: size * 0.5, weight: .semibold)).foregroundStyle(.white))
            .frame(width: size, height: size)
    }
}
