import SwiftUI
import AppKit

// Keep the property-wrapper spelling distinct from newer SDK State macros.
private typealias ShelfState<Value> = State<Value>

@main
struct SoundShelfApp: App {
    @NSApplicationDelegateAdaptor(SoundShelfAppDelegate.self) private var appDelegate
    init() {
        if CommandLine.arguments.contains("--diagnose") {
            let audio = AudioController()
            audio.refresh()
            let outputs = audio.devices.map { device -> [String: Any] in
                var result: [String: Any] = ["id": device.id, "name": device.name, "selected": device.id == audio.selected]
                if let volume = device.volume { result["volume"] = volume }
                return result
            }
            var result: [String: Any] = ["outputs": outputs]
            if let error = audio.error { result["error"] = error }
            if let data = try? JSONSerialization.data(withJSONObject: result, options: [.prettyPrinted, .sortedKeys]) {
                print(String(decoding: data, as: UTF8.self))
            }
            exit(audio.error == nil ? 0 : 1)
        }
    }
    var body: some Scene {
        Settings { EmptyView() }
    }
}

final class ShelfPresentation: ObservableObject {
    static let micVisibilityKey = "shelfShowsMicrophones"
    @Published var showsAppearance = false
}

struct ShelfView: View {
    @ObservedObject var model: MediaModel
    @ObservedObject var shelfMute: ShelfMuteController
    @ObservedObject var macMute: MacMuteController
    @ObservedObject var microphoneMute: MicrophoneMuteController
    @ObservedObject var presentation: ShelfPresentation
    var restartApp: () -> Void = {}
    var updateAppearance: (ShelfTheme) -> Void = { _ in }
    @AppStorage(ShelfTheme.preferenceKey) private var theme = ShelfTheme.system
    @AppStorage("shelfOpacity") private var opacity: Double?
    @AppStorage(ShelfBackdrop.transparencyKey) private var glassTransparency = 0.0
    @AppStorage(ShelfPresentation.micVisibilityKey) private var showsMicrophones = false
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.colorSchemeContrast) private var contrast
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency
    private var resolvedScheme: ColorScheme { theme.colorScheme ?? colorScheme }
    private var palette: ShelfPalette { ShelfPalette(theme: theme, dark: resolvedScheme == .dark) }

    private var listHeight: CGFloat {
        let visibleMicCount = showsMicrophones ? model.microphoneSources.count : 0
        let rows = min(max(model.sources.count, visibleMicCount), 7)
        return max(120, CGFloat(rows) * PlayerRow.height)
    }

    var body: some View {
        Group {
            if presentation.showsAppearance {
                ShelfThemePicker(selection: $theme, opacity: $opacity, glassTransparency: $glassTransparency, palette: palette) {
                    presentation.showsAppearance = false
                }
            } else {
                shelf
            }
        }
        .background {
            ShelfBackdrop(palette: palette, tint: opacity, transparency: glassTransparency,
                          opaque: reduceTransparency || contrast == .increased)
        }
        .environment(\.colorScheme, resolvedScheme)
        .onChange(of: theme) { updateAppearance($0) }
    }

    private var shelf: some View {
        VStack(spacing: 8) {
            HStack(alignment: .top, spacing: 12) {
                sourceColumn("Sound", symbol: "waveform", showsMicToggle: true) {
                    soundSources
                }
                if showsMicrophones {
                    Rectangle().fill(dividerColor)
                        .frame(width: 1, height: listHeight + 32)
                        .accessibilityHidden(true)
                    VStack(spacing: 8) {
                        sourceColumn("Mic", symbol: "mic") {
                            microphoneSources
                        }
                        Rectangle().fill(dividerColor).frame(height: 1)
                            .accessibilityHidden(true)
                        microphoneFooter
                    }
                    .frame(maxWidth: .infinity)
                }
            }
            if let error = macMute.error ?? model.error {
                HStack(alignment: .top) {
                    Text(error).font(.caption).foregroundStyle(palette.red)
                    Spacer()
                    Button {
                        model.error = nil
                        macMute.error = nil
                    } label: {
                        Image(systemName: "xmark")
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("Dismiss error")
                }
                .padding(8)
            }
        }
        .padding(12)
        .frame(width: showsMicrophones ? 680 : 360)
        .foregroundStyle(palette.text)
        .contentShape(Rectangle())
        .contextMenu {
            Button("Theme…") { presentation.showsAppearance = true }
            Toggle("Show Mic", isOn: $showsMicrophones)
            Divider()
            Button(shelfMute.menuTitle) { shelfMute.toggle() }
                .disabled(!shelfMute.canToggleFromMenu)
            Button(macMute.menuTitle) { macMute.toggle() }
            Divider()
            Toggle("Connect Spotify & Music", isOn: $model.nativeEnabled)
            Button("Browser setup…") { model.openGuide() }
            Divider()
            Button("Restart SoundShelf") { restartApp() }
            Button("Quit SoundShelf") { NSApplication.shared.terminate(nil) }
        }
    }

    @ViewBuilder private var soundSources: some View {
        if model.sources.isEmpty {
            VStack(alignment: .leading, spacing: 8) {
                Text("No players yet").font(.system(size: 13, weight: .medium))
                Text("Connect a browser or music app.")
                    .font(.callout)
                    .foregroundStyle(palette.secondary)
                Button("Connect browser") { model.openGuide() }
            }
            .padding(12)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        } else {
            ScrollView {
                LazyVStack(spacing: 0) {
                    ForEach(model.sources) { source in
                        PlayerRow(source: source, model: model, palette: palette, masterMuted: shelfMute.isMuted)
                    }
                }
            }
        }
    }

    @ViewBuilder private var microphoneSources: some View {
        if model.microphoneSources.isEmpty {
            Text("No microphone sources")
                .font(.callout)
                .foregroundStyle(palette.secondary)
                .padding(12)
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        } else {
            ScrollView {
                LazyVStack(spacing: 0) {
                    ForEach(model.microphoneSources) { source in
                        MicrophoneRow(source: source, model: model, palette: palette, masterMuted: microphoneMute.isMuted)
                    }
                }
            }
        }
    }

    private var microphoneFooter: some View {
        VStack(spacing: 8) {
            ShelfAction(
                title: microphoneMute.isMuted ? "Unmute Microphones" : "Mute Microphones",
                icon: Image(systemName: microphoneMute.isMuted ? "mic.fill" : "mic.slash.fill"),
                isMuted: microphoneMute.isMuted,
                palette: palette,
                action: { microphoneMute.toggle() }
            )
            .disabled(microphoneMute.isBusy || !model.busyMicrophoneIDs.isEmpty || (!microphoneMute.isMuted && !microphoneMute.canMute))
            .help(microphoneMute.isMuted ? "Unmute only microphones muted by this button in this app session." : "Mute supported microphone sources. Unsupported sources are unchanged.")
            Text("Supported sources only")
                .font(.caption)
                .foregroundStyle(palette.secondary)
        }
        .frame(maxWidth: .infinity)
    }

    private func sourceColumn<Content: View>(
        _ title: String, symbol: String, showsMicToggle: Bool = false, @ViewBuilder content: () -> Content
    ) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack {
                Label(title, systemImage: symbol)
                    .font(.system(size: 13, weight: .semibold))
                    .accessibilityAddTraits(.isHeader)
                Spacer(minLength: 4)
                if showsMicToggle { micVisibilityButton }
            }
            .padding(.horizontal, 12)
            .frame(height: 28)
            content().frame(height: listHeight)
        }
        .frame(maxWidth: .infinity)
    }

    private var micVisibilityButton: some View {
        Button {
            showsMicrophones.toggle()
        } label: {
            Label(showsMicrophones ? "Hide Mic" : "Show Mic",
                  systemImage: microphoneMute.isMuted ? "mic.slash.fill" : "mic")
                .font(.system(size: 11, weight: .medium))
        }
        .buttonStyle(.bordered)
        .controlSize(.small)
        .accessibilityValue(microphoneMute.isMuted ? "Muted by SoundShelf" : "")
    }

    private var dividerColor: Color {
        palette.text.opacity(contrast == .increased ? 0.35 : 0.14)
    }
}

private struct ShelfAction: View {
    let title: String
    let icon: Image
    let isMuted: Bool
    let palette: ShelfPalette
    let action: () -> Void
    @Environment(\.isEnabled) private var isEnabled

    var body: some View {
        #if compiler(>=6.2)
        if #available(macOS 26.1, *), let tint = palette.glassTint, isEnabled, !isMuted {
            button.buttonStyle(.glass(.regular.tint(tint)))
                .buttonBorderShape(.capsule)
        } else if #available(macOS 26, *) {
            button.buttonStyle(.glass)
                .buttonBorderShape(.capsule)
        } else {
            button.buttonStyle(.bordered)
        }
        #else
        button.buttonStyle(.bordered)
        #endif
    }

    private var button: some View {
        Button(action: action) {
            HStack(spacing: 8) {
                icon.renderingMode(.template)
                    .resizable()
                    .scaledToFit()
                    .frame(width: 14, height: 14)
                    .accessibilityHidden(true)
                Text(title)
            }
            .frame(maxWidth: .infinity)
            .font(.system(size: 12, weight: .semibold))
            .foregroundStyle(isEnabled ? (isMuted ? palette.red : palette.text) : palette.secondary)
        }
        .controlSize(.large)
    }
}

struct PlayerRow: View {
    static let height: CGFloat = 82
    let source: MediaSource
    @ObservedObject var model: MediaModel
    let palette: ShelfPalette
    var masterMuted = false

    private var soundColor: Color {
        guard let muted = source.muted else { return palette.secondary }
        return muted ? palette.red : palette.accent
    }

    var body: some View {
        VStack(spacing: 4) {
            HStack(spacing: 6) {
                Button { model.command(source, action: "focus") } label: {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(source.displayName ?? source.title).font(.system(size: 13, weight: source.playing ? .semibold : .medium)).lineLimit(1)
                        Text(source.title == source.displayName ? source.subtitle : source.title).font(.caption).foregroundStyle(palette.secondary).lineLimit(1)
                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
                    .foregroundStyle(palette.text)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .help(source.nativeApp == nil ? "Open this browser tab" : "Open this app")
                .accessibilityLabel("Open \(source.title) in \(source.subtitle)")
                if source.supportsPlayback {
                    Button { model.command(source, action: source.playing ? "pause" : "play") } label: {
                        Image(systemName: source.playing ? "pause.fill" : "play.fill")
                            .font(.system(size: 13, weight: .semibold))
                            .foregroundStyle(source.playing ? palette.green : palette.text)
                            .frame(width: 32, height: 32)
                            .background(source.playing ? palette.greenBackground : palette.buttonBackground, in: Circle())
                            .contentShape(Circle())
                    }.buttonStyle(.plain).help(source.playing ? "Pause" : "Play")
                        .disabled(model.busySourceIDs.contains(source.id))
                        .accessibilityLabel("\(source.playing ? "Pause" : "Play") \(source.title)")
                }
                Button { model.command(source, action: "mute", value: source.muted == true ? 0 : 1) } label: {
                    Image(systemName: source.muted == true ? "speaker.slash.fill" : "speaker.wave.2")
                        .font(.system(size: 13)).foregroundStyle(soundColor)
                        .frame(width: 32, height: 32).contentShape(Rectangle())
                }.buttonStyle(.plain).disabled(masterMuted || source.muted == nil || model.busySourceIDs.contains(source.id))
                    .help(source.muted == true ? "Restore sound" : "Silence")
                    .accessibilityLabel("\(source.muted == true ? "Restore sound" : "Silence") \(source.title)")
            }
            .frame(height: 32)
            if source.supportsVolume {
                SourceVolumeSlider(source: source, model: model, masterMuted: masterMuted, palette: palette)
                    .id(source.browserSource?.id ?? source.id)
            } else {
                Text("Volume unavailable · mute supported")
                    .font(.caption).foregroundStyle(palette.secondary)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .frame(height: 18)
            }
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 14)
        .background(source.playing ? palette.activeBackground : Color.clear, in: RoundedRectangle(cornerRadius: 14))
    }
}

private struct SourceVolumeSlider: View {
    let source: MediaSource
    @ObservedObject var model: MediaModel
    let masterMuted: Bool
    let palette: ShelfPalette
    @ShelfState private var draft: Double?
    @ShelfState private var editing = false
    @ShelfState private var submitting = false
    private var value: Double { draft ?? source.volume ?? 0 }

    var body: some View {
        HStack(spacing: 6) {
            Slider(value: Binding(get: { value }, set: { draft = $0 }), in: 0...1,
                   onEditingChanged: { active in
                       editing = active
                       if !active { commit() }
                   })
                .controlSize(.mini)
                .tint(palette.accent)
                .accessibilityLabel("Volume for \(source.displayName ?? source.title)")
                .accessibilityValue("\(Int((value * 100).rounded())) percent")
                .help("Adjust this app or tab's selected media player. Release to apply; mute is separate.")
                .disabled(masterMuted || submitting || model.busySourceIDs.contains(source.id))
            Text("\(Int((value * 100).rounded()))%")
                .font(.caption.monospacedDigit())
                .foregroundStyle(palette.secondary)
                .frame(width: 32, alignment: .trailing)
        }
        .frame(height: 18)
        .task(id: draft) {
            // Keyboard and accessibility adjustments do not always start a drag.
            guard draft != nil else { return }
            do { try await Task.sleep(nanoseconds: 250_000_000) } catch { return }
            if !editing { commit() }
        }
        .onChange(of: masterMuted) { muted in
            if muted && !submitting { draft = nil }
        }
    }

    private func commit() {
        guard let draft, !submitting, !masterMuted else { return }
        submitting = true
        model.setVolume(source, value: draft) { _ in
            self.draft = nil
            submitting = false
        }
    }
}

struct MicrophoneRow: View {
    let source: MicrophoneSource
    @ObservedObject var model: MediaModel
    let palette: ShelfPalette
    var masterMuted = false
    private var available: Bool { source.controllable && source.state != .unknown }
    private var status: String {
        guard available else { return "Microphone status unavailable" }
        return source.state == .enabled ? "Microphone unmuted · click to mute" : "Microphone muted · click to unmute"
    }
    var body: some View {
        HStack(spacing: 6) {
            Button { model.microphoneCommand(source, focus: true) } label: {
                VStack(alignment: .leading, spacing: 2) {
                    Text(source.title).font(.system(size: 13, weight: .medium)).lineLimit(1)
                    Text(source.subtitle).font(.caption).foregroundStyle(palette.secondary).lineLimit(1)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
                .foregroundStyle(palette.text).contentShape(Rectangle())
            }.buttonStyle(.plain).help("Open \(source.title)")
                .accessibilityLabel("Open \(source.title), \(source.subtitle)")
            Button { model.microphoneCommand(source) } label: {
                Image(systemName: available && source.state == .disabled ? "mic.slash.fill" : "mic.fill")
                    .font(.system(size: 14))
                    .foregroundStyle(!available ? palette.secondary : source.state == .enabled ? palette.green : palette.red)
                    .frame(width: 32, height: 32).contentShape(Rectangle())
            }.buttonStyle(.plain)
                .disabled(masterMuted || !available || model.busyMicrophoneIDs.contains(source.id))
                .help(model.busyMicrophoneIDs.contains(source.id) ? "Updating microphone…" : status)
                .accessibilityLabel("\(source.title): \(status)")
        }
        .frame(height: 32).padding(.horizontal, 12).padding(.vertical, 14)
    }
}
