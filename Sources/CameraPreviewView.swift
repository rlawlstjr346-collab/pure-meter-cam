import SwiftUI
import AVFoundation
import AVKit
import UIKit

final class PreviewUIView: UIView {
    override class var layerClass: AnyClass { AVCaptureVideoPreviewLayer.self }

    var videoPreviewLayer: AVCaptureVideoPreviewLayer {
        layer as! AVCaptureVideoPreviewLayer
    }

    var onTap: ((CGPoint, CGPoint) -> Void)?
    var onLongPress: ((CGPoint, CGPoint) -> Void)?
    var onPinchFocalDelta: ((CGFloat, UIGestureRecognizer.State) -> Void)?
    private var captureInteraction: AnyObject?

    func setupInteractions(onHardwareShutter: @escaping () -> Void) {
        let tap = UITapGestureRecognizer(target: self, action: #selector(handleTap(_:)))
        addGestureRecognizer(tap)

        let longPress = UILongPressGestureRecognizer(target: self, action: #selector(handleLongPress(_:)))
        longPress.minimumPressDuration = 0.48
        addGestureRecognizer(longPress)

        let pinch = UIPinchGestureRecognizer(target: self, action: #selector(handlePinch(_:)))
        addGestureRecognizer(pinch)

        if #available(iOS 17.2, *) {
            let interaction = AVCaptureEventInteraction { event in
                if event.phase == .ended {
                    DispatchQueue.main.async {
                        onHardwareShutter()
                    }
                }
            }
            interaction.isEnabled = true
            addInteraction(interaction)
            captureInteraction = interaction
        }
    }

    @objc private func handleTap(_ recognizer: UITapGestureRecognizer) {
        let pt = recognizer.location(in: self)
        guard bounds.width > 0, bounds.height > 0 else { return }
        let devPt = videoPreviewLayer.captureDevicePointConverted(fromLayerPoint: pt)
        let uiPt = CGPoint(
            x: max(0.05, min(0.95, pt.x / bounds.width)),
            y: max(0.05, min(0.95, pt.y / bounds.height))
        )
        onTap?(devPt, uiPt)
    }

    @objc private func handleLongPress(_ recognizer: UILongPressGestureRecognizer) {
        guard recognizer.state == .began, bounds.width > 0, bounds.height > 0 else { return }
        let pt = recognizer.location(in: self)
        let devPt = videoPreviewLayer.captureDevicePointConverted(fromLayerPoint: pt)
        let uiPt = CGPoint(
            x: max(0.05, min(0.95, pt.x / bounds.width)),
            y: max(0.05, min(0.95, pt.y / bounds.height))
        )
        onLongPress?(devPt, uiPt)
    }

    @objc private func handlePinch(_ recognizer: UIPinchGestureRecognizer) {
        onPinchFocalDelta?(recognizer.scale, recognizer.state)
    }
}

struct CameraPreviewView: UIViewRepresentable {
    let session: AVCaptureSession
    let onTap: (CGPoint, CGPoint) -> Void
    let onLongPress: (CGPoint, CGPoint) -> Void
    let onPinch: (CGFloat, UIGestureRecognizer.State) -> Void
    let onHardwareShutter: () -> Void

    func makeUIView(context: Context) -> PreviewUIView {
        let view = PreviewUIView()
        view.backgroundColor = .black
        view.videoPreviewLayer.session = session
        view.videoPreviewLayer.videoGravity = .resizeAspectFill
        view.onTap = onTap
        view.onLongPress = onLongPress
        view.onPinchFocalDelta = onPinch
        view.setupInteractions(onHardwareShutter: onHardwareShutter)
        return view
    }

    func updateUIView(_ uiView: PreviewUIView, context: Context) {
        uiView.onTap = onTap
        uiView.onLongPress = onLongPress
        uiView.onPinchFocalDelta = onPinch
    }
}
