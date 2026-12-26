import AppKit
import PotterheadCore
import SwiftUI

struct PlayerScreen: View {
    @Environment(AppEnvironment.self) private var env
    @Environment(\.dismiss) private var dismiss
    let request: ActivePlaybackRequest

    @State private var engine: PlayerEngine?
    @State private var controlsVisible = true
    @State private var hideTask: Task<Void, Never>?
    @State private var sidePanel: SidePanel = .none
    @State private var showSubtitlesPopover = false
    @State private var showQualityPopover = false
    @FocusState private var playerFocused: Bool

    enum SidePanel {
        case none
        case xray
        case comments
    }

    var body: some View {
        ZStack {
            Color.black.ignoresSafeArea()

            if let engine {
                // Native AVPlayerLayer Surface
                VideoSurfaceView(engine: engine)
                    .ignoresSafeArea()
                    .contentShape(Rectangle())
                    .onTapGesture(count: 2) {
                        toggleWindowFullscreen()
                    }
                    .onTapGesture(count: 1) {
                        engine.togglePlayPause()
                        revealControls()
                    }

                // Dual subtitles & interactive Wizarding Glossary
                VStack {
                    Spacer()
                    SubtitleOverlayView(engine: engine, prefs: env.prefs, accent: env.accentColor)
                        .padding(.bottom, controlsVisible ? 118 : 42)
                        .animation(.easeOut(duration: 0.2), value: controlsVisible)
                }

                // Buffering / Loading / Error states
                if engine.isLoading {
                    VStack(spacing: 12) {
                        ProgressView().controlSize(.large).tint(env.accentColor)
                        Text("در حال آماده‌سازی پخش سینمایی...")
                            .font(CinemaTheme.vazir(14, weight: .medium))
                            .foregroundStyle(CinemaTheme.textPrimary)
                    }
                    .padding(24)
                    .background(RoundedRectangle(cornerRadius: 14).fill(CinemaTheme.obsidian.opacity(0.8)))
                } else if engine.isBuffering {
                    ProgressView().controlSize(.large).tint(env.accentColor)
                }

                if let err = engine.errorMessage {
                    ErrorStateView(
                        message: err,
                        retryAction: { Task { await engine.load(request: request) } },
                        secondaryLabel: "بستن پلیر",
                        secondaryAction: { closePlayer() },
                        accent: env.accentColor
                    )
                }

                // Floating Skip Recap / Intro / Next Episode pill
                VStack {
                    Spacer()
                    HStack {
                        Spacer()
                        if let skip = engine.activeSkipAction {
                            Button {
                                Task { await engine.seek(to: skip.targetSec) }
                            } label: {
                                Label(skip.label, systemImage: "forward.end.fill")
                            }
                            .buttonStyle(PrimaryGoldButtonStyle(accent: env.accentColor))
                            .shadow(color: .black.opacity(0.55), radius: 12)
                        } else if engine.shouldShowNextEpisodeCard, let next = engine.nextEpisode {
                            Button {
                                Task { await engine.load(request: .online(episodeSlug: next.slug, fallbackTitle: next.titleFa)) }
                            } label: {
                                Label("قسمت بعدی: \(next.titleFa)", systemImage: "play.fill")
                            }
                            .buttonStyle(PrimaryGoldButtonStyle(accent: env.accentColor))
                            .shadow(color: .black.opacity(0.55), radius: 12)
                        }
                    }
                    .padding(.horizontal, 34)
                    .padding(.bottom, controlsVisible ? 124 : 52)
                }

                // Top & Bottom Floating Cinema Glass Chrome
                if controlsVisible || !engine.isPlaying {
                    VStack(spacing: 0) {
                        topBar(engine)
                        Spacer()
                        bottomBar(engine)
                    }
                    .transition(.opacity)
                }

                // Sliding right/left side drawers (X-Ray / Comments)
                HStack(spacing: 0) {
                    Spacer()
                    if sidePanel == .xray && !engine.isOfflineMode {
                        XRayPanelView(
                            engine: engine,
                            prefs: env.prefs,
                            baseURL: env.api.baseURL,
                            accent: env.accentColor,
                            onClose: { sidePanel = .none }
                        )
                        .transition(.move(edge: .trailing))
                    } else if sidePanel == .comments, !engine.isOfflineMode, let epId = engine.currentEpisodeId {
                        CommunityDrawerView(
                            episodeId: epId,
                            engine: engine,
                            env: env,
                            onClose: { sidePanel = .none }
                        )
                        .transition(.move(edge: .trailing))
                    }
                }
            } else {
                LoadingView(message: "در حال راه‌اندازی پلیر...", accent: env.accentColor)
            }
        }
        .animation(.easeOut(duration: 0.2), value: controlsVisible)
        .animation(.easeOut(duration: 0.22), value: sidePanel)
        .onContinuousHover { phase in
            if case .active = phase {
                revealControls()
            }
        }
        .focusable()
        .focusEffectDisabled()
        .focused($playerFocused)
        .task {
            playerFocused = true
            let eng = PlayerEngine(env: env)
            engine = eng
            await eng.load(request: request)
            revealControls()
        }
        .onDisappear {
            hideTask?.cancel()
            engine?.cleanup()
        }
        .onKeyPress(.space) {
            engine?.togglePlayPause()
            revealControls()
            return .handled
        }
        .onKeyPress(.leftArrow) {
            engine?.skip(by: -10)
            revealControls()
            return .handled
        }
        .onKeyPress(.rightArrow) {
            engine?.skip(by: 10)
            revealControls()
            return .handled
        }
        .onKeyPress(.upArrow) {
            if let engine { engine.setVolume(engine.volume + 0.1) }
            revealControls()
            return .handled
        }
        .onKeyPress(.downArrow) {
            if let engine { engine.setVolume(engine.volume - 0.1) }
            revealControls()
            return .handled
        }
        .onKeyPress(characters: CharacterSet(charactersIn: "mM")) { _ in
            engine?.toggleMute()
            revealControls()
            return .handled
        }
        .onKeyPress(characters: CharacterSet(charactersIn: "fF")) { _ in
            toggleWindowFullscreen()
            return .handled
        }
        .onKeyPress(characters: CharacterSet(charactersIn: "sS")) { _ in
            showSubtitlesPopover.toggle()
            revealControls()
            return .handled
        }
        .onKeyPress(characters: CharacterSet(charactersIn: "xX")) { _ in
            if engine?.isOfflineMode == false {
                sidePanel = sidePanel == .xray ? .none : .xray
                revealControls()
            }
            return .handled
        }
        .onKeyPress(characters: CharacterSet(charactersIn: "cC")) { _ in
            if engine?.isOfflineMode == false {
                sidePanel = sidePanel == .comments ? .none : .comments
                revealControls()
            }
            return .handled
        }
        .onKeyPress(.escape) {
            if sidePanel != .none {
                sidePanel = .none
            } else {
                closePlayer()
            }
            return .handled
        }
    }

    private func topBar(_ engine: PlayerEngine) -> some View {
        HStack(spacing: 14) {
            Button {
                closePlayer()
            } label: {
                HStack(spacing: 6) {
                    Image(systemName: "chevron.right")
                        .font(.system(size: 14, weight: .bold))
                    Text("بازگشت")
                        .font(CinemaTheme.vazir(13, weight: .semibold))
                }
                .foregroundStyle(CinemaTheme.textPrimary)
                .padding(.horizontal, 12)
                .padding(.vertical, 7)
                .background(Capsule().fill(CinemaTheme.obsidian.opacity(0.68)))
            }
            .buttonStyle(.plain)

            VStack(alignment: .leading, spacing: 2) {
                Text(engine.currentTitleText)
                    .font(CinemaTheme.vazir(15, weight: .heavy))
                    .foregroundStyle(CinemaTheme.textPrimary)
                    .lineLimit(1)
                if !engine.currentSubtitleText.isEmpty {
                    Text(engine.currentSubtitleText)
                        .font(CinemaTheme.vazir(12))
                        .foregroundStyle(CinemaTheme.textSecondary)
                        .lineLimit(1)
                }
            }

            if engine.isOfflineMode {
                BadgePill(
                    text: "پخش آفلاین امن",
                    foreground: CinemaTheme.obsidian,
                    background: CinemaTheme.statusReady,
                    border: .clear
                )
            } else if engine.usingHevcHdr {
                BadgePill(
                    text: "HEVC HDR",
                    foreground: CinemaTheme.obsidian,
                    background: env.accentColor,
                    border: .clear
                )
            }

            Spacer()

            if !engine.isOfflineMode {
                Button {
                    sidePanel = sidePanel == .xray ? .none : .xray
                } label: {
                    Label("X-Ray", systemImage: "sparkles")
                        .font(CinemaTheme.vazir(12, weight: .semibold))
                        .foregroundStyle(sidePanel == .xray ? CinemaTheme.obsidian : CinemaTheme.textPrimary)
                        .padding(.horizontal, 11)
                        .padding(.vertical, 6)
                        .background(Capsule().fill(sidePanel == .xray ? env.accentColor : CinemaTheme.obsidian.opacity(0.68)))
                }
                .buttonStyle(.plain)

                Button {
                    sidePanel = sidePanel == .comments ? .none : .comments
                } label: {
                    Label("دیدگاه‌ها", systemImage: "bubble.left.and.text.bubble.right")
                        .font(CinemaTheme.vazir(12, weight: .semibold))
                        .foregroundStyle(sidePanel == .comments ? CinemaTheme.obsidian : CinemaTheme.textPrimary)
                        .padding(.horizontal, 11)
                        .padding(.vertical, 6)
                        .background(Capsule().fill(sidePanel == .comments ? env.accentColor : CinemaTheme.obsidian.opacity(0.68)))
                }
                .buttonStyle(.plain)
            }
        }
        .padding(.horizontal, 26)
        .padding(.top, 28)
        .padding(.bottom, 22)
        .background(
            LinearGradient(
                colors: [Color.black.opacity(0.84), Color.black.opacity(0.35), .clear],
                startPoint: .top,
                endPoint: .bottom
            )
        )
    }

    private func bottomBar(_ engine: PlayerEngine) -> some View {
        VStack(spacing: 12) {
            TimelineScrubberView(
                currentTime: engine.currentTime,
                duration: engine.duration,
                bufferedEnd: engine.bufferedEnd,
                markers: engine.activeMarkers,
                commentMarkers: engine.timelineMarkers,
                accent: env.accentColor,
                spriteProvider: { sec in engine.spritePreview(at: sec) },
                onSeek: { sec in
                    Task { await engine.seek(to: sec) }
                    revealControls()
                }
            )

            HStack(spacing: 16) {
                // Playback Transport
                Button {
                    engine.skip(by: -10)
                    revealControls()
                } label: {
                    Image(systemName: "gobackward.10")
                        .font(.system(size: 18, weight: .semibold))
                        .foregroundStyle(CinemaTheme.textPrimary)
                }
                .buttonStyle(.plain)

                Button {
                    engine.togglePlayPause()
                    revealControls()
                } label: {
                    Image(systemName: engine.isPlaying ? "pause.fill" : "play.fill")
                        .font(.system(size: 22, weight: .bold))
                        .foregroundStyle(CinemaTheme.obsidian)
                        .frame(width: 44, height: 44)
                        .background(Circle().fill(env.accentColor))
                }
                .buttonStyle(.plain)

                Button {
                    engine.skip(by: 10)
                    revealControls()
                } label: {
                    Image(systemName: "goforward.10")
                        .font(.system(size: 18, weight: .semibold))
                        .foregroundStyle(CinemaTheme.textPrimary)
                }
                .buttonStyle(.plain)

                // Time readout
                Text("\(Formatters.formatTime(engine.currentTime)) / \(Formatters.formatTime(engine.duration))")
                    .font(.system(size: 12.5, weight: .medium, design: .monospaced))
                    .foregroundStyle(CinemaTheme.textPrimary.opacity(0.92))
                    .environment(\.layoutDirection, .leftToRight)

                Spacer()

                // Volume
                HStack(spacing: 6) {
                    Button {
                        engine.toggleMute()
                    } label: {
                        Image(systemName: engine.isMuted || engine.volume == 0 ? "speaker.slash.fill" : "speaker.wave.2.fill")
                            .font(.system(size: 15))
                            .foregroundStyle(CinemaTheme.textPrimary)
                    }
                    .buttonStyle(.plain)

                    Slider(value: Binding(
                        get: { Double(engine.isMuted ? 0 : engine.volume) },
                        set: { engine.setVolume(Float($0)) }
                    ), in: 0...1)
                    .frame(width: 78)
                    .tint(env.accentColor)
                }

                // Subtitles Popover
                Button {
                    showSubtitlesPopover.toggle()
                } label: {
                    Image(systemName: env.prefs.subtitlesEnabledFa || env.prefs.subtitlesEnabledEn ? "captions.bubble.fill" : "captions.bubble")
                        .font(.system(size: 17))
                        .foregroundStyle(env.prefs.subtitlesEnabledFa || env.prefs.subtitlesEnabledEn ? env.accentColor : CinemaTheme.textPrimary)
                }
                .buttonStyle(.plain)
                .popover(isPresented: $showSubtitlesPopover, arrowEdge: .top) {
                    subtitlesPopover(engine)
                }

                // Quality, Audio & Speed Popover
                Button {
                    showQualityPopover.toggle()
                } label: {
                    Image(systemName: "gearshape.fill")
                        .font(.system(size: 16))
                        .foregroundStyle(CinemaTheme.textPrimary)
                }
                .buttonStyle(.plain)
                .popover(isPresented: $showQualityPopover, arrowEdge: .top) {
                    qualityPopover(engine)
                }

                // AirPlay Route Picker
                AirPlayPickerView(player: engine.player)
                    .frame(width: 24, height: 24)
                    .help("پخش با AirPlay")

                // PiP
                if engine.isPipPossible || engine.isPipActive {
                    Button {
                        engine.togglePiP()
                    } label: {
                        Image(systemName: engine.isPipActive ? "pip.exit" : "pip.enter")
                            .font(.system(size: 16))
                            .foregroundStyle(CinemaTheme.textPrimary)
                    }
                    .buttonStyle(.plain)
                    .help("تصویر در تصویر (PiP)")
                }

                // Fullscreen toggle
                Button {
                    toggleWindowFullscreen()
                } label: {
                    Image(systemName: "arrow.up.left.and.arrow.down.right")
                        .font(.system(size: 15, weight: .semibold))
                        .foregroundStyle(CinemaTheme.textPrimary)
                }
                .buttonStyle(.plain)
                .help("تمام‌صفحه")
            }
        }
        .padding(.horizontal, 28)
        .padding(.top, 26)
        .padding(.bottom, 22)
        .background(
            LinearGradient(
                colors: [.clear, Color.black.opacity(0.62), Color.black.opacity(0.90)],
                startPoint: .top,
                endPoint: .bottom
            )
        )
    }

    private func subtitlesPopover(_ engine: PlayerEngine) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("تنظیمات زیرنویس دوزبانه")
                .font(CinemaTheme.vazir(13.5, weight: .bold))

            Toggle("نمایش زیرنویس فارسی", isOn: Binding(
                get: { env.prefs.subtitlesEnabledFa },
                set: { env.prefs.subtitlesEnabledFa = $0 }
            ))
            Toggle("نمایش زیرنویس انگلیسی (واژه‌نامه تعاملی)", isOn: Binding(
                get: { env.prefs.subtitlesEnabledEn },
                set: { env.prefs.subtitlesEnabledEn = $0 }
            ))

            if !engine.subtitleTracks.isEmpty {
                let faTracks = engine.subtitleTracks.filter { $0.lang == "fa" || $0.lang == "bilingual" }
                if !faTracks.isEmpty {
                    Picker("ترک فارسی:", selection: Binding(
                        get: { engine.selectedFaSubId ?? "" },
                        set: { engine.selectedFaSubId = $0.isEmpty ? nil : $0 }
                    )) {
                        ForEach(faTracks) { t in Text(t.labelFa).tag(t.id) }
                    }
                }
                let enTracks = engine.subtitleTracks.filter { $0.lang == "en" }
                if !enTracks.isEmpty {
                    Picker("ترک انگلیسی:", selection: Binding(
                        get: { engine.selectedEnSubId ?? "" },
                        set: { engine.selectedEnSubId = $0.isEmpty ? nil : $0 }
                    )) {
                        ForEach(enTracks) { t in Text(t.labelFa).tag(t.id) }
                    }
                }
            }

            Divider()

            HStack {
                Text("اندازه فونت: \(PhoneUtils.toPersianDigits("\(Int(env.prefs.subtitleFontSize))"))")
                Slider(value: Binding(
                    get: { env.prefs.subtitleFontSize },
                    set: { env.prefs.subtitleFontSize = $0 }
                ), in: 16...38, step: 1)
            }
            HStack {
                Text("هماهنگی (ثانیه): \(String(format: "%+.1f", env.prefs.subtitleDelaySec))")
                Slider(value: Binding(
                    get: { env.prefs.subtitleDelaySec },
                    set: { env.prefs.subtitleDelaySec = $0 }
                ), in: -5...5, step: 0.2)
            }
        }
        .font(CinemaTheme.vazir(12))
        .padding(16)
        .frame(width: 310)
        .environment(\.layoutDirection, .rightToLeft)
    }

    private func qualityPopover(_ engine: PlayerEngine) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("کیفیت و سرعت پخش")
                .font(CinemaTheme.vazir(13.5, weight: .bold))

            if !engine.qualityChoices.isEmpty {
                VStack(alignment: .leading, spacing: 6) {
                    Text("کیفیت تصویر")
                        .font(CinemaTheme.vazir(11.5, weight: .semibold))
                        .foregroundStyle(CinemaTheme.textSecondary)
                    ForEach(engine.qualityChoices) { choice in
                        Button {
                            Task {
                                await engine.selectQuality(choice)
                                showQualityPopover = false
                            }
                        } label: {
                            HStack {
                                Text(choice.label)
                                Spacer()
                                if engine.selectedQualityId == choice.id {
                                    Image(systemName: "checkmark").foregroundStyle(env.accentColor)
                                }
                            }
                            .padding(.vertical, 3)
                        }
                        .buttonStyle(.plain)
                    }
                }
            }

            if engine.audioChoices.count > 1 {
                Divider()
                VStack(alignment: .leading, spacing: 6) {
                    Text("زبان صدا")
                        .font(CinemaTheme.vazir(11.5, weight: .semibold))
                        .foregroundStyle(CinemaTheme.textSecondary)
                    ForEach(engine.audioChoices) { audio in
                        Button {
                            engine.selectAudio(audio)
                            showQualityPopover = false
                        } label: {
                            HStack {
                                Text(audio.label)
                                Spacer()
                                if engine.selectedAudioId == audio.id {
                                    Image(systemName: "checkmark").foregroundStyle(env.accentColor)
                                }
                            }
                            .padding(.vertical, 3)
                        }
                        .buttonStyle(.plain)
                    }
                }
            }

            Divider()
            VStack(alignment: .leading, spacing: 6) {
                Text("سرعت پخش")
                    .font(CinemaTheme.vazir(11.5, weight: .semibold))
                    .foregroundStyle(CinemaTheme.textSecondary)
                HStack(spacing: 6) {
                    ForEach([Float(0.75), 1.0, 1.25, 1.5, 2.0], id: \.self) { rate in
                        let active = abs(engine.playbackRate - rate) < 0.01
                        Button {
                            engine.setRate(rate)
                        } label: {
                            Text("\(String(format: rate == floor(rate) ? "%.0f" : "%.2g", rate))×")
                                .font(.system(size: 11.5, weight: .bold))
                                .foregroundStyle(active ? CinemaTheme.obsidian : CinemaTheme.textPrimary)
                                .padding(.horizontal, 8)
                                .padding(.vertical, 4)
                                .background(Capsule().fill(active ? env.accentColor : CinemaTheme.surface))
                        }
                        .buttonStyle(.plain)
                    }
                }
            }
        }
        .font(CinemaTheme.vazir(12))
        .padding(16)
        .frame(width: 260)
        .environment(\.layoutDirection, .rightToLeft)
    }

    private func revealControls() {
        controlsVisible = true
        hideTask?.cancel()
        hideTask = Task { @MainActor in
            try? await Task.sleep(for: .seconds(3.2))
            if Task.isCancelled { return }
            if engine?.isPlaying == true && !showSubtitlesPopover && !showQualityPopover {
                controlsVisible = false
            }
        }
    }

    private func closePlayer() {
        engine?.cleanup()
        dismiss()
        env.activePlayback = nil
    }

    private func toggleWindowFullscreen() {
        NSApp.keyWindow?.toggleFullScreen(nil)
    }
}
