import Foundation
import AVFoundation
import CoreMedia
import CoreVideo
import CoreMotion
import Vision
import Photos
import UIKit
import Combine

enum PhysicalLensModule: String {
    case ultraWide
    case wide
    case tele

    var deviceType: AVCaptureDevice.DeviceType {
        switch self {
        case .ultraWide: return .builtInUltraWideCamera
        case .wide: return .builtInWideAngleCamera
        case .tele: return .builtInTelephotoCamera
        }
    }
}

final class PhotoCaptureDelegate: NSObject, AVCapturePhotoCaptureDelegate {
    let uniqueID: Int64
    private let onComplete: (Int64, Bool, String, Data?) -> Void
    private var rawTempURL: URL?
    private var compressedData: Data?

    init(uniqueID: Int64, onComplete: @escaping (Int64, Bool, String, Data?) -> Void) {
        self.uniqueID = uniqueID
        self.onComplete = onComplete
    }

    func photoOutput(_ output: AVCapturePhotoOutput, didFinishProcessingPhoto photo: AVCapturePhoto, error: Error?) {
        guard error == nil, let data = photo.fileDataRepresentation() else { return }
        if photo.isRawPhoto {
            let tempURL = FileManager.default.temporaryDirectory
                .appendingPathComponent("PURE_\(UUID().uuidString).dng")
            try? data.write(to: tempURL, options: .atomic)
            self.rawTempURL = tempURL
        } else {
            self.compressedData = data
        }
    }

    func photoOutput(_ output: AVCapturePhotoOutput, didFinishCaptureFor resolvedSettings: AVCaptureResolvedPhotoSettings, error: Error?) {
        if let error = error {
            onComplete(uniqueID, false, "촬영 오류: \(error.localizedDescription)", nil)
            return
        }
        let capturedRAW = (self.rawTempURL != nil)
        let rawURL = self.rawTempURL
        let heifData = self.compressedData

        PHPhotoLibrary.requestAuthorization(for: .addOnly) { status in
            guard status == .authorized || status == .limited else {
                self.onComplete(self.uniqueID, false, "사진첩 권한 필요", heifData)
                return
            }
            PHPhotoLibrary.shared().performChanges({
                let req = PHAssetCreationRequest.forAsset()
                if let heif = heifData {
                    req.addResource(with: .photo, data: heif, options: nil)
                    if let dng = rawURL {
                        let opts = PHAssetResourceCreationOptions()
                        opts.shouldMoveFile = true
                        req.addResource(with: .alternatePhoto, fileURL: dng, options: opts)
                    }
                } else if let dng = rawURL {
                    let opts = PHAssetResourceCreationOptions()
                    opts.shouldMoveFile = true
                    req.addResource(with: .photo, fileURL: dng, options: opts)
                }
            }, completionHandler: { success, _ in
                let msg = success ? (capturedRAW ? "RAW+HEIF 저장" : "HEIF 저장") : "저장 실패"
                self.onComplete(self.uniqueID, success, msg, heifData)
            })
        }
    }
}

final class CameraEngine: NSObject, ObservableObject, AVCaptureVideoDataOutputSampleBufferDelegate {
    static let gridCols = 6
    static let gridRows = 8
    static let gridCount = 48

    static let shutterTable: [(label: String, sec: Double)] = [
        ("1\"", 1.0), ("0.8\"", 0.8), ("0.6\"", 0.6), ("1/2", 0.5),
        ("1/3", 1.0/3.0), ("1/4", 0.25), ("1/6", 1.0/6.0), ("1/8", 0.125),
        ("1/10", 0.1), ("1/13", 1.0/13.0), ("1/15", 1.0/15.0), ("1/20", 0.05),
        ("1/25", 0.04), ("1/30", 1.0/30.0), ("1/40", 0.025), ("1/50", 0.02),
        ("1/60", 1.0/60.0), ("1/80", 0.0125), ("1/100", 0.01), ("1/125", 0.008),
        ("1/160", 1.0/160.0), ("1/200", 0.005), ("1/250", 0.004), ("1/320", 1.0/320.0),
        ("1/400", 0.0025), ("1/500", 0.002), ("1/640", 1.0/640.0), ("1/800", 0.00125),
        ("1/1000", 0.001), ("1/1250", 0.0008), ("1/1600", 1.0/1600.0), ("1/2000", 0.0005),
        ("1/2500", 0.0004), ("1/3200", 1.0/3200.0), ("1/4000", 0.00025),
        ("1/6400", 1.0/6400.0), ("1/8000", 0.000125)
    ]

    static let filmShutterTable: [(label: String, sec: Double)] = [
        ("60\"", 60.0), ("30\"", 30.0), ("15\"", 15.0), ("8\"", 8.0), ("4\"", 4.0),
        ("2\"", 2.0), ("1\"", 1.0), ("1/2", 0.5), ("1/4", 0.25),
        ("1/8", 0.125), ("1/15", 1.0/15.0), ("1/30", 1.0/30.0), ("1/60", 1.0/60.0),
        ("1/125", 1.0/125.0), ("1/250", 1.0/250.0), ("1/500", 1.0/500.0),
        ("1/1000", 1.0/1000.0), ("1/2000", 1.0/2000.0), ("1/4000", 1.0/4000.0), ("1/8000", 1.0/8000.0)
    ]

    static let apertureTable: [Double] = [
        1.0, 1.2, 1.4, 1.7, 2.0, 2.4, 2.8, 3.3, 4.0, 4.5, 4.8,
        5.6, 6.7, 8.0, 9.5, 11.0, 13.0, 16.0, 19.0, 22.0, 32.0, 45.0, 64.0
    ]

    static let isoTable: [Float] = [
        50, 64, 80, 100, 125, 160, 200, 250, 320,
        400, 500, 640, 800, 1000, 1250, 1600, 2000, 2500, 3200
    ]

    static let filmISOTable: [Int] = [
        25, 50, 64, 80, 100, 125, 160, 200, 250, 320, 400, 500, 640, 800, 1600, 3200
    ]

    static let evTable: [Float] = stride(from: -9, through: 9, by: 1).map { Float($0) / 3.0 }
    static let wbTable: [Float] = stride(from: 2500, through: 9000, by: 100).map { Float($0) }
    static let focusTable: [Float] = stride(from: 0, through: 100, by: 1).map { Float($0) / 100.0 }

    let session = AVCaptureSession()
    let assistRenderer = MetalAssistRenderer()

    private let sessionQueue = DispatchQueue(label: "com.personal.puremetercam.session")
    private let videoDataQueue = DispatchQueue(label: "com.personal.puremetercam.videodata", qos: .userInteractive)
    private let saliencyQueue = DispatchQueue(label: "com.personal.puremetercam.saliency", qos: .utility)

    private let photoOutput = AVCapturePhotoOutput()
    private let videoDataOutput = AVCaptureVideoDataOutput()
    private var currentDevice: AVCaptureDevice?
    private var currentInput: AVCaptureDeviceInput?
    private var activeModule: PhysicalLensModule = .wide
    private var inFlightDelegates: [Int64: PhotoCaptureDelegate] = [:]
    private var telemetryCancellable: AnyCancellable?
    private let motionManager = CMMotionManager()
    private var wasLevelLocked: Bool = false
    private var loupeDismissWorkItem: DispatchWorkItem?

    private let meterLock = NSLock()
    private var lastMeterAnalysisTime: CFTimeInterval = 0
    private var lastSaliencyTime: CFTimeInterval = 0
    private var isRunningSaliency: Bool = false
    private var cachedSaliencyGrid: [Double] = Array(repeating: 0.25, count: 48)
    private var cachedZoneEV100: [Double] = Array(repeating: 12.0, count: 48)

    // MARK: - Published 바디 테마 & 하드웨어 상태
    @Published var skin: ChassisSkin = .oliveField
    @Published var workMode: AppWorkMode = .camera
    @Published var showManualStrip: Bool = false
    @Published var topDrumTarget: TopDrumTarget = .shutter

    // 지브라 · 포커스 피킹 · 루페 · 플래시
    @Published var zebraMode: AssistDisplayMode = .auto
    @Published var peakingMode: AssistDisplayMode = .auto
    @Published var isFocusWheelScrubbing: Bool = false
    @Published var isExposureWheelScrubbing: Bool = false
    @Published var showHorizonAndGrid: Bool = true
    @Published var torchOn: Bool = false

    // 순정 15 프로 맥스 배율 & 연속 줌 (13mm ~ 240mm)
    @Published var focalLengthMM: Double = 24.0
    @Published var main1xCycleMM: Double = 24.0
    @Published var captureRAW: Bool = true
    @Published var rawSupportedOnCurrentLens: Bool = true

    // 카메라 수동 제어 상태
    @Published var camEVIndex: Int = 9        // 0.0 EV
    @Published var isAutoFocus: Bool = true
    @Published var focusIndex: Int = 68       // 0.68
    @Published var zonePresets: [Float] = [0.18, 0.46, 0.72, 0.95]
    @Published var activeZoneSlot: Int? = nil
    @Published var isAutoShutter: Bool = true
    @Published var shutterIndex: Int = 22     // 1/250
    @Published var isAutoISO: Bool = true
    @Published var isoIndex: Int = 3          // ISO 100
    @Published var isAutoWB: Bool = true
    @Published var wbIndex: Int = 27          // 5200K

    // 필카 노출계 상태 (A우선 <-> S우선 + 필름/유통기한 + HOLD)
    @Published var isAperturePriority: Bool = true
    @Published var meterApertureIndex: Int = 11    // f/5.6
    @Published var meterShutterIndex: Int = 14     // 1/250
    @Published var meterEVIndex: Int = 9           // 0.0 EV
    @Published var filmName: String = "Portra 400"
    @Published var filmEmulsion: EmulsionType = .colorNegative
    @Published var filmISOIndex: Int = 10          // ISO 400
    @Published var isFilmExpired: Bool = false
    @Published var filmExpiryYear: Int = 2016
    @Published var filmStorage: StorageCondition = .room
    @Published var useAutoExpiryComp: Bool = true
    @Published var isMeterHeld: Bool = false
    @Published var heldEV100: Double = 12.0

    // 측광 패턴 & 클릭 타깃
    @Published var meteringPattern: MeteringPattern = .matrix3D
    @Published var targetUIPoint: CGPoint = CGPoint(x: 0.5, y: 0.5)
    @Published var hasCustomTarget: Bool = false
    @Published var multiSpotPins: [MultiSpotPin] = []
    @Published var isAEAFHardwareLocked: Bool = false
    @Published var lockedCameraEV100: Double = 12.0

    // 실시간 결과
    @Published var meteredEV100: Double = 12.0
    @Published var solvedMeterApertureText: String = "F 5.6"
    @Published var solvedMeterShutterText: String = "1/250"
    @Published var solvedMeterResidualEV: Double = 0.0
    @Published var effectiveFilmEI: Int = 400
    @Published var autoExpiryEV: Double = 0.0
    @Published var expiryNote: String = ""
    @Published var meterLimitWarning: Bool = false

    @Published var liveShutterText: String = "1/250"
    @Published var liveISOText: String = "100"
    @Published var liveWBText: String = "5200K"
    @Published var hasHighlightClipping: Bool = false
    @Published var rollDegrees: Double = 0.0
    @Published var shutterFlash: Bool = false
    @Published var toastMessage: String = ""
    @Published var lastPhotoThumbnail: UIImage? = nil

    override init() {
        super.init()
        loadPersisted()
        configureSession()
        startTelemetryLoop()
        startHorizonGyro()
        recomputeLightMeter()
    }

    var isFullAutoCamera: Bool {
        isAutoShutter && isAutoISO && isAutoWB && isAutoFocus && (camEVIndex == 9)
    }

    var shouldRenderZebra: Bool {
        switch zebraMode {
        case .off: return false
        case .always: return true
        case .auto:
            let evActive = (workMode == .camera ? camEVIndex : meterEVIndex) != 9
            return hasHighlightClipping || isExposureWheelScrubbing || !isAutoShutter || !isAutoISO || evActive
        }
    }

    var currentZebraThreshold: Float {
        if workMode == .lightMeter {
            let userShift = Float(Self.evTable[meterEVIndex])
            let headroom = Float(filmEmulsion.highlightHeadroomStops)
            let shifted = 0.95 - max(0.0, (userShift - (headroom - 2.2)) * 0.14)
            return max(0.55, min(0.96, shifted))
        }
        return 0.94
    }

    var shouldRenderPeaking: Bool {
        switch peakingMode {
        case .off: return false
        case .always: return true
        case .auto:
            return isFocusWheelScrubbing || (!isAutoFocus && workMode == .camera)
        }
    }

    var shouldRenderLoupe: Bool {
        workMode == .camera && isFocusWheelScrubbing
    }

    func setFocusScrubbing(_ scrubbing: Bool) {
        loupeDismissWorkItem?.cancel()
        if scrubbing {
            isFocusWheelScrubbing = true
        } else {
            let item = DispatchWorkItem { [weak self] in
                self?.isFocusWheelScrubbing = false
            }
            loupeDismissWorkItem = item
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.45, execute: item)
        }
    }

    func resetAllCameraToAuto() {
        HapticManager.shared.switchClack()
        isAutoShutter = true
        isAutoISO = true
        isAutoWB = true
        isAutoFocus = true
        activeZoneSlot = nil
        camEVIndex = 9
        isAEAFHardwareLocked = false
        applyAllHardwareStates()
        showToast("AUTO 복귀")
    }

    func cycleSkin() {
        HapticManager.shared.switchClack()
        skin = skin.next()
        persistSettings()
        showToast("바디 스킨: \(skin.rawValue)")
    }

    private func loadPersisted() {
        let d = UserDefaults.standard
        if let rawSkin = d.string(forKey: "chassisSkin_v4"), let sk = ChassisSkin(rawValue: rawSkin) {
            skin = sk
        }
        if let savedZones = d.array(forKey: "zonePresets_v4") as? [Float], savedZones.count == 4 {
            zonePresets = savedZones
        }
        if let name = d.string(forKey: "filmName_v4"), !name.isEmpty { filmName = name }
        if let rawEm = d.string(forKey: "filmEmulsion_v4"), let em = EmulsionType(rawValue: rawEm) {
            filmEmulsion = em
        }
        if d.object(forKey: "filmISOIndex_v4") != nil {
            filmISOIndex = max(0, min(Self.filmISOTable.count - 1, d.integer(forKey: "filmISOIndex_v4")))
        }
        isFilmExpired = d.bool(forKey: "isFilmExpired_v4")
        if d.object(forKey: "filmExpiryYear_v4") != nil {
            filmExpiryYear = max(1975, min(2026, d.integer(forKey: "filmExpiryYear_v4")))
        }
        if let rawSt = d.string(forKey: "filmStorage_v4"), let st = StorageCondition(rawValue: rawSt) {
            filmStorage = st
        }
        if d.object(forKey: "meterApertureIndex_v4") != nil {
            meterApertureIndex = max(0, min(Self.apertureTable.count - 1, d.integer(forKey: "meterApertureIndex_v4")))
        }
        if let rawPat = d.string(forKey: "meteringPattern_v4"), let pat = MeteringPattern(rawValue: rawPat) {
            meteringPattern = pat
        }
    }

    func persistSettings() {
        let d = UserDefaults.standard
        d.set(skin.rawValue, forKey: "chassisSkin_v4")
        d.set(zonePresets, forKey: "zonePresets_v4")
        d.set(filmName, forKey: "filmName_v4")
        d.set(filmEmulsion.rawValue, forKey: "filmEmulsion_v4")
        d.set(filmISOIndex, forKey: "filmISOIndex_v4")
        d.set(isFilmExpired, forKey: "isFilmExpired_v4")
        d.set(filmExpiryYear, forKey: "filmExpiryYear_v4")
        d.set(filmStorage.rawValue, forKey: "filmStorage_v4")
        d.set(meterApertureIndex, forKey: "meterApertureIndex_v4")
        d.set(meteringPattern.rawValue, forKey: "meteringPattern_v4")
    }

    // MARK: - AVFoundation 세션
    private func configureSession() {
        AVCaptureDevice.requestAccess(for: .video) { granted in
            guard granted else {
                DispatchQueue.main.async { self.showToast("설정에서 카메라 권한을 허용해 주세요") }
                return
            }
            self.sessionQueue.async {
                self.session.beginConfiguration()
                self.session.sessionPreset = .photo

                if self.session.canAddOutput(self.photoOutput) {
                    self.session.addOutput(self.photoOutput)
                    self.photoOutput.maxPhotoQualityPrioritization = .quality
                }

                self.videoDataOutput.videoSettings = [
                    kCVPixelBufferPixelFormatTypeKey as String: Int(kCVPixelFormatType_420YpCbCr8BiPlanarFullRange)
                ]
                self.videoDataOutput.alwaysDiscardsLateVideoFrames = true
                self.videoDataOutput.setSampleBufferDelegate(self, queue: self.videoDataQueue)
                if self.session.canAddOutput(self.videoDataOutput) {
                    self.session.addOutput(self.videoDataOutput)
                }

                self.attachPhysicalModuleLocked(.wide, targetZoom: 1.0)
                self.session.commitConfiguration()
                self.session.startRunning()
            }
        }
    }

    private func attachPhysicalModuleLocked(_ module: PhysicalLensModule, targetZoom: CGFloat) {
        let requested = AVCaptureDevice.default(module.deviceType, for: .video, position: .back)
            ?? AVCaptureDevice.default(.builtInWideAngleCamera, for: .video, position: .back)
        guard let device = requested else { return }

        if let oldInput = currentInput {
            session.removeInput(oldInput)
        }
        do {
            let input = try AVCaptureDeviceInput(device: device)
            if session.canAddInput(input) {
                session.addInput(input)
                currentInput = input
                currentDevice = device
                activeModule = module
            }
        } catch {}

        if let conn = videoDataOutput.connection(with: .video) {
            if #available(iOS 17.0, *) {
                if conn.isVideoRotationAngleSupported(90) {
                    conn.videoRotationAngle = 90
                }
            } else if conn.isVideoOrientationSupported {
                conn.videoOrientation = .portrait
            }
        }

        do {
            try device.lockForConfiguration()
            let clampedZ = max(device.minAvailableVideoZoomFactor, min(min(device.maxAvailableVideoZoomFactor, 10.0), targetZoom))
            device.videoZoomFactor = clampedZ
            device.unlockForConfiguration()
        } catch {}

        let hasBayer = photoOutput.availableRawPhotoPixelFormatTypes.contains {
            AVCapturePhotoOutput.isBayerRAWPixelFormat($0)
        }
        DispatchQueue.main.async {
            self.rawSupportedOnCurrentLens = hasBayer
        }
        applyAllHardwareStates()
    }

    // MARK: - 순정 15 프로 맥스 배율 & 연속 줌 (13~240mm)
    func tapZoomPreset(_ preset: String) {
        HapticManager.shared.rollerTick(major: true)
        switch preset {
        case ".5":
            setContinuousFocalLength(mm: 13.0)
        case "1x":
            if focalLengthMM >= 23.5 && focalLengthMM <= 36.0 {
                if abs(focalLengthMM - 24.0) < 1.5 {
                    main1xCycleMM = 28.0
                } else if abs(focalLengthMM - 28.0) < 1.5 {
                    main1xCycleMM = 35.0
                } else {
                    main1xCycleMM = 24.0
                }
                setContinuousFocalLength(mm: main1xCycleMM)
            } else {
                main1xCycleMM = 24.0
                setContinuousFocalLength(mm: 24.0)
            }
        case "2":
            setContinuousFocalLength(mm: 48.0)
        case "5":
            setContinuousFocalLength(mm: 120.0)
        default:
            break
        }
    }

    func setContinuousFocalLength(mm: Double) {
        let clampedMM = max(13.0, min(240.0, mm))
        focalLengthMM = clampedMM

        let desiredModule: PhysicalLensModule
        let zoomFactor: CGFloat

        if clampedMM < 23.8 {
            desiredModule = .ultraWide
            zoomFactor = CGFloat(clampedMM / 13.0)
        } else if clampedMM < 119.0 {
            desiredModule = .wide
            zoomFactor = CGFloat(clampedMM / 24.0)
        } else {
            desiredModule = .tele
            zoomFactor = CGFloat(clampedMM / 120.0)
        }

        let needsSwap = (desiredModule != activeModule)
        if needsSwap {
            HapticManager.shared.switchClack()
        }

        sessionQueue.async {
            if needsSwap {
                self.session.beginConfiguration()
                self.attachPhysicalModuleLocked(desiredModule, targetZoom: zoomFactor)
                self.session.commitConfiguration()
            } else if let dev = self.currentDevice {
                do {
                    try dev.lockForConfiguration()
                    let z = max(dev.minAvailableVideoZoomFactor, min(min(dev.maxAvailableVideoZoomFactor, 10.0), zoomFactor))
                    dev.videoZoomFactor = z
                    dev.unlockForConfiguration()
                } catch {}
            }
        }
    }

    func toggleWorkMode() {
        HapticManager.shared.switchClack()
        workMode = (workMode == .camera) ? .lightMeter : .camera
        isMeterHeld = false
        applyExposureHardware()
        recomputeLightMeter()
    }

    func toggleMeterHold() {
        HapticManager.shared.shutterSnap()
        isMeterHeld.toggle()
        if isMeterHeld {
            heldEV100 = meteredEV100
        }
        recomputeLightMeter()
    }

    func syncMeterToCameraMode() {
        guard let dev = currentDevice else { return }
        let baseEV = isMeterHeld ? heldEV100 : meteredEV100
        let userBias = Double(Self.evTable[meterEVIndex])
        let targetEV = baseEV - userBias
        let lensF = Double(dev.lensAperture)

        var bestISOIdx = 3
        var desiredSec = (lensF * lensF) / pow(2.0, targetEV)
        if desiredSec > (1.0 / 30.0) {
            for idx in 3..<Self.isoTable.count {
                let cISO = Double(Self.isoTable[idx])
                let cSec = (100.0 * lensF * lensF) / (cISO * pow(2.0, targetEV))
                bestISOIdx = idx
                desiredSec = cSec
                if cSec <= (1.0 / 40.0) { break }
            }
        }

        let sIdx = Self.shutterTable.enumerated().min(by: {
            abs(log2($0.element.sec) - log2(max(0.000125, desiredSec))) <
            abs(log2($1.element.sec) - log2(max(0.000125, desiredSec)))
        })?.offset ?? 22

        isAutoShutter = false
        isAutoISO = false
        shutterIndex = sIdx
        isoIndex = bestISOIdx
        workMode = .camera
        HapticManager.shared.switchClack()
        applyExposureHardware()
        showToast("카메라 적용: \(Self.shutterTable[sIdx].label) · ISO \(Int(Self.isoTable[bestISOIdx]))")
    }

    // MARK: - 실시간 Metal 전달 & 줌 시야각 100% 일치 정밀 측광
    func captureOutput(_ output: AVCaptureOutput, didOutput sampleBuffer: CMSampleBuffer, from connection: AVCaptureConnection) {
        guard let pixelBuffer = CMSampleBufferGetImageBuffer(sampleBuffer) else { return }

        assistRenderer.ingestSampleBuffer(pixelBuffer)

        let now = CACurrentMediaTime()
        guard now - lastMeterAnalysisTime >= 0.10, let dev = currentDevice else { return }
        lastMeterAnalysisTime = now

        let durSec = max(0.000015, CMTimeGetSeconds(dev.exposureDuration))
        let isoVal = max(12.0, Double(dev.iso))
        let aperture = Double(dev.lensAperture)
        let hwOffset = Double(dev.exposureTargetOffset)
        let evAnchor = log2((aperture * aperture) / durSec) - log2(isoVal / 100.0) + hwOffset

        CVPixelBufferLockBaseAddress(pixelBuffer, .readOnly)
        guard CVPixelBufferGetPlaneCount(pixelBuffer) > 0,
              let baseAddr = CVPixelBufferGetBaseAddressOfPlane(pixelBuffer, 0) else {
            CVPixelBufferUnlockBaseAddress(pixelBuffer, .readOnly)
            return
        }

        let w = CVPixelBufferGetWidthOfPlane(pixelBuffer, 0)
        let h = CVPixelBufferGetHeightOfPlane(pixelBuffer, 0)
        let bpr = CVPixelBufferGetBytesPerRowOfPlane(pixelBuffer, 0)
        let lumaPtr = baseAddr.assumingMemoryBound(to: UInt8.self)
        let isLandscapeBuf = (w > h)

        guard w > 32 && h > 32 else {
            CVPixelBufferUnlockBaseAddress(pixelBuffer, .readOnly)
            return
        }

        func samplePatch(ux: Double, uy: Double, radius: Double) -> (linLuma: Double, sharpness: Double) {
            let bx = isLandscapeBuf ? uy : ux
            let by = isLandscapeBuf ? (1.0 - ux) : uy
            let cx = Int(max(0.02, min(0.98, bx)) * Double(w))
            let cy = Int(max(0.02, min(0.98, by)) * Double(h))
            let rx = max(3, Int(radius * Double(w)))
            let ry = max(3, Int(radius * Double(h)))
            let x0 = max(1, cx - rx), x1 = min(w - 2, cx + rx)
            let y0 = max(1, cy - ry), y1 = min(h - 2, cy + ry)
            let sx = max(1, (x1 - x0) / 7)
            let sy = max(1, (y1 - y0) / 7)

            var sumLin = 0.0, sumGrad = 0.0, cnt = 0.0
            var py = y0
            while py <= y1 {
                let rowOff = py * bpr
                var px = x0
                while px <= x1 {
                    let yv = Double(lumaPtr[rowOff + px]) / 255.0
                    let yr = Double(lumaPtr[rowOff + px + 1]) / 255.0
                    let yd = Double(lumaPtr[(py + 1) * bpr + px]) / 255.0
                    let clamped = max(0.008, min(0.996, yv))
                    sumLin += pow(clamped, 2.2)
                    sumGrad += abs(yr - yv) + abs(yd - yv)
                    cnt += 1.0
                    px += sx
                }
                py += sy
            }
            guard cnt > 0 else { return (0.18, 0.0) }
            return (sumLin / cnt, sumGrad / cnt)
        }

        var clipSamples = 0
        var totalSamples = 0
        let hStepY = max(2, h / 42)
        let hStepX = max(2, w / 32)
        var hy = 0
        while hy < h {
            let rOff = hy * bpr
            var hx = 0
            while hx < w {
                if Int(lumaPtr[rOff + hx]) >= 240 { clipSamples += 1 }
                totalSamples += 1
                hx += hStepX
            }
            hy += hStepY
        }
        let isClippingNow = (Double(clipSamples) / Double(max(1, totalSamples))) > 0.004

        var zoneLin = Array(repeating: 0.18, count: Self.gridCount)
        var zoneSharp = Array(repeating: 0.0, count: Self.gridCount)
        for r in 0..<Self.gridRows {
            let uy = (Double(r) + 0.5) / Double(Self.gridRows)
            for c in 0..<Self.gridCols {
                let ux = (Double(c) + 0.5) / Double(Self.gridCols)
                let p = samplePatch(ux: ux, uy: uy, radius: 0.045)
                let idx = r * Self.gridCols + c
                zoneLin[idx] = p.linLuma
                zoneSharp[idx] = p.sharpness
            }
        }

        let tPt = targetUIPoint
        let spotSample = samplePatch(ux: Double(tPt.x), uy: Double(tPt.y), radius: 0.024)

        CVPixelBufferUnlockBaseAddress(pixelBuffer, .readOnly)

        let frameMeanLin = max(0.002, zoneLin.reduce(0, +) / Double(Self.gridCount))
        let zoneEV = zoneLin.map { evAnchor + log2(max(0.0008, $0) / frameMeanLin) }
        let spotEV = evAnchor + log2(max(0.0008, spotSample.linLuma) / frameMeanLin)

        if now - lastSaliencyTime >= 0.50 && !isRunningSaliency {
            isRunningSaliency = true
            lastSaliencyTime = now
            runVisionSaliency(on: pixelBuffer, isLandscape: isLandscapeBuf)
        }

        meterLock.lock()
        let salGrid = cachedSaliencyGrid
        cachedZoneEV100 = zoneEV
        meterLock.unlock()

        let maxSharp = max(0.01, zoneSharp.max() ?? 0.05)
        var sum3D = 0.0, w3D = 0.0
        var sumCW = 0.0, wCW = 0.0
        for i in 0..<Self.gridCount {
            let ux = (Double(i % Self.gridCols) + 0.5) / Double(Self.gridCols)
            let uy = (Double(i / Self.gridCols) + 0.5) / Double(Self.gridRows)
            let d2 = (ux - 0.5) * (ux - 0.5) + (uy - 0.5) * (uy - 0.5)
            let cw = 0.25 + 1.4 * exp(-d2 / 0.09)
            sumCW += zoneEV[i] * cw
            wCW += cw

            let wObj = 0.48 * salGrid[i] + 0.34 * (zoneSharp[i] / maxSharp) + 0.18 * exp(-d2 / 0.25)
            sum3D += zoneEV[i] * max(0.05, wObj)
            w3D += max(0.05, wObj)
        }
        let ev3D = sum3D / max(0.01, w3D)
        let evCenter = sumCW / max(0.01, wCW)

        DispatchQueue.main.async { [weak self] in
            guard let self = self else { return }
            self.hasHighlightClipping = isClippingNow

            let sceneEV: Double
            switch self.meteringPattern {
            case .matrix3D: sceneEV = ev3D
            case .spot: sceneEV = spotEV
            case .multiSpot:
                sceneEV = self.multiSpotPins.isEmpty
                    ? spotEV
                    : (self.multiSpotPins.map { $0.ev100 }.reduce(0, +) / Double(self.multiSpotPins.count))
            case .center: sceneEV = evCenter
            }

            if sceneEV.isFinite {
                self.meteredEV100 = self.meteredEV100 * 0.52 + sceneEV * 0.48
            }
            self.recomputeLightMeter()
        }
    }

    private func runVisionSaliency(on pixelBuffer: CVPixelBuffer, isLandscape: Bool) {
        saliencyQueue.async { [weak self] in
            defer { self?.isRunningSaliency = false }
            guard let self = self else { return }
            let req = VNGenerateObjectnessBasedSaliencyImageRequest()
            let handler = VNImageRequestHandler(cvPixelBuffer: pixelBuffer, orientation: .up, options: [:])
            do {
                try handler.perform([req])
                guard let obs = req.results?.first as? VNSaliencyImageObservation else { return }
                let map = obs.pixelBuffer
                CVPixelBufferLockBaseAddress(map, .readOnly)
                defer { CVPixelBufferUnlockBaseAddress(map, .readOnly) }

                let mw = CVPixelBufferGetWidth(map)
                let mh = CVPixelBufferGetHeight(map)
                let mbpr = CVPixelBufferGetBytesPerRow(map)
                guard let base = CVPixelBufferGetBaseAddress(map), mw > 4, mh > 4 else { return }

                var grid = Array(repeating: 0.25, count: Self.gridCount)
                for r in 0..<Self.gridRows {
                    let uy = (Double(r) + 0.5) / Double(Self.gridRows)
                    for c in 0..<Self.gridCols {
                        let ux = (Double(c) + 0.5) / Double(Self.gridCols)
                        let bx = isLandscape ? uy : ux
                        let by = isLandscape ? (1.0 - ux) : uy
                        let sx = min(mw - 1, max(0, Int(bx * Double(mw))))
                        let sy = min(mh - 1, max(0, Int(by * Double(mh))))
                        let ptr = base.advanced(by: sy * mbpr).assumingMemoryBound(to: Float.self)
                        grid[r * Self.gridCols + c] = Double(max(0.0, min(1.0, ptr[sx])))
                    }
                }
                self.meterLock.lock()
                self.cachedSaliencyGrid = grid
                self.meterLock.unlock()
            } catch {}
        }
    }

    // MARK: - 조리개 우선(A) ⇄ 셔터 우선(S) 필카 노출계 연산
    func recomputeLightMeter() {
        let baseEV100 = isMeterHeld ? heldEV100 : meteredEV100
        let boxISO = Self.filmISOTable[filmISOIndex]

        let expiry = filmEmulsion.evaluateExpiry(
            isExpired: isFilmExpired,
            expiryYear: filmExpiryYear,
            storage: filmStorage,
            boxISO: boxISO
        )
        autoExpiryEV = useAutoExpiryComp ? expiry.autoEV : 0.0
        expiryNote = expiry.note

        let userCompEV = Double(Self.evTable[meterEVIndex])
        let totalExtraStops = autoExpiryEV + userCompEV

        effectiveFilmEI = max(3, Int(round(Double(boxISO) * pow(2.0, -totalExtraStops))))
        let targetFilmEV = baseEV100 + log2(Double(boxISO) / 100.0) - totalExtraStops

        if isAperturePriority {
            let fVal = Self.apertureTable[meterApertureIndex]
            let exactSec = (fVal * fVal) / pow(2.0, targetFilmEV)
            let nearestS = Self.filmShutterTable.min(by: {
                abs(log2($0.sec) - log2(exactSec)) < abs(log2($1.sec) - log2(exactSec))
            }) ?? ("1/250", 1.0/250.0)

            solvedMeterApertureText = Self.formatAperture(fVal)
            solvedMeterShutterText = nearestS.label
            solvedMeterResidualEV = log2(nearestS.sec / max(0.0000005, exactSec))
            meterLimitWarning = (exactSec < (1.0 / 8500.0) || exactSec > 65.0)
        } else {
            let lockedS = Self.filmShutterTable[meterShutterIndex]
            let exactF = sqrt(max(0.005, lockedS.sec * pow(2.0, targetFilmEV)))
            let nearestF = Self.apertureTable.min(by: {
                abs(log2($0) - log2(exactF)) < abs(log2($1) - log2(exactF))
            }) ?? 5.6

            solvedMeterShutterText = lockedS.label
            solvedMeterApertureText = Self.formatAperture(nearestF)
            solvedMeterResidualEV = 2.0 * log2(exactF / nearestF)
            meterLimitWarning = (exactF < 1.0 || exactF > 64.0)
        }
    }

    static func formatAperture(_ f: Double) -> String {
        return f.truncatingRemainder(dividingBy: 1.0) == 0
            ? String(format: "F %.0f", f)
            : String(format: "F %.1f", f)
    }

    // MARK: - 뷰파인더 터치 & 하드웨어 제어
    func handleViewfinderTap(devicePoint: CGPoint, uiPoint: CGPoint) {
        HapticManager.shared.rollerTick(major: false)
        targetUIPoint = uiPoint
        hasCustomTarget = true

        if workMode == .lightMeter {
            if meteringPattern == .multiSpot {
                meterLock.lock()
                let col = min(Self.gridCols - 1, max(0, Int(Double(uiPoint.x) * Double(Self.gridCols))))
                let row = min(Self.gridRows - 1, max(0, Int(Double(uiPoint.y) * Double(Self.gridRows))))
                let sampled = cachedZoneEV100[row * Self.gridCols + col]
                meterLock.unlock()

                if multiSpotPins.count >= 8 {
                    multiSpotPins.removeFirst()
                    for i in multiSpotPins.indices {
                        multiSpotPins[i] = MultiSpotPin(index: i + 1, uiPoint: multiSpotPins[i].uiPoint, ev100: multiSpotPins[i].ev100)
                    }
                }
                multiSpotPins.append(MultiSpotPin(index: multiSpotPins.count + 1, uiPoint: uiPoint, ev100: sampled))
            } else if meteringPattern != .spot {
                meteringPattern = .spot
                persistSettings()
            }
            recomputeLightMeter()
        }

        sessionQueue.async {
            guard let dev = self.currentDevice else { return }
            do {
                try dev.lockForConfiguration()
                if dev.isExposurePointOfInterestSupported && !self.isAEAFHardwareLocked {
                    dev.exposurePointOfInterest = devicePoint
                    if self.workMode == .lightMeter || (self.isAutoShutter && self.isAutoISO) {
                        dev.exposureMode = .continuousAutoExposure
                    }
                }
                if self.isAutoFocus && dev.isFocusPointOfInterestSupported && !self.isAEAFHardwareLocked {
                    dev.focusPointOfInterest = devicePoint
                    dev.focusMode = .autoFocus
                }
                dev.unlockForConfiguration()
            } catch {}
        }
    }

    func handleViewfinderLongPress(devicePoint: CGPoint, uiPoint: CGPoint) {
        HapticManager.shared.switchClack()
        targetUIPoint = uiPoint
        hasCustomTarget = true
        isAEAFHardwareLocked.toggle()
        if isAEAFHardwareLocked {
            lockedCameraEV100 = meteredEV100
            showToast("AE / AF LOCK")
        } else {
            showToast("LOCK 해제")
        }
        applyExposureHardware()
    }

    func cycleMeteringPattern() {
        HapticManager.shared.switchClack()
        meteringPattern = meteringPattern.next()
        if meteringPattern != .multiSpot {
            multiSpotPins.removeAll()
        }
        persistSettings()
        recomputeLightMeter()
    }

    func clearMeterSpots() {
        HapticManager.shared.switchClack()
        multiSpotPins.removeAll()
        hasCustomTarget = false
        targetUIPoint = CGPoint(x: 0.5, y: 0.5)
        recomputeLightMeter()
    }

    func applyExposureHardware() {
        if workMode == .lightMeter {
            sessionQueue.async {
                guard let dev = self.currentDevice else { return }
                do {
                    try dev.lockForConfiguration()
                    if dev.isExposureModeSupported(.continuousAutoExposure) {
                        dev.exposureMode = .continuousAutoExposure
                    }
                    dev.setExposureTargetBias(0.0, completionHandler: nil)
                    dev.unlockForConfiguration()
                } catch {}
            }
            return
        }

        let autoS = isAutoShutter
        let autoI = isAutoISO
        let locked = isAEAFHardwareLocked
        let targetSec = Self.shutterTable[shutterIndex].sec
        let targetISO = Self.isoTable[isoIndex]
        let bias = Self.evTable[camEVIndex]
        let sceneEV = locked ? lockedCameraEV100 : meteredEV100

        sessionQueue.async {
            guard let dev = self.currentDevice else { return }
            do {
                try dev.lockForConfiguration()
                let clampedBias = max(dev.minExposureTargetBias, min(dev.maxExposureTargetBias, bias))

                if autoS && autoI {
                    if locked && dev.isExposureModeSupported(.locked) {
                        dev.exposureMode = .locked
                    } else if dev.isExposureModeSupported(.continuousAutoExposure) {
                        dev.exposureMode = .continuousAutoExposure
                    }
                    dev.setExposureTargetBias(clampedBias, completionHandler: nil)
                } else if dev.isExposureModeSupported(.custom) {
                    let f = Double(dev.lensAperture)
                    let evPow = pow(2.0, sceneEV - Double(bias))
                    let rawSec: Double
                    let rawISO: Float

                    if !autoS && !autoI {
                        rawSec = targetSec
                        rawISO = targetISO
                    } else if !autoS && autoI {
                        rawSec = targetSec
                        rawISO = Float((100.0 * f * f) / max(0.00001, rawSec * evPow))
                    } else {
                        rawISO = targetISO
                        rawSec = (100.0 * f * f) / max(1.0, Double(rawISO) * evPow)
                    }

                    let minD = dev.activeFormat.minExposureDuration
                    let maxD = dev.activeFormat.maxExposureDuration
                    var cmDur = CMTimeMakeWithSeconds(rawSec, preferredTimescale: 1_000_000)
                    if CMTimeCompare(cmDur, minD) < 0 { cmDur = minD }
                    if CMTimeCompare(cmDur, maxD) > 0 { cmDur = maxD }

                    let clampedISO = max(dev.activeFormat.minISO, min(dev.activeFormat.maxISO, rawISO))
                    dev.setExposureTargetBias(0.0, completionHandler: nil)
                    dev.setExposureModeCustom(duration: cmDur, iso: clampedISO, completionHandler: nil)
                }
                dev.unlockForConfiguration()
            } catch {}
        }
    }

    func applyWhiteBalanceHardware() {
        let autoW = isAutoWB
        let kelvin = Self.wbTable[wbIndex]
        sessionQueue.async {
            guard let dev = self.currentDevice else { return }
            do {
                try dev.lockForConfiguration()
                if autoW {
                    if dev.isWhiteBalanceModeSupported(.continuousAutoWhiteBalance) {
                        dev.whiteBalanceMode = .continuousAutoWhiteBalance
                    }
                } else if dev.isLockingWhiteBalanceWithCustomDeviceGainsSupported {
                    let tt = AVCaptureDevice.WhiteBalanceTemperatureAndTintValues(temperature: kelvin, tint: 0.0)
                    var gains = dev.deviceWhiteBalanceGains(for: tt)
                    let maxG = dev.maxWhiteBalanceGain
                    gains.redGain = max(1.0, min(maxG, gains.redGain))
                    gains.greenGain = max(1.0, min(maxG, gains.greenGain))
                    gains.blueGain = max(1.0, min(maxG, gains.blueGain))
                    dev.setWhiteBalanceModeLocked(with: gains, completionHandler: nil)
                }
                dev.unlockForConfiguration()
            } catch {}
        }
    }

    func applyFocusHardware() {
        let autoF = isAutoFocus
        let pos = Self.focusTable[focusIndex]
        sessionQueue.async {
            guard let dev = self.currentDevice else { return }
            do {
                try dev.lockForConfiguration()
                if autoF {
                    if dev.isFocusModeSupported(.continuousAutoFocus) {
                        dev.focusMode = .continuousAutoFocus
                    }
                } else if dev.isLockingFocusWithCustomLensPositionSupported {
                    dev.setFocusModeLocked(lensPosition: max(0.0, min(1.0, pos)), completionHandler: nil)
                }
                dev.unlockForConfiguration()
            } catch {}
        }
    }

    func selectZonePreset(_ slot: Int) {
        guard slot >= 0 && slot < zonePresets.count else { return }
        isAutoFocus = false
        activeZoneSlot = slot
        let target = zonePresets[slot]
        focusIndex = Self.focusTable.enumerated().min(by: { abs($0.element - target) < abs($1.element - target) })?.offset ?? 68
        HapticManager.shared.switchClack()
        applyFocusHardware()
    }

    func calibrateZonePreset(_ slot: Int) {
        guard slot >= 0 && slot < zonePresets.count else { return }
        let pos = (isAutoFocus ? currentDevice?.lensPosition : Self.focusTable[focusIndex]) ?? 0.68
        zonePresets[slot] = max(0.0, min(1.0, pos))
        persistSettings()
        HapticManager.shared.shutterSnap()
        let names = ["0.3m", "1.0m", "2.5m", "∞"]
        showToast("\(names[slot]) 영점 저장 (\(String(format: "%.2f", pos)))")
    }

    func toggleTorch() {
        torchOn.toggle()
        HapticManager.shared.switchClack()
        let wantOn = torchOn
        sessionQueue.async {
            guard let dev = self.currentDevice, dev.hasTorch else { return }
            do {
                try dev.lockForConfiguration()
                dev.torchMode = wantOn ? .on : .off
                dev.unlockForConfiguration()
            } catch {}
        }
    }

    private func applyAllHardwareStates() {
        applyExposureHardware()
        applyWhiteBalanceHardware()
        applyFocusHardware()
    }

    func triggerPrimaryButton() {
        if workMode == .lightMeter {
            toggleMeterHold()
        } else {
            executePhotoCapture()
        }
    }

    private func executePhotoCapture() {
        HapticManager.shared.shutterSnap()
        DispatchQueue.main.async {
            self.shutterFlash = true
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.08) {
                self.shutterFlash = false
            }
        }

        let wantRAW = captureRAW
        sessionQueue.async {
            let settings: AVCapturePhotoSettings
            if wantRAW,
               let bayerFormat = self.photoOutput.availableRawPhotoPixelFormatTypes.first(where: {
                   AVCapturePhotoOutput.isBayerRAWPixelFormat($0)
               }) {
                settings = AVCapturePhotoSettings(
                    rawPixelFormatType: bayerFormat,
                    processedFormat: [AVVideoCodecKey: AVVideoCodecType.hevc]
                )
            } else if self.photoOutput.availablePhotoCodecTypes.contains(.hevc) {
                settings = AVCapturePhotoSettings(format: [AVVideoCodecKey: AVVideoCodecType.hevc])
            } else {
                settings = AVCapturePhotoSettings()
            }

            settings.photoQualityPrioritization = self.photoOutput.maxPhotoQualityPrioritization
            let uid = settings.uniqueID
            let delegate = PhotoCaptureDelegate(uniqueID: uid) { [weak self] finishedID, _, msg, previewData in
                DispatchQueue.main.async {
                    self?.inFlightDelegates.removeValue(forKey: finishedID)
                    if let data = previewData, let img = UIImage(data: data) {
                        self?.lastPhotoThumbnail = img
                    }
                    self?.showToast(msg)
                }
            }
            DispatchQueue.main.async {
                self.inFlightDelegates[uid] = delegate
            }
            self.photoOutput.capturePhoto(with: settings, delegate: delegate)
        }
    }

    private func startTelemetryLoop() {
        telemetryCancellable = Timer.publish(every: 0.15, on: .main, in: .common)
            .autoconnect()
            .sink { [weak self] _ in
                self?.pollTelemetry()
            }
    }

    private func pollTelemetry() {
        guard let dev = currentDevice else { return }
        let dur = max(0.00002, CMTimeGetSeconds(dev.exposureDuration))
        let iso = max(10.0, Double(dev.iso))
        let offset = Double(dev.exposureTargetOffset)

        liveShutterText = Self.formatShutter(dur)
        liveISOText = "\(Int(round(iso)))"

        let gains = dev.deviceWhiteBalanceGains
        let maxG = dev.maxWhiteBalanceGain
        if gains.redGain >= 1.0 && gains.redGain <= maxG &&
           gains.greenGain >= 1.0 && gains.greenGain <= maxG &&
           gains.blueGain >= 1.0 && gains.blueGain <= maxG {
            let tt = dev.temperatureAndTintValues(for: gains)
            if tt.temperature.isFinite && tt.temperature > 1000 {
                liveWBText = "\(Int(round(tt.temperature / 50.0) * 50))K"
            }
        }

        if workMode == .camera && !isAEAFHardwareLocked && (isAutoShutter != isAutoISO) {
            let targetBias = Double(Self.evTable[camEVIndex])
            if abs(offset - targetBias) > 0.24 {
                applyExposureHardware()
            }
        }
    }

    static func formatShutter(_ sec: Double) -> String {
        if sec >= 0.45 {
            return String(format: "%.1f\"", sec).replacingOccurrences(of: ".0\"", with: "\"")
        }
        let denom = Int(round(1.0 / max(0.00005, sec)))
        return "1/\(max(2, denom))"
    }

    private func startHorizonGyro() {
        guard motionManager.isDeviceMotionAvailable else { return }
        motionManager.deviceMotionUpdateInterval = 1.0 / 30.0
        motionManager.startDeviceMotionUpdates(to: .main) { [weak self] motion, _ in
            guard let self = self, let g = motion?.gravity else { return }
            let angle = atan2(g.x, -g.y) * 180.0 / .pi
            guard angle.isFinite else { return }
            self.rollDegrees = angle

            let isNowLevel = abs(angle) <= 0.65
            if isNowLevel && !self.wasLevelLocked && self.showHorizonAndGrid {
                HapticManager.shared.rollerTick(major: false)
                self.wasLevelLocked = true
            } else if abs(angle) > 1.8 {
                self.wasLevelLocked = false
            }
        }
    }

    func showToast(_ text: String) {
        toastMessage = text
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.5) { [weak self] in
            if self?.toastMessage == text {
                self?.toastMessage = ""
            }
        }
    }
}
