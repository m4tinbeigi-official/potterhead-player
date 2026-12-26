import AppKit
import AVFoundation
import AVKit
import CoreGraphics
import MediaPlayer
import Observation
import PotterheadCore
import VideoToolbox

struct QualityChoice: Identifiable, Equatable {
    let id: String
    let label: String
    let maxBitrate: Double // 0 = auto
    let isHdr: Bool
}

struct AudioTrackChoice: Identifiable, Equatable {
    let id: String
    let label: String
    let option: AVMediaSelectionOption
}

struct UnifiedSubtitleTrack: Identifiable, Equatable {
    let id: String
    let lang: String
    let labelFa: String
    let offsetMs: Int
    let isDefault: Bool
    let onlineURL: URL?
    let offlineAsset: OfflineSubtitleAsset?
}

@MainActor
@Observable
final class PlayerEngine {
    let player = AVPlayer()

    private(set) var isLoading = true
    private(set) var errorMessage: String?
    private(set) var isOfflineMode = false
    private(set) var isPlaying = false
    private(set) var isBuffering = false
    private(set) var currentTime: Double = 0
    private(set) var duration: Double = 0
    private(set) var bufferedEnd: Double = 0
    private(set) var volume: Float = 1.0
    private(set) var isMuted = false
    private(set) var playbackRate: Float = 1.0

    private(set) var watchData: WatchResponse?
    private(set) var offlineItem: OfflineMediaItem?
    private(set) var currentTitleText = ""
    private(set) var currentSubtitleText = ""
    private(set) var currentEpisodeId: String?
    private(set) var currentEpisodeSlug: String?
    private(set) var activeMarkers: EpisodeMarkers?
    private(set) var nextEpisode: EpisodeItem?
    private(set) var prevEpisode: EpisodeItem?

    private(set) var qualityChoices: [QualityChoice] = []
    private(set) var selectedQualityId = "auto-compat"
    private(set) var usingHevcHdr = false
    private(set) var audioChoices: [AudioTrackChoice] = []
    private(set) var selectedAudioId: String?

    private(set) var subtitleTracks: [UnifiedSubtitleTrack] = []
    var selectedFaSubId: String? {
        didSet { Task { await reloadSelectedSubtitles() } }
    }
    var selectedEnSubId: String? {
        didSet { Task { await reloadSelectedSubtitles() } }
    }
    private(set) var faCues: [VTTCue] = []
    private(set) var enCues: [VTTCue] = []
    private(set) var glossaryEntry: GlossaryEntry?
    private(set) var isLookingUpGlossary = false

    private(set) var spriteCues: [SpriteCue] = []
    private var spriteCGImage: CGImage?
    private var spriteThumbCache: [Int: NSImage] = [:]

    private(set) var timelineMarkers: [TimelineCommentMarker] = []
    private(set) var ratingSummary: RatingSummary = RatingSummary()

    var pipController: AVPictureInPictureController?
    private(set) var isPipPossible = false
    private(set) var isPipActive = false

    private var timeObserver: Any?
    private var statusObservation: NSKeyValueObservation?
    private var bufferObservation: NSKeyValueObservation?
    private var endObserver: NSObjectProtocol?
    private var lastSyncedSec: Double = -10
    private var autoSkippedIntro = false

    private let env: AppEnvironment

    init(env: AppEnvironment) {
        self.env = env
        self.playbackRate = Float(env.prefs.defaultPlaybackRate)
        player.allowsExternalPlayback = true
        player.appliesMediaSelectionCriteriaAutomatically = false
        setupObservers()
        setupRemoteCommands()
    }

    func cleanup() {
        Task { await persistProgressNow(flushServer: true) }
        if let obs = timeObserver {
            player.removeTimeObserver(obs)
            timeObserver = nil
        }
        statusObservation?.invalidate()
        bufferObservation?.invalidate()
        if let endObserver {
            NotificationCenter.default.removeObserver(endObserver)
            self.endObserver = nil
        }
        player.pause()
        player.replaceCurrentItem(with: nil)
        clearRemoteCommands()
        MPNowPlayingInfoCenter.default().nowPlayingInfo = nil
    }

    // MARK: - Loading

    func load(request: ActivePlaybackRequest) async {
        isLoading = true
        errorMessage = nil
        autoSkippedIntro = false
        spriteCues = []
        spriteCGImage = nil
        spriteThumbCache = [:]
        glossaryEntry = nil

        switch request {
        case .offline(let item):
            await loadOffline(item)
        case .online(let slug, let fallback):
            currentTitleText = fallback
            // Prefer encrypted offline copy automatically if already downloaded & no network needed?
            // Still try API metadata for X-Ray/comments only when online; if explicitly online request, stream from server.
            await loadOnline(slug: slug)
        }
    }

    private func loadOffline(_ item: OfflineMediaItem) async {
        isOfflineMode = true
        offlineItem = item
        watchData = nil
        currentTitleText = item.titleFa
        currentSubtitleText = "\(item.codeLabel) · \(item.episodeTitleFa)"
        currentEpisodeId = item.episodeId
        currentEpisodeSlug = item.episodeSlug
        activeMarkers = item.markers
        nextEpisode = nil
        prevEpisode = nil
        duration = item.durationSec
        usingHevcHdr = false
        qualityChoices = [QualityChoice(id: "offline", label: "آفلاین (\(item.quality))", maxBitrate: 0, isHdr: false)]
        selectedQualityId = "offline"

        subtitleTracks = item.subtitles.map { sub in
            UnifiedSubtitleTrack(
                id: sub.id,
                lang: sub.lang,
                labelFa: sub.labelFa,
                offsetMs: sub.offsetMs,
                isDefault: sub.isDefault,
                onlineURL: nil,
                offlineAsset: sub
            )
        }
        selectDefaultSubtitleTracks()

        do {
            let localURL = try await env.vault.playbackURL(for: item)
            let resumeAt = max(
                item.lastPositionSec,
                await env.syncQueue.localPosition(for: item.episodeId)?.positionSec ?? 0
            )
            await attachItem(url: localURL, startAt: resumeAt)
            await reloadSelectedSubtitles()
            isLoading = false
            updateNowPlaying()
        } catch {
            errorMessage = error.localizedDescription
            isLoading = false
        }
    }

    private func loadOnline(slug: String) async {
        isOfflineMode = false
        offlineItem = nil

        do {
            let watch = try await env.api.fetchEpisodeWatch(slug: slug)
            watchData = watch
            currentTitleText = watch.title.titleFa
            currentSubtitleText = "\(watch.episode.codeLabel) · \(watch.episode.titleFa)"
            currentEpisodeId = watch.episode.id
            currentEpisodeSlug = watch.episode.slug
            activeMarkers = watch.episode.markers
            nextEpisode = watch.nextEpisode
            prevEpisode = watch.prevEpisode
            ratingSummary = watch.episode.ratingSummary ?? RatingSummary()
            duration = watch.stream?.probeSummary?.durationSec ?? watch.episode.runtimeSec ?? 0

            guard let stream = watch.stream else {
                errorMessage = "فایل ویدیویی این قسمت هنوز آماده پخش نیست."
                isLoading = false
                return
            }

            // Build quality choices
            var qList: [QualityChoice] = [
                QualityChoice(id: "auto-compat", label: "خودکار (H.264)", maxBitrate: 0, isHdr: false)
            ]
            let supportsHevc = VTIsHardwareDecodeSupported(kCMVideoCodecType_HEVC)
            let hevcURL = env.api.resolveURL(stream.hevcHdrUrl)
            if supportsHevc && hevcURL != nil {
                qList.append(QualityChoice(id: "auto-hevc", label: "خودکار (HEVC HDR)", maxBitrate: 0, isHdr: true))
            }
            for r in (stream.renditions ?? []) {
                let isHdr = (r.dynamicRange ?? "SDR") != "SDR"
                if isHdr && !supportsHevc { continue }
                let bps = Double((r.bitrateKbps ?? 0) * 1000)
                qList.append(QualityChoice(id: r.id, label: r.label, maxBitrate: bps, isHdr: isHdr))
            }
            qualityChoices = qList

            let preferHevc = env.prefs.preferHdr && supportsHevc && hevcURL != nil
            usingHevcHdr = preferHevc
            selectedQualityId = preferHevc ? "auto-hevc" : "auto-compat"

            guard let chosenURL = (preferHevc ? hevcURL : nil) ?? env.api.resolveURL(stream.compatUrl) else {
                errorMessage = "آدرس استریم نامعتبر است."
                isLoading = false
                return
            }

            // Unified subtitles
            subtitleTracks = (watch.subtitles ?? []).map { s in
                UnifiedSubtitleTrack(
                    id: s.id,
                    lang: s.lang,
                    labelFa: s.labelFa,
                    offsetMs: s.offsetMs ?? 0,
                    isDefault: s.isDefault ?? false,
                    onlineURL: env.api.resolveURL(s.url),
                    offlineAsset: nil
                )
            }
            selectDefaultSubtitleTracks()

            // Determine best resume point between server and offline queue
            let serverPos = watch.progress?.positionSec ?? 0
            let queuedPos = await env.syncQueue.localPosition(for: watch.episode.id)?.positionSec ?? 0
            let startAt = watch.progress?.completed == true ? 0 : max(serverPos, queuedPos)

            await attachItem(url: chosenURL, startAt: startAt)
            isLoading = false
            updateNowPlaying()

            // Load auxiliary data concurrently
            Task { await reloadSelectedSubtitles() }
            Task { await loadSprites(stream: stream) }
            Task { await loadTimelineCommentMarkers(episodeId: watch.episode.id) }
        } catch {
            // If offline and episode exists in vault, offer seamless fallback
            if let fallbackOffline = env.vault.item(forEpisodeSlug: slug) {
                await loadOffline(fallbackOffline)
                return
            }
            errorMessage = error.localizedDescription
            isLoading = false
        }
    }

    private func attachItem(url: URL, startAt: Double, autoPlay: Bool = true) async {
        let asset = AVURLAsset(url: url, options: [
            "AVURLAssetHTTPHeaderFieldsKey": ["User-Agent": "PotterheadPlayer-macOS/1.0"]
        ])
        let item = AVPlayerItem(asset: asset)
        player.replaceCurrentItem(with: item)

        statusObservation?.invalidate()
        statusObservation = item.observe(\.status, options: [.new]) { [weak self] playerItem, _ in
            Task { @MainActor [weak self] in
                guard let self else { return }
                switch playerItem.status {
                case .readyToPlay:
                    let itemDur = playerItem.duration.seconds
                    if itemDur.isFinite && itemDur > 0 {
                        self.duration = itemDur
                    }
                    self.loadAudioTracks(from: playerItem)
                    self.isBuffering = false
                    self.updateNowPlaying()
                case .failed:
                    self.errorMessage = playerItem.error?.localizedDescription ?? "خطا در پخش ویدیو."
                    self.isPlaying = false
                default:
                    break
                }
            }
        }

        bufferObservation?.invalidate()
        bufferObservation = item.observe(\.loadedTimeRanges, options: [.new]) { [weak self] playerItem, _ in
            Task { @MainActor [weak self] in
                guard let self, let range = playerItem.loadedTimeRanges.first?.timeRangeValue else { return }
                let end = range.start.seconds + range.duration.seconds
                if end.isFinite {
                    self.bufferedEnd = end
                }
            }
        }

        if let endObserver {
            NotificationCenter.default.removeObserver(endObserver)
        }
        endObserver = NotificationCenter.default.addObserver(
            forName: .AVPlayerItemDidPlayToEndTime,
            object: item,
            queue: .main
        ) { [weak self] _ in
            Task { @MainActor [weak self] in
                guard let self else { return }
                self.isPlaying = false
                await self.persistProgressNow(flushServer: true)
                if self.env.prefs.autoPlayNext, let next = self.nextEpisode {
                    await self.load(request: .online(episodeSlug: next.slug, fallbackTitle: next.titleFa))
                }
            }
        }

        if startAt > 5 {
            await seek(to: startAt)
        }
        if autoPlay {
            play()
        }
    }

    // MARK: - Playback Controls

    func play() {
        player.play()
        player.rate = playbackRate
        isPlaying = true
        updateNowPlaying()
    }

    func pause() {
        player.pause()
        isPlaying = false
        updateNowPlaying()
        Task { await persistProgressNow(flushServer: true) }
    }

    func togglePlayPause() {
        if isPlaying { pause() } else { play() }
    }

    func seek(to seconds: Double) async {
        let maxDur = duration > 0 ? duration : Double.greatestFiniteMagnitude
        let clamped = max(0, min(seconds, maxDur))
        let cm = CMTime(seconds: clamped, preferredTimescale: 600)
        await player.seek(to: cm, toleranceBefore: .zero, toleranceAfter: .zero)
        currentTime = clamped
        updateNowPlaying()
    }

    func skip(by delta: Double) {
        Task { await seek(to: currentTime + delta) }
    }

    func setVolume(_ value: Float) {
        let clamped = max(0, min(1, value))
        volume = clamped
        player.volume = isMuted ? 0 : clamped
    }

    func toggleMute() {
        isMuted.toggle()
        player.volume = isMuted ? 0 : volume
    }

    func setRate(_ rate: Float) {
        playbackRate = rate
        env.prefs.defaultPlaybackRate = Double(rate)
        if isPlaying {
            player.rate = rate
        }
        updateNowPlaying()
    }

    func selectQuality(_ choice: QualityChoice) async {
        selectedQualityId = choice.id
        guard let stream = watchData?.stream else { return }
        let savedTime = currentTime
        let wasPlaying = isPlaying

        if choice.isHdr != usingHevcHdr {
            let targetRaw = choice.isHdr ? stream.hevcHdrUrl : stream.compatUrl
            if let url = env.api.resolveURL(targetRaw) {
                usingHevcHdr = choice.isHdr
                await attachItem(url: url, startAt: savedTime, autoPlay: wasPlaying)
            }
        }
        player.currentItem?.preferredPeakBitRate = choice.maxBitrate
    }

    func selectAudio(_ track: AudioTrackChoice) {
        guard let item = player.currentItem else { return }
        Task { @MainActor in
            guard let group = try? await item.asset.loadMediaSelectionGroup(for: .audible) else { return }
            item.select(track.option, in: group)
            selectedAudioId = track.id
        }
    }

    func togglePiP() {
        guard let pipController else { return }
        if pipController.isPictureInPictureActive {
            pipController.stopPictureInPicture()
        } else if pipController.isPictureInPicturePossible {
            pipController.startPictureInPicture()
        }
    }

    func updatePiPState(possible: Bool, active: Bool) {
        isPipPossible = possible
        isPipActive = active
    }

    // MARK: - Subtitles & Glossary

    private func selectDefaultSubtitleTracks() {
        let faList = subtitleTracks.filter { $0.lang == "fa" || $0.lang == "bilingual" }
        let enList = subtitleTracks.filter { $0.lang == "en" }
        selectedFaSubId = faList.first(where: { $0.isDefault })?.id ?? faList.first?.id
        selectedEnSubId = enList.first?.id
    }

    func reloadSelectedSubtitles() async {
        if let faId = selectedFaSubId, let track = subtitleTracks.first(where: { $0.id == faId }) {
            faCues = await loadCues(for: track)
        } else {
            faCues = []
        }

        if let enId = selectedEnSubId, let track = subtitleTracks.first(where: { $0.id == enId }) {
            enCues = await loadCues(for: track)
        } else {
            enCues = []
        }
    }

    private func loadCues(for track: UnifiedSubtitleTrack) async -> [VTTCue] {
        if let offlineAsset = track.offlineAsset,
           let text = env.vault.loadSubtitleText(offlineAsset) {
            return VTTParser.parseCues(from: text)
        }
        if let url = track.onlineURL,
           let data = try? await env.api.fetchRawData(from: url),
           let text = String(data: data, encoding: .utf8) {
            return VTTParser.parseCues(from: text)
        }
        return []
    }

    func activeFaSubtitleText() -> String {
        guard env.prefs.subtitlesEnabledFa else { return "" }
        let offset = Double(subtitleTracks.first(where: { $0.id == selectedFaSubId })?.offsetMs ?? 0) / 1000.0
        return VTTParser.activeCueText(in: faCues, at: currentTime + env.prefs.subtitleDelaySec - offset)
    }

    func activeEnSubtitleText() -> String {
        guard env.prefs.subtitlesEnabledEn else { return "" }
        let offset = Double(subtitleTracks.first(where: { $0.id == selectedEnSubId })?.offsetMs ?? 0) / 1000.0
        return VTTParser.activeCueText(in: enCues, at: currentTime + env.prefs.subtitleDelaySec - offset)
    }

    func lookupWord(_ raw: String) async {
        let cleaned = raw.lowercased().filter { ($0 >= "a" && $0 <= "z") || $0 == "'" }
        guard !cleaned.isEmpty else { return }
        isLookingUpGlossary = true
        defer { isLookingUpGlossary = false }
        do {
            let res = try await env.api.lookupGlossary(word: cleaned)
            glossaryEntry = res.entry
        } catch {
            glossaryEntry = GlossaryEntry(word: cleaned, found: false, fa: "", note: "اتصال به واژه‌نامه برقرار نشد.")
        }
    }

    func dismissGlossary() {
        glossaryEntry = nil
    }

    // MARK: - Sprites

    private func loadSprites(stream: StreamPayload) async {
        guard let vttURL = env.api.resolveURL(stream.spriteVttUrl),
              let imgURL = env.api.resolveURL(stream.spriteImageUrl) else { return }
        do {
            async let vttData = env.api.fetchRawData(from: vttURL)
            async let imgData = env.api.fetchRawData(from: imgURL)
            let (rawVtt, rawImg) = try await (vttData, imgData)
            if let text = String(data: rawVtt, encoding: .utf8) {
                spriteCues = VTTParser.parseSprites(from: text)
            }
            if let nsImg = NSImage(data: rawImg) {
                var rect = CGRect(origin: .zero, size: nsImg.size)
                spriteCGImage = nsImg.cgImage(forProposedRect: &rect, context: nil, hints: nil)
            }
        } catch {
            // Optional progressive enhancement
        }
    }

    func spritePreview(at seconds: Double) -> NSImage? {
        guard let cg = spriteCGImage, let cue = VTTParser.findSprite(in: spriteCues, at: seconds) else {
            return nil
        }
        let cacheKey = Int(cue.startSec * 10)
        if let cached = spriteThumbCache[cacheKey] { return cached }
        let cropRect = CGRect(x: cue.x, y: cue.y, width: cue.width, height: cue.height)
        guard let cropped = cg.cropping(to: cropRect) else { return nil }
        let image = NSImage(cgImage: cropped, size: NSSize(width: cue.width, height: cue.height))
        spriteThumbCache[cacheKey] = image
        return image
    }

    // MARK: - Markers & X-Ray

    var activeSkipAction: (label: String, targetSec: Double)? {
        guard let m = activeMarkers else { return nil }
        if let rs = m.recapStart, let re = m.recapEnd, currentTime >= rs && currentTime < re - 1 {
            return ("رد کردن خلاصه", re)
        }
        if let isStart = m.introStart, let isEnd = m.introEnd, currentTime >= isStart && currentTime < isEnd - 1 {
            return ("رد کردن تیتراژ", isEnd)
        }
        return nil
    }

    var shouldShowNextEpisodeCard: Bool {
        guard nextEpisode != nil else { return false }
        if let cs = activeMarkers?.creditsStart, currentTime >= cs {
            return true
        }
        if duration > 60 && currentTime >= duration - 25 {
            return true
        }
        return false
    }

    var activeXRayEntries: [XRayEntryItem] {
        guard let list = watchData?.xRayEntries else { return [] }
        return list.filter { entry in
            currentTime >= entry.startSec && currentTime <= entry.endSec
        }
    }

    // MARK: - Community markers & Progress

    func loadTimelineCommentMarkers(episodeId: String) async {
        do {
            let res = try await env.api.fetchComments(episodeId: episodeId, sort: "timestamp")
            timelineMarkers = res.timelineMarkers ?? []
        } catch {
            // non-fatal
        }
    }

    func updateRatingSummary(_ summary: RatingSummary) {
        ratingSummary = summary
    }

    func persistProgressNow(flushServer: Bool) async {
        guard let epId = currentEpisodeId, let slug = currentEpisodeSlug, currentTime > 2 else { return }
        if isOfflineMode {
            env.vault.updateLastPosition(episodeId: epId, positionSec: currentTime)
        }
        await env.syncQueue.record(episodeId: epId, episodeSlug: slug, positionSec: currentTime, durationSec: duration)
        if flushServer {
            await env.syncQueue.flush()
            await env.catalog.refreshUserSync()
        }
    }

    // MARK: - Internal Observers

    private func loadAudioTracks(from item: AVPlayerItem) {
        Task { @MainActor [weak self] in
            guard let self else { return }
            guard let group = try? await item.asset.loadMediaSelectionGroup(for: .audible) else {
                self.audioChoices = []
                self.selectedAudioId = nil
                return
            }
            var list: [AudioTrackChoice] = []
            for (idx, opt) in group.options.enumerated() {
                let name = opt.displayName
                let id = "\(idx)-\(opt.extendedLanguageTag ?? "")-\(name)"
                list.append(AudioTrackChoice(id: id, label: name.isEmpty ? "صدای \(idx + 1)" : name, option: opt))
            }
            self.audioChoices = list
            if let selected = item.currentMediaSelection.selectedMediaOption(in: group),
               let match = list.first(where: { $0.option == selected }) {
                self.selectedAudioId = match.id
            } else {
                self.selectedAudioId = list.first?.id
            }
        }
    }

    private func setupObservers() {
        let interval = CMTime(seconds: 0.25, preferredTimescale: 600)
        timeObserver = player.addPeriodicTimeObserver(forInterval: interval, queue: .main) { [weak self] time in
            Task { @MainActor [weak self] in
                guard let self else { return }
                let sec = time.seconds
                guard sec.isFinite else { return }
                self.currentTime = sec
                self.isPlaying = self.player.timeControlStatus == .playing
                self.isBuffering = self.player.timeControlStatus == .waitingToPlayAtSpecifiedRate

                // Auto-skip intro when enabled
                if self.env.prefs.autoSkipIntro,
                   !self.autoSkippedIntro,
                   let isStart = self.activeMarkers?.introStart,
                   let isEnd = self.activeMarkers?.introEnd,
                   sec >= isStart && sec < isEnd - 2 {
                    self.autoSkippedIntro = true
                    await self.seek(to: isEnd)
                }

                // Periodic progress sync every 6 seconds
                if abs(sec - self.lastSyncedSec) >= 6 {
                    self.lastSyncedSec = sec
                    await self.persistProgressNow(flushServer: false)
                }
            }
        }
    }

    private func setupRemoteCommands() {
        let cc = MPRemoteCommandCenter.shared()
        cc.playCommand.addTarget { [weak self] _ in
            Task { @MainActor in self?.play() }
            return .success
        }
        cc.pauseCommand.addTarget { [weak self] _ in
            Task { @MainActor in self?.pause() }
            return .success
        }
        cc.togglePlayPauseCommand.addTarget { [weak self] _ in
            Task { @MainActor in self?.togglePlayPause() }
            return .success
        }
        cc.skipForwardCommand.preferredIntervals = [10]
        cc.skipForwardCommand.addTarget { [weak self] _ in
            Task { @MainActor in self?.skip(by: 10) }
            return .success
        }
        cc.skipBackwardCommand.preferredIntervals = [10]
        cc.skipBackwardCommand.addTarget { [weak self] _ in
            Task { @MainActor in self?.skip(by: -10) }
            return .success
        }
        cc.changePlaybackPositionCommand.addTarget { [weak self] event in
            guard let pos = event as? MPChangePlaybackPositionCommandEvent else { return .commandFailed }
            Task { @MainActor in await self?.seek(to: pos.positionTime) }
            return .success
        }
    }

    private func clearRemoteCommands() {
        let cc = MPRemoteCommandCenter.shared()
        cc.playCommand.removeTarget(nil)
        cc.pauseCommand.removeTarget(nil)
        cc.togglePlayPauseCommand.removeTarget(nil)
        cc.skipForwardCommand.removeTarget(nil)
        cc.skipBackwardCommand.removeTarget(nil)
        cc.changePlaybackPositionCommand.removeTarget(nil)
    }

    private func updateNowPlaying() {
        var info: [String: Any] = [
            MPMediaItemPropertyTitle: currentSubtitleText.isEmpty ? currentTitleText : currentSubtitleText,
            MPMediaItemPropertyArtist: currentTitleText,
            MPNowPlayingInfoPropertyElapsedPlaybackTime: currentTime,
            MPNowPlayingInfoPropertyPlaybackRate: isPlaying ? playbackRate : 0.0,
        ]
        if duration > 0 {
            info[MPMediaItemPropertyPlaybackDuration] = duration
        }
        MPNowPlayingInfoCenter.default().nowPlayingInfo = info
    }
}
