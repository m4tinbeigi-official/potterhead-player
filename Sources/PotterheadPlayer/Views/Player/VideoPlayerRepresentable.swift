import AppKit
import AVFoundation
import AVKit
import SwiftUI

final class PlayerLayerNSView: NSView, AVPictureInPictureControllerDelegate {
    let playerLayer = AVPlayerLayer()
    weak var engine: PlayerEngine?
    private var pipController: AVPictureInPictureController?
    private var possibleObs: NSKeyValueObservation?
    private var activeObs: NSKeyValueObservation?

    override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
        wantsLayer = true
        layer?.backgroundColor = NSColor.black.cgColor
        playerLayer.videoGravity = .resizeAspect
        layer?.addSublayer(playerLayer)
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override func layout() {
        super.layout()
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        playerLayer.frame = bounds
        CATransaction.commit()
    }

    func configure(player: AVPlayer, engine: PlayerEngine) {
        self.engine = engine
        if playerLayer.player !== player {
            playerLayer.player = player
        }
        if pipController == nil && AVPictureInPictureController.isPictureInPictureSupported() {
            let pip = AVPictureInPictureController(playerLayer: playerLayer)
            pip?.delegate = self
            pipController = pip
            engine.pipController = pip

            possibleObs = pip?.observe(\.isPictureInPicturePossible, options: [.initial, .new]) { [weak self] ctrl, _ in
                Task { @MainActor [weak self] in
                    self?.engine?.updatePiPState(possible: ctrl.isPictureInPicturePossible, active: ctrl.isPictureInPictureActive)
                }
            }
            activeObs = pip?.observe(\.isPictureInPictureActive, options: [.initial, .new]) { [weak self] ctrl, _ in
                Task { @MainActor [weak self] in
                    self?.engine?.updatePiPState(possible: ctrl.isPictureInPicturePossible, active: ctrl.isPictureInPictureActive)
                }
            }
        }
    }

    deinit {
        possibleObs?.invalidate()
        activeObs?.invalidate()
    }
}

struct VideoSurfaceView: NSViewRepresentable {
    let engine: PlayerEngine

    func makeNSView(context: Context) -> PlayerLayerNSView {
        let view = PlayerLayerNSView()
        view.configure(player: engine.player, engine: engine)
        return view
    }

    func updateNSView(_ nsView: PlayerLayerNSView, context: Context) {
        nsView.configure(player: engine.player, engine: engine)
    }
}

struct AirPlayPickerView: NSViewRepresentable {
    let player: AVPlayer

    func makeNSView(context: Context) -> AVRoutePickerView {
        let picker = AVRoutePickerView()
        picker.player = player
        picker.isRoutePickerButtonBordered = false
        picker.setRoutePickerButtonColor(.white, for: .normal)
        picker.setRoutePickerButtonColor(NSColor(srgbRed: 0.83, green: 0.66, blue: 0.29, alpha: 1), for: .active)
        return picker
    }

    func updateNSView(_ nsView: AVRoutePickerView, context: Context) {
        nsView.player = player
    }
}
