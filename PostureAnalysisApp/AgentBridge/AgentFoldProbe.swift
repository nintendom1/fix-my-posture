#if DEBUG
import AVFoundation
import CoreMotion
import UIKit

/// Facts about the window, the fold, gravity and the cameras, for measuring how a foldable iPhone behaves in each
/// posture. It reads only: it never starts a capture session and never saves anything.
@MainActor
final class AgentFoldProbe {
    private let plainMotion = CMMotionManager()
    /// Gravity measured for the part of the phone that shows the window, where the system offers it.
    private let windowMotion = CMMotionManager()
    private var coordinators: [String: AVCaptureDevice.RotationCoordinator] = [:]
    private var hingeText: String?
    private var hingeAngle: Double?
    private var isStarted = false
    private var turnError: String?

    /// Asks iOS to turn the window, for a simulator that can't be turned by hand. A refusal shows in the next report.
    func turn(to mask: UIInterfaceOrientationMask, window: UIWindow) {
        turnError = nil
        window.windowScene?.requestGeometryUpdate(.iOS(interfaceOrientations: mask)) { [weak self] error in
            let text = String(describing: error)
            Task { @MainActor in self?.turnError = text }
        }
    }

    func report(window: UIWindow) -> [String: AgentJSON] {
        start(in: window)
        let scene = window.windowScene
        var data: [String: AgentJSON] = [
            "window": Self.rect(window.convert(window.bounds, to: window.screen.coordinateSpace)),
            "screen": Self.rect(window.screen.bounds),
            "safeArea": Self.insets(window.safeAreaInsets),
            "interfaceOrientation": .int(scene?.interfaceOrientation.rawValue ?? 0),
            "allowedOrientations": .int(Int(window.rootViewController?.supportedInterfaceOrientations.rawValue ?? 0)),
            "sceneDelegate": .string(scene?.delegate.map { String(describing: type(of: $0)) } ?? "none"),
            "turnError": turnError.map { .string($0) } ?? .null,
            "deviceOrientation": .int(UIDevice.current.orientation.rawValue),
            "horizontalSizeClass": .int(window.traitCollection.horizontalSizeClass.rawValue),
            "verticalSizeClass": .int(window.traitCollection.verticalSizeClass.rawValue),
            "gravity": Self.gravity(plainMotion),
            "gravityForWindow": Self.gravity(windowMotion),
            "hinge": hingeText.map { .string($0) } ?? .null,
            "hingeAngle": hingeAngle.map { .double($0) } ?? .null,
            "wantedPicture": .string(String(describing: CameraRotationState.shared.context.picture)),
            "cameras": .array(cameras(window: window)),
            "previews": .array(Self.previews(in: window.layer, window: window))
        ]
        #if compiler(>=6.4)
        if #available(iOS 27.1, *) {
            data["divisions"] = .array(Self.regions(window.reservedRegions(kind: .division, options: .includeInactive)))
            data["occlusions"] = .array(Self.regions(window.reservedRegions(kind: .occlusion, options: .includeInactive)))
        }
        #endif
        return data
    }

    /// Motion and hinge updates arrive after this returns, so the first report can lack them.
    private func start(in window: UIWindow) {
        guard !isStarted else { return }
        isStarted = true
        UIDevice.current.beginGeneratingDeviceOrientationNotifications()
        #if compiler(>=6.4)
        if #available(iOS 27.0, *) { windowMotion.deviceMotionBody = window }
        if #available(iOS 27.1, *) {
            window.addInteraction(UIHingeInteraction { [weak self] _, update in
                guard let hinge = update.hinge else {
                    self?.hingeText = nil
                    self?.hingeAngle = nil
                    return
                }
                switch hinge.status {
                case .closed: self?.hingeText = "closed"
                case .partiallyOpen: self?.hingeText = "partiallyOpen"
                case .fullyOpen: self?.hingeText = "fullyOpen"
                default: self?.hingeText = "unknown"
                }
                self?.hingeAngle = Double(hinge.angle)
            })
        }
        #endif
        for manager in [plainMotion, windowMotion] where manager.isDeviceMotionAvailable {
            manager.deviceMotionUpdateInterval = 0.1
            manager.startDeviceMotionUpdates()
        }
    }

    private func cameras(window: UIWindow) -> [AgentJSON] {
        var types: [AVCaptureDevice.DeviceType] = [.builtInWideAngleCamera, .builtInTrueDepthCamera, .builtInUltraWideCamera]
        types.append(contentsOf: [.builtInTelephotoCamera])
        let found = AVCaptureDevice.DiscoverySession(deviceTypes: types, mediaType: .video, position: .unspecified).devices
        let chosen = AVCaptureDevice.default(.builtInWideAngleCamera, for: .video, position: .front)
        return found.map { device in
            let coordinator = coordinators[device.uniqueID]
                ?? AVCaptureDevice.RotationCoordinator(device: device, previewLayer: nil)
            coordinators[device.uniqueID] = coordinator
            var entry: [String: AgentJSON] = [
                "name": .string(device.localizedName),
                "type": .string(device.deviceType.rawValue),
                "position": .int(device.position.rawValue),
                "isFrontDefault": .bool(device.uniqueID == chosen?.uniqueID),
                "horizonCaptureAngle": .double(Double(coordinator.videoRotationAngleForHorizonLevelCapture))
            ]
            #if compiler(>=6.4)
            if #available(iOS 27.0, *) {
                let orientations: [AVCaptureVideoOrientation] = [.portrait, .portraitUpsideDown, .landscapeRight, .landscapeLeft]
                entry["angleByOrientation"] = .array(orientations.map {
                    .double(Double(coordinator.videoRotationAngleRelative(toDeviceOrientation: $0)))
                })
            }
            #endif
            entry["activeFormat"] = .object(Self.describe(device.activeFormat))
            #if compiler(>=6.4)
            if #available(iOS 26.0, *) {
                entry["currentShape"] = .string(device.dynamicAspectRatio?.rawValue ?? "none")
                entry["shapeFormats"] = .array(device.formats.filter { !$0.supportedDynamicAspectRatios.isEmpty }
                    .map { .object(Self.describe($0)) })
            }
            #endif
            return .object(entry)
        }
    }

    /// A capture format's size, frame rate and the picture shapes the camera can switch to while using it.
    private static func describe(_ format: AVCaptureDevice.Format) -> [String: AgentJSON] {
        let size = CMVideoFormatDescriptionGetDimensions(format.formatDescription)
        var entry: [String: AgentJSON] = [
            "size": .string("\(size.width)x\(size.height)"),
            "maxRate": .double(format.videoSupportedFrameRateRanges.map(\.maxFrameRate).max() ?? 0),
            "fieldOfView": .double(Double(format.videoFieldOfView)),
            "binned": .bool(format.isVideoBinned)
        ]
        #if compiler(>=6.4)
        if #available(iOS 26.0, *) {
            entry["shapes"] = .object(Dictionary(uniqueKeysWithValues: format.supportedDynamicAspectRatios.map {
                ($0.rawValue, .double(Double(format.videoFieldOfView(for: $0, geometricDistortionCorrected: false))))
            }))
        }
        #endif
        return entry
    }

    /// Every camera preview on screen: the camera behind it, its rotation, and where its picture lands.
    private static func previews(in layer: CALayer, window: UIWindow) -> [AgentJSON] {
        var result: [AgentJSON] = []
        if let preview = layer as? AVCaptureVideoPreviewLayer, let connection = preview.connection {
            let picture = preview.layerRectConverted(fromMetadataOutputRect: CGRect(x: 0, y: 0, width: 1, height: 1))
            // Never ask the session itself: a running one answers only under its own lock, and would stall the main thread.
            // What capture applied, and what the preview was allowed to follow: the stage fills by the latter.
            let applied = CameraRotationState.shared.applied(for: preview.session)
            let acknowledged = CameraRotationState.shared.acknowledged(for: preview.session)
            let camera = CameraRotationState.shared.notedDevice(for: preview.session) as? AVCaptureDevice
            result.append(.object([
                "appliedPicture": .string(applied.map { String(describing: $0.picture) } ?? "none"),
                "acknowledgedPicture": .string(acknowledged.map { String(describing: $0.picture) } ?? "none"),
                "angle": .double(Double(connection.videoRotationAngle)),
                "mirrored": .bool(connection.isVideoMirrored),
                "outputAngles": .array(applied.map { [.double(Double($0.angle))] } ?? []),
                "cameras": .array(camera.map { [.string($0.localizedName)] } ?? []),
                "layer": rect(preview.convert(preview.bounds, to: window.layer)),
                "picture": rect(preview.convert(picture, to: window.layer))
            ]))
        }
        for child in layer.sublayers ?? [] { result += previews(in: child, window: window) }
        return result
    }

    // MARK: JSON

    private static func rect(_ rect: CGRect) -> AgentJSON {
        .array([rect.minX, rect.minY, rect.width, rect.height].map { .double(Double($0)) })
    }

    private static func insets(_ insets: UIEdgeInsets) -> AgentJSON {
        ["top": .double(Double(insets.top)), "left": .double(Double(insets.left)),
         "bottom": .double(Double(insets.bottom)), "right": .double(Double(insets.right))]
    }

    private static func gravity(_ manager: CMMotionManager) -> AgentJSON {
        guard let gravity = manager.deviceMotion?.gravity else { return .null }
        return .array([gravity.x, gravity.y, gravity.z].map { .double(($0 * 1000).rounded() / 1000) })
    }

    #if compiler(>=6.4)
    @available(iOS 27.1, *)
    private static func regions(_ regions: [UIView.ReservedRegion]) -> [AgentJSON] {
        regions.map { region in
            .object(["frame": rect(region.frame), "margins": insets(region.margins), "active": .bool(region.isActive)])
        }
    }
    #endif
}
#endif
