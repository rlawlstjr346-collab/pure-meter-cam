import SwiftUI
import UIKit

struct ContentView: View {
    @StateObject private var cam = CameraEngine()
    @State private var pinchBaseMM: Double = 24.0
    @State private var showFilmSheet: Bool = false
    @State private var showLastPhoto: Bool = false

    var body: some View {
        let skin = cam.skin

        ZStack {
            Color.black.ignoresSafeArea()

            // !Camera 시그니처 입체 몰딩 카메라 바디 하우징
            ZStack {
                RoundedRectangle(cornerRadius: 38, style: .continuous)
                    .fill(
                        LinearGradient(
                            colors: [skin.bodyTop, skin.bodyBottom],
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        )
                    )
                    .overlay(
                        RoundedRectangle(cornerRadius: 38, style: .continuous)
                            .stroke(skin.rimHighlight, lineWidth: 1.4)
                    )

                VStack(spacing: 8) {
                    // 1. 상단 물리 조작부 (좌측 2구 원형 버튼 + 중앙 갈색 고무 드럼 롤러 + 우측 주황 세로 스위치)
                    topHardwareDeck

                    // 2. 좌상단 슬라이더 버튼(☰) 클릭 시 열리는 음각 수동 컨트롤 스트립
                    if cam.showManualStrip {
                        recessedManualDrawerStrip
                    }

                    // 3. 중앙 음각 액자형 4:3 뷰파인더 (60fps 지브라 · 포커스 피킹 · 2.6x 루페 · 기계식 노출계 창)
                    recessedViewfinderBezel

                    // 4. 하단 물리 조작부 (좌측 +/- & 원형 창 + 중앙 대구경 노란 + 셔터/HOLD + 우측 파란 세로 엄지 롤러)
                    bottomHardwareDeck
                }
                .padding(.horizontal, 14)
                .padding(.vertical, 12)
            }
            .padding(.horizontal, 4)
            .padding(.vertical, 2)
        }
        .sheet(isPresented: $showFilmSheet) {
            FilmStockSheetView(cam: cam)
        }
        .sheet(isPresented: $showLastPhoto) {
            if let img = cam.lastPhotoThumbnail {
                LastPhotoQuickLookView(image: img)
            }
        }
    }

    // MARK: - 1. 상단 물리 조작부 (!Camera 실제 배치 1:1)
    private var topHardwareDeck: some View {
        let skin = cam.skin
        return HStack(spacing: 12) {
            // 좌상단 세로 2구 음각 원형 버튼 (위: 슬라이더 드로어 / 아래: A 또는 A·S 우선 전환)
            VStack(spacing: 6) {
                RecessedRoundHardwareButton(
                    symbolName: "slider.horizontal.3",
                    textLabel: nil,
                    isHighlighted: cam.showManualStrip,
                    highlightColor: ChassisSkin.shutterYellowTop,
                    skin: skin
                ) {
                    HapticManager.shared.switchClack()
                    withAnimation(.easeOut(duration: 0.16)) {
                        cam.showManualStrip.toggle()
                    }
                }

                if cam.workMode == .camera {
                    RecessedRoundHardwareButton(
                        symbolName: nil,
                        textLabel: "A",
                        isHighlighted: cam.isFullAutoCamera,
                        highlightColor: ChassisSkin.shutterYellowTop,
                        skin: skin
                    ) {
                        cam.resetAllCameraToAuto()
                    }
                } else {
                    RecessedRoundHardwareButton(
                        symbolName: nil,
                        textLabel: cam.isAperturePriority ? "A" : "S",
                        isHighlighted: true,
                        highlightColor: ChassisSkin.shutterYellowTop,
                        skin: skin
                    ) {
                        HapticManager.shared.switchClack()
                        cam.isAperturePriority.toggle()
                        cam.recomputeLightMeter()
                    }
                }
            }

            // 상단 정중앙 갈색 고무 골 가로 드럼 롤러
            topCenterBrownRoller
                .frame(maxWidth: .infinity)

            // 우상단 주황색 세로 물리 슬라이드 스위치 (CAM ▲ / ▼ MTR)
            TopRightOrangeVerticalSwitch(
                isMeterMode: cam.workMode == .lightMeter,
                skin: skin
            ) {
                cam.toggleWorkMode()
            }
        }
        .frame(height: 76)
    }

    @ViewBuilder
    private var topCenterBrownRoller: some View {
        let skin = cam.skin
        if cam.workMode == .camera {
            switch cam.topDrumTarget {
            case .shutter:
                TopBrownRibbedRoller(
                    items: CameraEngine.shutterTable.map { $0.label },
                    selectedIndex: $cam.shutterIndex,
                    tagLabel: "SS",
                    readoutValue: cam.isAutoShutter ? "A·\(cam.liveShutterText)" : CameraEngine.shutterTable[cam.shutterIndex].label,
                    isLockedOrManual: !cam.isAutoShutter,
                    skin: skin,
                    onChanged: { _ in
                        cam.isAutoShutter = false
                        cam.applyExposureHardware()
                    },
                    onScrubbingChanged: { cam.isExposureWheelScrubbing = $0 }
                )
            case .iso:
                TopBrownRibbedRoller(
                    items: CameraEngine.isoTable.map { "\(Int($0))" },
                    selectedIndex: $cam.isoIndex,
                    tagLabel: "ISO",
                    readoutValue: cam.isAutoISO ? "A·\(cam.liveISOText)" : "\(Int(CameraEngine.isoTable[cam.isoIndex]))",
                    isLockedOrManual: !cam.isAutoISO,
                    skin: skin,
                    onChanged: { _ in
                        cam.isAutoISO = false
                        cam.applyExposureHardware()
                    },
                    onScrubbingChanged: { cam.isExposureWheelScrubbing = $0 }
                )
            case .wb:
                TopBrownRibbedRoller(
                    items: CameraEngine.wbTable.map { "\(Int($0))K" },
                    selectedIndex: $cam.wbIndex,
                    tagLabel: "WB",
                    readoutValue: cam.isAutoWB ? "AWB·\(cam.liveWBText)" : "\(Int(CameraEngine.wbTable[cam.wbIndex]))K",
                    isLockedOrManual: !cam.isAutoWB,
                    skin: skin,
                    onChanged: { _ in
                        cam.isAutoWB = false
                        cam.applyWhiteBalanceHardware()
                    },
                    onScrubbingChanged: { _ in }
                )
            case .ev:
                TopBrownRibbedRoller(
                    items: CameraEngine.evTable.map { String(format: "%+.1f", $0) },
                    selectedIndex: $cam.camEVIndex,
                    tagLabel: "EV",
                    readoutValue: String(format: "%+.1f EV", CameraEngine.evTable[cam.camEVIndex]),
                    isLockedOrManual: cam.camEVIndex != 9,
                    skin: skin,
                    onChanged: { _ in cam.applyExposureHardware() },
                    onScrubbingChanged: { cam.isExposureWheelScrubbing = $0 }
                )
            }
        } else {
            // 필카 노출계 모드: A 우선이면 조리개(F) 드럼, S 우선이면 셔터속도(SS) 드럼 직접 회전
            if cam.isAperturePriority {
                TopBrownRibbedRoller(
                    items: CameraEngine.apertureTable.map { CameraEngine.formatAperture($0) },
                    selectedIndex: $cam.meterApertureIndex,
                    tagLabel: "LOCK",
                    readoutValue: cam.solvedMeterApertureText,
                    isLockedOrManual: true,
                    skin: skin,
                    onChanged: { _ in
                        cam.persistSettings()
                        cam.recomputeLightMeter()
                    },
                    onScrubbingChanged: { _ in }
                )
            } else {
                TopBrownRibbedRoller(
                    items: CameraEngine.filmShutterTable.map { $0.label },
                    selectedIndex: $cam.meterShutterIndex,
                    tagLabel: "LOCK",
                    readoutValue: cam.solvedMeterShutterText,
                    isLockedOrManual: true,
                    skin: skin,
                    onChanged: { _ in cam.recomputeLightMeter() },
                    onScrubbingChanged: { _ in }
                )
            }
        }
    }

    // MARK: - 2. 음각 수동 컨트롤 스트립 (☰ 버튼 토글)
    private var recessedManualDrawerStrip: some View {
        let skin = cam.skin
        return ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 6) {
                if cam.workMode == .camera {
                    ForEach([TopDrumTarget.shutter, .iso, .wb]) { target in
                        let selected = (cam.topDrumTarget == target)
                        Button(action: {
                            HapticManager.shared.rollerTick(major: false)
                            cam.topDrumTarget = target
                        }) {
                            Text(drumChipTitle(target))
                                .font(.system(size: 10.5, weight: .heavy, design: .monospaced))
                                .foregroundColor(selected ? .black : ChassisSkin.counterCream)
                                .padding(.horizontal, 10)
                                .padding(.vertical, 6)
                                .background(Capsule().fill(selected ? ChassisSkin.shutterYellowTop : Color.black.opacity(0.38)))
                        }
                    }

                    // RAW 스위치
                    drawerChip(
                        label: (cam.captureRAW && cam.rawSupportedOnCurrentLens) ? "RAW ●" : "HEIF",
                        active: cam.captureRAW && cam.rawSupportedOnCurrentLens
                    ) {
                        HapticManager.shared.switchClack()
                        cam.captureRAW.toggle()
                    }
                } else {
                    // 노출계 모드: 측광 방식 전환 · 멀티스팟 초기화 · 수동 카메라 값 복사
                    drawerChip(label: cam.meteringPattern.badgeLabel, active: true) {
                        cam.cycleMeteringPattern()
                    }

                    if cam.meteringPattern == .multiSpot && !cam.multiSpotPins.isEmpty {
                        drawerChip(label: "CLR(\(cam.multiSpotPins.count))", active: false) {
                            cam.clearMeterSpots()
                        }
                    }

                    drawerChip(label: "→ CAM 적용", active: false) {
                        cam.syncMeterToCameraMode()
                    }
                }

                // 공통: 지브라(///) · 피킹 · 플래시 · 바디 스킨 전환
                drawerChip(label: "/// \(cam.zebraMode.rawValue)", active: cam.zebraMode != .off) {
                    HapticManager.shared.switchClack()
                    cam.zebraMode = cam.zebraMode.next()
                }

                drawerChip(label: "PEAK \(cam.peakingMode.rawValue)", active: cam.peakingMode != .off) {
                    HapticManager.shared.switchClack()
                    cam.peakingMode = cam.peakingMode.next()
                }

                drawerChip(label: cam.torchOn ? "⚡ ON" : "⚡", active: cam.torchOn) {
                    cam.toggleTorch()
                }

                drawerChip(label: "🎨 \(cam.skin.rawValue)", active: false) {
                    cam.cycleSkin()
                }
            }
            .padding(.horizontal, 8)
            .padding(.vertical, 5)
        }
        .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(skin.socketWell))
    }

    private func drumChipTitle(_ target: TopDrumTarget) -> String {
        switch target {
        case .shutter: return "SS \(cam.isAutoShutter ? cam.liveShutterText : CameraEngine.shutterTable[cam.shutterIndex].label)"
        case .iso: return "ISO \(cam.isAutoISO ? cam.liveISOText : "\(Int(CameraEngine.isoTable[cam.isoIndex]))")"
        case .wb: return cam.isAutoWB ? "AWB" : "\(Int(CameraEngine.wbTable[cam.wbIndex]))K"
        case .ev: return String(format: "%+.1f", CameraEngine.evTable[cam.camEVIndex])
        }
    }

    private func drawerChip(label: String, active: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(label)
                .font(.system(size: 10.5, weight: .heavy, design: .monospaced))
                .foregroundColor(active ? ChassisSkin.shutterYellowTop : ChassisSkin.counterCream.opacity(0.72))
                .padding(.horizontal, 9)
                .padding(.vertical, 6)
                .background(Capsule().fill(Color.black.opacity(0.38)))
                .overlay(Capsule().stroke(active ? ChassisSkin.shutterYellowTop.opacity(0.45) : Color.clear, lineWidth: 0.8))
        }
    }

    // MARK: - 3. 정중앙 음각 액자형 4:3 뷰파인더 (!Camera 클린 프레임 + 기계식 노출계 HUD)
    private var recessedViewfinderBezel: some View {
        let skin = cam.skin
        return ZStack {
            // 바디 안쪽으로 깊이 파인 어두운 액자형 베젤 홈
            RoundedRectangle(cornerRadius: 24, style: .continuous)
                .fill(skin.socketWell)
                .overlay(
                    RoundedRectangle(cornerRadius: 24, style: .continuous)
                        .stroke(Color.black.opacity(0.75), lineWidth: 2)
                )

            GeometryReader { geo in
                ZStack {
                    // 60fps 네이티브 카메라 뷰 + 두 손가락 연속 줌 + 볼륨 셔터
                    CameraPreviewView(
                        session: cam.session,
                        onTap: { devPt, uiPt in cam.handleViewfinderTap(devicePoint: devPt, uiPoint: uiPt) },
                        onLongPress: { devPt, uiPt in cam.handleViewfinderLongPress(devicePoint: devPt, uiPoint: uiPt) },
                        onPinch: { scale, state in
                            if state == .began {
                                pinchBaseMM = cam.focalLengthMM
                            } else if state == .changed {
                                cam.setContinuousFocalLength(mm: pinchBaseMM * Double(scale))
                            }
                        },
                        onHardwareShutter: { cam.triggerPrimaryButton() }
                    )

                    // 60fps Metal 지브라(///) + 포커스 피킹 + 2.6x 광학 루페
                    MetalAssistOverlayView(
                        renderer: cam.assistRenderer,
                        zebraActive: cam.shouldRenderZebra,
                        zebraThreshold: cam.currentZebraThreshold,
                        peakingActive: cam.shouldRenderPeaking,
                        peakingThreshold: 0.16,
                        loupeActive: cam.shouldRenderLoupe,
                        targetPoint: cam.targetUIPoint
                    )
                    .allowsHitTesting(false)

                    // 미세 삼분할선 & 중앙 수평계
                    if cam.showHorizonAndGrid {
                        Path { path in
                            let w = geo.size.width
                            let h = geo.size.height
                            for i in 1...2 {
                                let x = w * CGFloat(i) / 3.0
                                let y = h * CGFloat(i) / 3.0
                                path.move(to: CGPoint(x: x, y: 0))
                                path.addLine(to: CGPoint(x: x, y: h))
                                path.move(to: CGPoint(x: 0, y: y))
                                path.addLine(to: CGPoint(x: w, y: y))
                            }
                        }
                        .stroke(Color.white.opacity(0.14), lineWidth: 0.6)
                        .allowsHitTesting(false)

                        let levelOK = abs(cam.rollDegrees) <= 0.65
                        Rectangle()
                            .fill(levelOK ? ChassisSkin.shutterYellowTop : Color.white.opacity(0.38))
                            .frame(width: 40, height: levelOK ? 1.8 : 0.9)
                            .rotationEffect(.degrees(-cam.rollDegrees))
                            .allowsHitTesting(false)
                    }

                    // 클릭 스팟 / 초점 타깃 포인트
                    if cam.hasCustomTarget && !cam.shouldRenderLoupe && !(cam.workMode == .lightMeter && cam.meteringPattern == .multiSpot) {
                        ZStack {
                            RoundedRectangle(cornerRadius: 6)
                                .stroke(cam.isAEAFHardwareLocked ? ChassisSkin.switchOrangeTop : ChassisSkin.shutterYellowTop, lineWidth: 1.4)
                                .frame(width: 34, height: 34)
                            Circle()
                                .fill(ChassisSkin.switchOrangeTop)
                                .frame(width: 4, height: 4)
                        }
                        .position(
                            x: cam.targetUIPoint.x * geo.size.width,
                            y: cam.targetUIPoint.y * geo.size.height
                        )
                        .allowsHitTesting(false)
                    }

                    // 멀티 스팟 번호 핀 (① ~ ⑧)
                    if cam.workMode == .lightMeter && cam.meteringPattern == .multiSpot {
                        ForEach(cam.multiSpotPins) { pin in
                            Text("\(pin.index)")
                                .font(.system(size: 10, weight: .black, design: .monospaced))
                                .foregroundColor(.black)
                                .frame(width: 19, height: 19)
                                .background(Circle().fill(ChassisSkin.shutterYellowTop))
                                .position(
                                    x: pin.uiPoint.x * geo.size.width,
                                    y: pin.uiPoint.y * geo.size.height
                                )
                                .allowsHitTesting(false)
                        }
                    }

                    // 필카 노출계 모드: !Camera 테마 기계식 2구 드럼 계기창
                    if cam.workMode == .lightMeter {
                        VStack {
                            SkeuomorphicMeterGaugeHUD(
                                apertureText: cam.solvedMeterApertureText,
                                shutterText: cam.solvedMeterShutterText,
                                isAperturePriority: cam.isAperturePriority,
                                isHeld: cam.isMeterHeld,
                                evBias: CameraEngine.evTable[cam.meterEVIndex],
                                residualEV: cam.solvedMeterResidualEV,
                                filmBadge: "\(cam.filmEmulsion.shortCode)·EI\(cam.effectiveFilmEI)",
                                limitWarning: cam.meterLimitWarning,
                                skin: skin,
                                onTogglePriority: {
                                    HapticManager.shared.switchClack()
                                    cam.isAperturePriority.toggle()
                                    cam.recomputeLightMeter()
                                }
                            )
                            .padding(.horizontal, 10)
                            .padding(.top, 10)
                            Spacer()
                        }
                    } else if !cam.isAutoFocus || cam.isFocusWheelScrubbing {
                        // 수동 초점 조작 중일 때만 상단에 살짝 뜨는 4단 존 포커싱 스냅 알약 (길게 눌러 영점 저장)
                        VStack {
                            zoneFocusFloatingPills
                                .padding(.top, 10)
                            Spacer()
                        }
                    }

                    // 하단 미니멀 순정 배율 링 (.5 · 1x(24/28/35) · 2 · 5) + 현재 mm 표시
                    VStack {
                        Spacer()
                        nativeFocalSelectorCapsule
                            .padding(.bottom, 9)
                    }

                    // 토스트 메시지
                    if !cam.toastMessage.isEmpty {
                        VStack {
                            Spacer()
                            Text(cam.toastMessage)
                                .font(.system(size: 10.5, weight: .heavy, design: .monospaced))
                                .foregroundColor(ChassisSkin.counterCream)
                                .padding(.horizontal, 11)
                                .padding(.vertical, 5)
                                .background(Capsule().fill(Color.black.opacity(0.78)))
                                .padding(.bottom, 46)
                        }
                        .allowsHitTesting(false)
                    }

                    if cam.shutterFlash {
                        Color.black.opacity(0.85).allowsHitTesting(false)
                    }
                }
                .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
            }
            .padding(6)
        }
        .aspectRatio(3.0 / 4.0, contentMode: .fit)
    }

    private var zoneFocusFloatingPills: some View {
        let zones = ["0.3m", "1.0m", "2.5m", "∞"]
        return HStack(spacing: 5) {
            ForEach(0..<4, id: \.self) { idx in
                let active = (!cam.isAutoFocus && cam.activeZoneSlot == idx)
                Text(zones[idx])
                    .font(.system(size: 10, weight: .black, design: .monospaced))
                    .foregroundColor(active ? .black : ChassisSkin.counterCream)
                    .padding(.horizontal, 9)
                    .padding(.vertical, 4.5)
                    .background(Capsule().fill(active ? ChassisSkin.shutterYellowTop : Color.black.opacity(0.65)))
                    .onTapGesture { cam.selectZonePreset(idx) }
                    .onLongPressGesture(minimumDuration: 0.5) { cam.calibrateZonePreset(idx) }
            }
            Button(action: {
                HapticManager.shared.switchClack()
                cam.activeZoneSlot = nil
                cam.isAutoFocus = true
                cam.applyFocusHardware()
            }) {
                Text("AF")
                    .font(.system(size: 10, weight: .black, design: .monospaced))
                    .foregroundColor(.black)
                    .padding(.horizontal, 9)
                    .padding(.vertical, 4.5)
                    .background(Capsule().fill(ChassisSkin.counterCream))
            }
        }
    }

    private var nativeFocalSelectorCapsule: some View {
        let mm = cam.focalLengthMM
        let is05 = mm < 23.8
        let is1x = mm >= 23.8 && mm < 45.0
        let is2x = mm >= 45.0 && mm < 118.0
        let is5x = mm >= 118.0

        return HStack(spacing: 6) {
            focalDot(title: ".5", active: is05) { cam.tapZoomPreset(".5") }
            focalDot(title: is1x ? "\(Int(round(mm)))mm" : "1×", active: is1x) { cam.tapZoomPreset("1x") }
            focalDot(title: is2x ? "\(Int(round(mm)))mm" : "2", active: is2x) { cam.tapZoomPreset("2") }
            focalDot(title: is5x ? "\(Int(round(mm)))mm" : "5", active: is5x) { cam.tapZoomPreset("5") }
        }
        .padding(.horizontal, 7)
        .padding(.vertical, 4)
        .background(Capsule().fill(Color.black.opacity(0.56)))
    }

    private func focalDot(title: String, active: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(title)
                .font(.system(size: 10, weight: .black, design: .monospaced))
                .foregroundColor(active ? ChassisSkin.shutterYellowTop : ChassisSkin.counterCream.opacity(0.85))
                .padding(.horizontal, active ? 8 : 6)
                .padding(.vertical, 4)
                .background(Capsule().fill(active ? Color.white.opacity(0.16) : Color.clear))
        }
    }

    // MARK: - 4. 하단 물리 조작부 (좌측 +/- & 원형 창 + 중앙 노란 + 셔터 + 우측 파란 세로 엄지 롤러)
    private var bottomHardwareDeck: some View {
        let skin = cam.skin
        return HStack(alignment: .center, spacing: 14) {
            // 좌하단 세로 2구: 위쪽 네모 '+/-' 노출 보정 버튼 + 아래쪽 원형 프리뷰/필름 창
            VStack(spacing: 8) {
                recessedPlusMinusButton(skin: skin)
                circularPortWindow(skin: skin)
            }
            .frame(width: 62)

            Spacer()

            // 하단 정중앙 노란색 '+' 대구경 셔터 / 노출계 HOLD 물리 버튼
            YellowCrossShutterButton(
                isMeterMode: cam.workMode == .lightMeter,
                isHeldLocked: cam.isMeterHeld,
                skin: skin
            ) {
                cam.triggerPrimaryButton()
            }

            Spacer()

            // 우하단 파란색 세로 엄지 롤러 (카메라: MF 초점+루페+피킹 / 노출계: -3~+3 EV 보정)
            if cam.workMode == .camera {
                RightBlueVerticalThumbRoller(
                    items: CameraEngine.focusTable.map { String(format: "%.2f", $0) },
                    selectedIndex: $cam.focusIndex,
                    topCaption: cam.isAutoFocus ? "AF" : String(format: "MF %.2f", CameraEngine.focusTable[cam.focusIndex]),
                    skin: skin,
                    onChanged: { _ in
                        cam.activeZoneSlot = nil
                        cam.isAutoFocus = false
                        cam.applyFocusHardware()
                    },
                    onScrubbingChanged: { scrubbing in
                        if scrubbing && cam.isAutoFocus {
                            cam.isAutoFocus = false
                            cam.applyFocusHardware()
                        }
                        cam.setFocusScrubbing(scrubbing)
                    }
                )
                .frame(width: 62, height: 118)
            } else {
                RightBlueVerticalThumbRoller(
                    items: CameraEngine.evTable.map { String(format: "%+.1f", $0) },
                    selectedIndex: $cam.meterEVIndex,
                    topCaption: String(format: "%+.1f EV", CameraEngine.evTable[cam.meterEVIndex]),
                    skin: skin,
                    onChanged: { _ in cam.recomputeLightMeter() },
                    onScrubbingChanged: { cam.isExposureWheelScrubbing = $0 }
                )
                .frame(width: 62, height: 118)
            }
        }
        .frame(height: 122)
    }

    // 좌하단 네모 음각 '+/-' 버튼 (!Camera 좌하단 상단 부품)
    private func recessedPlusMinusButton(skin: ChassisSkin) -> some View {
        let currentEV = (cam.workMode == .camera)
            ? CameraEngine.evTable[cam.camEVIndex]
            : CameraEngine.evTable[cam.meterEVIndex]
        let isEVSelected = (cam.workMode == .camera && cam.topDrumTarget == .ev) || (abs(currentEV) > 0.05)

        return ZStack {
            RoundedRectangle(cornerRadius: 13, style: .continuous)
                .fill(skin.socketWell)
                .frame(width: 54, height: 46)

            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .fill(
                    LinearGradient(
                        colors: [skin.raisedCapTop, skin.raisedCapBottom],
                        startPoint: .top,
                        endPoint: .bottom
                    )
                )
                .frame(width: 46, height: 38)
                .overlay(
                    RoundedRectangle(cornerRadius: 10, style: .continuous)
                        .stroke(isEVSelected ? ChassisSkin.shutterYellowTop.opacity(0.75) : skin.rimHighlight, lineWidth: 1)
                )

            Text(abs(currentEV) > 0.05 ? String(format: "%+.1f", currentEV) : "+/-")
                .font(.system(size: abs(currentEV) > 0.05 ? 11 : 13, weight: .black, design: .monospaced))
                .foregroundColor(abs(currentEV) > 0.05 ? ChassisSkin.shutterYellowTop : skin.engravingInk)
        }
        .onTapGesture(count: 2) {
            HapticManager.shared.switchClack()
            if cam.workMode == .camera {
                cam.camEVIndex = 9
                cam.applyExposureHardware()
            } else {
                cam.meterEVIndex = 9
                cam.recomputeLightMeter()
            }
        }
        .onTapGesture {
            HapticManager.shared.rollerTick(major: true)
            if cam.workMode == .camera {
                cam.topDrumTarget = (cam.topDrumTarget == .ev) ? .shutter : .ev
            } else {
                cam.meterEVIndex = 9
                cam.recomputeLightMeter()
            }
        }
    }

    // 좌하단 원형 음각 유리 포트 (카메라: 최근 촬영 사진 / 노출계: 필름 카트리지 확인창)
    private func circularPortWindow(skin: ChassisSkin) -> some View {
        Button(action: {
            HapticManager.shared.switchClack()
            if cam.workMode == .camera {
                if cam.lastPhotoThumbnail != nil {
                    showLastPhoto = true
                }
            } else {
                showFilmSheet = true
            }
        }) {
            ZStack {
                Circle()
                    .fill(skin.socketWell)
                    .frame(width: 58, height: 58)
                    .overlay(Circle().stroke(Color.black.opacity(0.65), lineWidth: 1.4))

                if cam.workMode == .camera {
                    if let thumb = cam.lastPhotoThumbnail {
                        Image(uiImage: thumb)
                            .resizable()
                            .scaledToFill()
                            .frame(width: 48, height: 48)
                            .clipShape(Circle())
                    } else {
                        Circle()
                            .fill(Color.black.opacity(0.45))
                            .frame(width: 48, height: 48)
                        Image(systemName: "photo")
                            .font(.system(size: 14, weight: .bold))
                            .foregroundColor(ChassisSkin.counterCream.opacity(0.45))
                    }
                } else {
                    // 클래식 필름 카메라 뒷면의 원형 필름 확인창 스타일
                    Circle()
                        .fill(
                            LinearGradient(
                                colors: [ChassisSkin.shutterYellowTop, ChassisSkin.switchOrangeBottom],
                                startPoint: .topLeading,
                                endPoint: .bottomTrailing
                            )
                        )
                        .frame(width: 48, height: 48)

                    VStack(spacing: 0) {
                        Text(cam.isFilmExpired ? "EXP" : cam.filmEmulsion.shortCode)
                            .font(.system(size: 8.5, weight: .black, design: .monospaced))
                        Text("\(cam.effectiveFilmEI)")
                            .font(.system(size: 12, weight: .black, design: .monospaced))
                    }
                    .foregroundColor(.black)
                }

                Circle()
                    .stroke(Color.white.opacity(0.22), lineWidth: 1)
                    .frame(width: 48, height: 48)
            }
        }
        .buttonStyle(.plain)
    }
}
