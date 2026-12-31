import AVFoundation
import CoreImage
import SwiftUI
import UIKit
import Vision

/// Runs the camera and reads each frame. Reading takes longer than a frame, so frames that arrive meanwhile are dropped.
/// Everything that changes is only touched on `queue`, which is what makes it safe to share.
final class Camera: NSObject, AVCaptureVideoDataOutputSampleBufferDelegate, @unchecked Sendable {
    enum State { case idle, running, denied, unavailable }

    let session = AVCaptureSession()
    var onReading: ((FrameReading?) -> Void)?
    private let queue = DispatchQueue(label: "camera", qos: .userInitiated)
    private let context = CIContext()
    private var device: AVCaptureDevice?
    private var matcher: CardMatcher?
    private var region = CGRect(x: 0.1, y: 0.1, width: 0.8, height: 0.6)
    private var script = Script.kana, misses = 0

    func start(database: CardDatabase, languages: ScanLanguages) async -> State {
        guard AVCaptureDevice.default(for: .video) != nil else { return .unavailable }
        guard await AVCaptureDevice.requestAccess(for: .video) else { return .denied }
        return await withCheckedContinuation { done in
            queue.async {
                self.matcher = CardMatcher(database: database, languages: languages)
                self.script = languages == .english ? .latin : languages == .chinese ? .han : .kana
                let ready = self.device != nil || self.configure()
                if ready, !self.session.isRunning { self.session.startRunning() }
                done.resume(returning: ready ? .running : .unavailable)
            }
        }
    }

    func stop() { queue.async { if self.session.isRunning { self.session.stopRunning() } } }

    /// The part of the picture to read, 0 to 1 from the top left.
    func setRegion(_ r: CGRect) { queue.async { self.region = r } }

    var hasTorch: Bool { AVCaptureDevice.default(.builtInWideAngleCamera, for: .video, position: .back)?.hasTorch ?? false }
    func setTorch(_ on: Bool) {
        queue.async {
            guard let d = self.device, d.hasTorch, (try? d.lockForConfiguration()) != nil else { return }
            d.torchMode = on ? .on : .off; d.unlockForConfiguration()
        }
    }

    private func configure() -> Bool {
        guard let camera = AVCaptureDevice.default(.builtInWideAngleCamera, for: .video, position: .back), let input = try? AVCaptureDeviceInput(device: camera) else { return false }
        session.beginConfiguration(); defer { session.commitConfiguration() }
        session.sessionPreset = .hd1920x1080
        let output = AVCaptureVideoDataOutput()
        output.alwaysDiscardsLateVideoFrames = true
        output.setSampleBufferDelegate(self, queue: queue)
        guard session.canAddInput(input), session.canAddOutput(output) else { return false }
        session.addInput(input); session.addOutput(output)
        if let c = output.connection(with: .video), c.isVideoRotationAngleSupported(90) { c.videoRotationAngle = 90 }
        if (try? camera.lockForConfiguration()) != nil {
            if camera.isFocusModeSupported(.continuousAutoFocus) { camera.focusMode = .continuousAutoFocus }
            if camera.isAutoFocusRangeRestrictionSupported { camera.autoFocusRangeRestriction = .near }
            camera.videoZoomFactor = Self.zoom(fieldOfView: camera.activeFormat.videoFieldOfView, nearest: camera.minimumFocusDistance, most: camera.maxAvailableVideoZoomFactor)
            camera.unlockForConfiguration()
        }
        device = camera
        return true
    }

    /// Newer iPhones cannot focus up close. Zoom in just enough that a card fills the frame from a distance the lens can manage.
    static func zoom(fieldOfView: Float, nearest: Int, most: CGFloat) -> CGFloat {
        guard nearest > 0, fieldOfView > 0 else { return 1 }
        let acrossShortSide = tan(Double(fieldOfView) * .pi / 360) * 9 / 16
        let distance = 63 / 0.75 / (2 * acrossShortSide)
        return min(max(1, CGFloat(Double(nearest) * 1.1 / distance)), 3, most)
    }

    func captureOutput(_ output: AVCaptureOutput, didOutput buffer: CMSampleBuffer, from connection: AVCaptureConnection) {
        guard let matcher, let pixels = CMSampleBufferGetImageBuffer(buffer) else { return }
        let lines = TextRecognizer.read(VNImageRequestHandler(cvPixelBuffer: pixels), script: script, region: region)
        let read = CardRead(lines: lines, database: matcher.database)
        guard lines.count >= 3, read.hasSomething else { return miss() }
        // Seen in the wrong script: switch to the right model and use the next frame.
        if read.script != script, matcher.languages == .all { script = read.script; return }
        let match = matcher.match(read)
        if match.sure { misses = 0 } else { misses += 1; if misses >= 3 { rotate() } }
        let photo = match.best != nil || read.number != nil ? crop(pixels) : nil
        let reading = FrameReading(read: read, match: match, photo: photo)
        DispatchQueue.main.async { self.onReading?(reading) }
    }

    private func miss() {
        misses += 1; if misses >= 3 { rotate() }
        DispatchQueue.main.async { self.onReading?(nil) }
    }

    private func rotate() {
        misses = 0
        guard matcher?.languages == .all else { return } // you said which language, so stay on it
        script = script == .kana ? .latin : script == .latin ? .han : .kana
    }

    private func crop(_ pixels: CVPixelBuffer) -> UIImage? {
        let full = CIImage(cvPixelBuffer: pixels), w = full.extent.width, h = full.extent.height
        let box = CGRect(x: region.minX * w, y: (1 - region.maxY) * h, width: region.width * w, height: region.height * h).integral
        let scale = min(1, 560 / box.height)
        let small = full.cropped(to: box).transformed(by: CGAffineTransform(translationX: -box.minX, y: -box.minY)).transformed(by: CGAffineTransform(scaleX: scale, y: scale))
        return context.createCGImage(small, from: small.extent).map { UIImage(cgImage: $0) }
    }
}

enum CardGuide {
    static let ratio: CGFloat = 63 / 88

    /// Where the guide box sits in the camera picture, when the picture fills the view edge to edge.
    static func region(guide: CGRect, view: CGSize, picture: CGSize = CGSize(width: 1080, height: 1920)) -> CGRect {
        guard view.width > 0, view.height > 0 else { return CGRect(x: 0, y: 0, width: 1, height: 1) }
        let scale = max(view.width / picture.width, view.height / picture.height)
        let shown = CGSize(width: picture.width * scale, height: picture.height * scale)
        let pad = guide.width * 0.04, g = guide.insetBy(dx: -pad, dy: -pad)
        let r = CGRect(x: (g.minX + (shown.width - view.width) / 2) / shown.width, y: (g.minY + (shown.height - view.height) / 2) / shown.height,
                       width: g.width / shown.width, height: g.height / shown.height)
        return r.intersection(CGRect(x: 0, y: 0, width: 1, height: 1))
    }
}

struct CameraPreview: UIViewRepresentable {
    let session: AVCaptureSession

    final class PreviewView: UIView {
        override class var layerClass: AnyClass { AVCaptureVideoPreviewLayer.self }
        var preview: AVCaptureVideoPreviewLayer { layer as! AVCaptureVideoPreviewLayer }
    }

    func makeUIView(context: Context) -> PreviewView {
        let v = PreviewView(); v.preview.session = session; v.preview.videoGravity = .resizeAspectFill; v.backgroundColor = .black
        return v
    }

    func updateUIView(_ view: PreviewView, context: Context) {
        if let c = view.preview.connection, c.isVideoRotationAngleSupported(90) { c.videoRotationAngle = 90 }
    }
}
