import SwiftUI
import AVFoundation
import UIKit

/// Fotocamera a schermo intero: tocchi lo scatto e la foto viene aggiunta subito al messaggio,
/// senza la schermata "Usa foto / Rifai" del selettore di sistema.
struct QuickCameraView: View {
    let onImage: (UIImage) -> Void
    @Environment(\.dismiss) private var dismiss
    @StateObject private var camera = CameraModel()

    var body: some View {
        ZStack {
            Color.black.ignoresSafeArea()
            // Anteprima intera (senza ritaglio): quello che vedi è esattamente quello che viene scattato.
            CameraPreview(session: camera.session)

            VStack {
                HStack {
                    Button { dismiss() } label: {
                        Image(systemName: "xmark").font(.headline).frame(width: 44, height: 44)
                    }
                    .modifier(GlassCircle())
                    .accessibilityLabel("Chiudi")
                    Spacer()
                }
                .padding(.horizontal, 20)
                .padding(.top, 8)

                Spacer()

                ZStack {
                    Button {
                        camera.capture { image in
                            onImage(image)
                            dismiss()
                        }
                    } label: {
                        ZStack {
                            Circle().strokeBorder(.white, lineWidth: 4).frame(width: 78, height: 78)
                            Circle().fill(.white).frame(width: 64, height: 64)
                        }
                    }
                    .buttonStyle(.plain)
                    .disabled(!camera.isReady || camera.isCapturing)
                    .accessibilityLabel("Scatta")

                    HStack {
                        Spacer()
                        Button { camera.flip() } label: {
                            Image(systemName: "arrow.triangle.2.circlepath.camera")
                                .font(.title3).frame(width: 52, height: 52)
                        }
                        .modifier(GlassCircle())
                        .accessibilityLabel("Cambia fotocamera")
                    }
                    .padding(.horizontal, 28)
                }
                .padding(.bottom, 28)
            }
            .foregroundStyle(.white)

            if camera.denied {
                VStack(spacing: 12) {
                    Image(systemName: "camera.fill").font(.largeTitle)
                    Text("Serve l'accesso alla fotocamera").font(.headline)
                    Button("Apri Impostazioni") {
                        if let url = URL(string: UIApplication.openSettingsURLString) { UIApplication.shared.open(url) }
                    }
                    .buttonStyle(.borderedProminent)
                }
                .foregroundStyle(.white)
            }
        }
        .sensoryFeedback(.impact(weight: .medium), trigger: camera.shotCount)
        .task { await camera.start() }
        .onDisappear { camera.stop() }
    }
}

@MainActor
final class CameraModel: NSObject, ObservableObject, AVCapturePhotoCaptureDelegate {
    let session = AVCaptureSession()
    @Published var isReady = false
    @Published var isCapturing = false
    @Published var denied = false
    @Published var shotCount = 0

    private let output = AVCapturePhotoOutput()
    private var position: AVCaptureDevice.Position = .back
    private var configured = false
    private var completion: ((UIImage) -> Void)?
    private var rotation: AVCaptureDevice.RotationCoordinator?

    func start() async {
        switch AVCaptureDevice.authorizationStatus(for: .video) {
        case .authorized: break
        case .notDetermined:
            guard await AVCaptureDevice.requestAccess(for: .video) else { denied = true; return }
        default:
            denied = true
            return
        }
        if !configured { configure() }
        let session = session
        Task.detached { if !session.isRunning { session.startRunning() } }
        isReady = configured
    }

    func stop() {
        let session = session
        Task.detached { if session.isRunning { session.stopRunning() } }
    }

    private func configure() {
        session.beginConfiguration()
        session.sessionPreset = .photo
        defer { session.commitConfiguration() }
        guard let device = AVCaptureDevice.default(.builtInWideAngleCamera, for: .video, position: position),
              let input = try? AVCaptureDeviceInput(device: device),
              session.canAddInput(input), session.canAddOutput(output) else { return }
        session.addInput(input)
        session.addOutput(output)
        rotation = AVCaptureDevice.RotationCoordinator(device: device, previewLayer: nil)
        configured = true
    }

    func flip() {
        position = position == .back ? .front : .back
        session.beginConfiguration()
        for input in session.inputs { session.removeInput(input) }
        if let device = AVCaptureDevice.default(.builtInWideAngleCamera, for: .video, position: position),
           let input = try? AVCaptureDeviceInput(device: device), session.canAddInput(input) {
            session.addInput(input)
            rotation = AVCaptureDevice.RotationCoordinator(device: device, previewLayer: nil)
        }
        session.commitConfiguration()
    }

    func capture(_ completion: @escaping (UIImage) -> Void) {
        guard isReady, !isCapturing else { return }
        isCapturing = true
        shotCount += 1
        self.completion = completion
        if let angle = rotation?.videoRotationAngleForHorizonLevelCapture,
           let connection = output.connection(with: .video), connection.isVideoRotationAngleSupported(angle) {
            connection.videoRotationAngle = angle
        }
        output.capturePhoto(with: AVCapturePhotoSettings(), delegate: self)
    }

    nonisolated func photoOutput(_ output: AVCapturePhotoOutput, didFinishProcessingPhoto photo: AVCapturePhoto, error: Error?) {
        let image = photo.fileDataRepresentation().flatMap(UIImage.init(data:))
        Task { @MainActor in
            self.isCapturing = false
            if let image { self.completion?(image) }
            self.completion = nil
        }
    }
}

struct CameraPreview: UIViewRepresentable {
    let session: AVCaptureSession

    func makeUIView(context: Context) -> PreviewView {
        let view = PreviewView()
        view.previewLayer.session = session
        view.previewLayer.videoGravity = .resizeAspect
        return view
    }

    func updateUIView(_ view: PreviewView, context: Context) {}

    final class PreviewView: UIView {
        override class var layerClass: AnyClass { AVCaptureVideoPreviewLayer.self }
        var previewLayer: AVCaptureVideoPreviewLayer { layer as! AVCaptureVideoPreviewLayer }
    }
}
