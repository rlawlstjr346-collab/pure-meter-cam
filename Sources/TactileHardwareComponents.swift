import SwiftUI

// MARK: - 1. 상단 정중앙 갈색 고무 골 가로 드럼 롤러 (!Camera 상단 중앙 롤러)
struct TopBrownRibbedRoller: View {
    let items: [String]
    @Binding var selectedIndex: Int
    let tagLabel: String
    let readoutValue: String
    let isLockedOrManual: Bool
    let skin: ChassisSkin
    let onChanged: (Int) -> Void
    let onScrubbingChanged: (Bool) -> Void

    @State private var dragStartIndex: Int? = nil
    @State private var phaseShift: CGFloat = 0

    var body: some View {
        VStack(spacing: 4) {
            // 상단 소형 기계식 음각 표시창 (현재 롤러 항목 & 값)
            HStack(spacing: 6) {
                Circle()
                    .fill(isLockedOrManual ? ChassisSkin.switchOrangeTop : Color.white.opacity(0.25))
                    .frame(width: 5, height: 5)
                Text(tagLabel)
                    .font(.system(size: 9.5, weight: .black, design: .monospaced))
                    .foregroundColor(ChassisSkin.shutterYellowTop)
                Text(readoutValue)
                    .font(.system(size: 11, weight: .heavy, design: .monospaced))
                    .foregroundColor(ChassisSkin.counterCream)
                    .lineLimit(1)
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 2.5)
            .background(Capsule().fill(skin.socketWell))
            .overlay(Capsule().stroke(Color.white.opacity(0.08), lineWidth: 0.8))

            // 깊은 소켓 홈 안에 박힌 두툼한 갈색 고무 골 드럼 롤러
            GeometryReader { geo in
                let w = geo.size.width
                let h = geo.size.height
                let ribCount = 13

                ZStack {
                    // 외곽 음각 소켓 홈
                    RoundedRectangle(cornerRadius: 15, style: .continuous)
                        .fill(skin.socketWell)
                        .overlay(
                            RoundedRectangle(cornerRadius: 15, style: .continuous)
                                .stroke(Color.black.opacity(0.65), lineWidth: 1.5)
                        )

                    // 내부 갈색 고무 원통 본체
                    ZStack {
                        RoundedRectangle(cornerRadius: 11, style: .continuous)
                            .fill(
                                LinearGradient(
                                    colors: [
                                        ChassisSkin.brownRollerRidge,
                                        ChassisSkin.brownRollerBase,
                                        ChassisSkin.brownRollerGroove
                                    ],
                                    startPoint: .top,
                                    endPoint: .bottom
                                )
                            )

                        // 드래그에 맞춰 원통 곡률을 따라 실제로 회전하는 세로 고무 골(Ribs)
                        ForEach(0..<ribCount, id: \.self) { i in
                            let baseNorm = (CGFloat(i) + phaseShift.truncatingRemainder(dividingBy: 1.0)) / CGFloat(ribCount)
                            let wrapped = baseNorm < 0 ? baseNorm + 1.0 : (baseNorm > 1.0 ? baseNorm - 1.0 : baseNorm)
                            let angle = (wrapped - 0.5) * .pi * 0.90
                            let xPos = (w - 12) * 0.5 + sin(angle) * ((w - 20) * 0.49)
                            let depth = max(0.15, cos(angle))

                            HStack(spacing: 0) {
                                Rectangle()
                                    .fill(ChassisSkin.brownRollerGroove.opacity(0.88))
                                    .frame(width: 2.2 * depth)
                                Rectangle()
                                    .fill(ChassisSkin.brownRollerRidge.opacity(Double(0.45 + 0.55 * depth)))
                                    .frame(width: 2.8 * depth)
                            }
                            .frame(height: h - 10)
                            .position(x: xPos + 6, y: h * 0.5)
                        }

                        // 좌우 원통 입체 암부 그라데이션 & 상단 스페큘러 하이라이트
                        HStack {
                            LinearGradient(colors: [Color.black.opacity(0.65), .clear], startPoint: .leading, endPoint: .trailing)
                                .frame(width: 22)
                            Spacer()
                            LinearGradient(colors: [.clear, Color.black.opacity(0.65)], startPoint: .leading, endPoint: .trailing)
                                .frame(width: 22)
                        }
                        .clipShape(RoundedRectangle(cornerRadius: 11, style: .continuous))

                        RoundedRectangle(cornerRadius: 11, style: .continuous)
                            .stroke(Color.white.opacity(0.14), lineWidth: 0.8)
                    }
                    .padding(4)
                }
                .contentShape(Rectangle())
                .gesture(
                    DragGesture(minimumDistance: 1)
                        .onChanged { val in
                            if dragStartIndex == nil {
                                dragStartIndex = selectedIndex
                                onScrubbingChanged(true)
                            }
                            phaseShift = val.translation.width / 16.0
                            guard let start = dragStartIndex, !items.isEmpty else { return }
                            let step = Int(round(-val.translation.width / 14.0))
                            let next = max(0, min(items.count - 1, start + step))
                            if next != selectedIndex {
                                selectedIndex = next
                                HapticManager.shared.rollerTick(major: next % 3 == 0)
                                onChanged(next)
                            }
                        }
                        .onEnded { _ in
                            dragStartIndex = nil
                            onScrubbingChanged(false)
                        }
                )
            }
            .frame(height: 48)
        }
    }
}

// MARK: - 2. 우하단 파란색 세로 엄지 롤러 (!Camera 우하단 시그니처 블루 휠)
struct RightBlueVerticalThumbRoller: View {
    let items: [String]
    @Binding var selectedIndex: Int
    let topCaption: String
    let skin: ChassisSkin
    let onChanged: (Int) -> Void
    let onScrubbingChanged: (Bool) -> Void

    @State private var dragStartIndex: Int? = nil
    @State private var verticalPhase: CGFloat = 0

    var body: some View {
        VStack(spacing: 4) {
            Text(topCaption)
                .font(.system(size: 9.5, weight: .black, design: .monospaced))
                .foregroundColor(skin.engravingInk.opacity(0.85))
                .lineLimit(1)

            GeometryReader { geo in
                let w = geo.size.width
                let h = geo.size.height
                let ribCount = 11

                ZStack {
                    // 세로 음각 소켓 하우징
                    RoundedRectangle(cornerRadius: 18, style: .continuous)
                        .fill(skin.socketWell)
                        .overlay(
                            RoundedRectangle(cornerRadius: 18, style: .continuous)
                                .stroke(Color.black.opacity(0.7), lineWidth: 1.5)
                        )

                    // 내부 코발트 블루 세로 롤러 본체
                    ZStack {
                        RoundedRectangle(cornerRadius: 13, style: .continuous)
                            .fill(
                                LinearGradient(
                                    colors: [
                                        ChassisSkin.blueRollerRidge,
                                        ChassisSkin.blueRollerBase,
                                        ChassisSkin.blueRollerGroove
                                    ],
                                    startPoint: .leading,
                                    endPoint: .trailing
                                )
                            )

                        // 위아래 엄지 드래그에 맞춰 원통 회전하는 가로 고무 골(Ribs)
                        ForEach(0..<ribCount, id: \.self) { i in
                            let baseNorm = (CGFloat(i) + verticalPhase.truncatingRemainder(dividingBy: 1.0)) / CGFloat(ribCount)
                            let wrapped = baseNorm < 0 ? baseNorm + 1.0 : (baseNorm > 1.0 ? baseNorm - 1.0 : baseNorm)
                            let angle = (wrapped - 0.5) * .pi * 0.90
                            let yPos = (h - 12) * 0.5 + sin(angle) * ((h - 20) * 0.49)
                            let depth = max(0.15, cos(angle))

                            VStack(spacing: 0) {
                                Rectangle()
                                    .fill(ChassisSkin.blueRollerGroove.opacity(0.90))
                                    .frame(height: 2.2 * depth)
                                Rectangle()
                                    .fill(ChassisSkin.blueRollerRidge.opacity(Double(0.45 + 0.55 * depth)))
                                    .frame(height: 2.8 * depth)
                            }
                            .frame(width: w - 12)
                            .position(x: w * 0.5, y: yPos + 6)
                        }

                        // 상하 원통 곡률 그림자
                        VStack {
                            LinearGradient(colors: [Color.black.opacity(0.68), .clear], startPoint: .top, endPoint: .bottom)
                                .frame(height: 20)
                            Spacer()
                            LinearGradient(colors: [.clear, Color.black.opacity(0.68)], startPoint: .top, endPoint: .bottom)
                                .frame(height: 20)
                        }
                        .clipShape(RoundedRectangle(cornerRadius: 13, style: .continuous))

                        RoundedRectangle(cornerRadius: 13, style: .continuous)
                            .stroke(Color.white.opacity(0.20), lineWidth: 0.9)
                    }
                    .padding(5)
                }
                .contentShape(Rectangle())
                .gesture(
                    DragGesture(minimumDistance: 1)
                        .onChanged { val in
                            if dragStartIndex == nil {
                                dragStartIndex = selectedIndex
                                onScrubbingChanged(true)
                            }
                            verticalPhase = val.translation.height / 15.0
                            guard let start = dragStartIndex, !items.isEmpty else { return }
                            // 위로 밀면 수치 증가(원거리/밝게), 아래로 당기면 감소(근접/어둡게)
                            let step = Int(round(-val.translation.height / 11.0))
                            let next = max(0, min(items.count - 1, start + step))
                            if next != selectedIndex {
                                selectedIndex = next
                                HapticManager.shared.rollerTick(major: next % 5 == 0)
                                onChanged(next)
                            }
                        }
                        .onEnded { _ in
                            dragStartIndex = nil
                            onScrubbingChanged(false)
                        }
                )
            }
        }
    }
}

// MARK: - 3. 우상단 주황색 세로 물리 슬라이드 토글 스위치 (CAM ▲ / ▼ MTR 전환)
struct TopRightOrangeVerticalSwitch: View {
    let isMeterMode: Bool
    let skin: ChassisSkin
    let onToggle: () -> Void

    var body: some View {
        Button(action: onToggle) {
            ZStack {
                // 세로 캡슐형 깊은 소켓 트랙
                Capsule()
                    .fill(skin.socketWell)
                    .frame(width: 44, height: 72)
                    .overlay(
                        Capsule().stroke(Color.black.opacity(0.65), lineWidth: 1.4)
                    )

                // 트랙 내부 각인 (위: 카메라 / 아래: 노출계)
                VStack {
                    Image(systemName: "camera.fill")
                        .font(.system(size: 9.5, weight: .bold))
                        .foregroundColor(ChassisSkin.counterCream.opacity(0.45))
                        .padding(.top, 9)
                    Spacer()
                    Image(systemName: "dial.medium.fill")
                        .font(.system(size: 10, weight: .bold))
                        .foregroundColor(ChassisSkin.shutterYellowTop.opacity(0.55))
                        .padding(.bottom, 9)
                }
                .frame(height: 72)

                // 실제 위아래로 슬라이드 이동하는 주황색 3D 물리 노브
                VStack {
                    if isMeterMode { Spacer() }
                    ZStack {
                        Capsule()
                            .fill(
                                LinearGradient(
                                    colors: [ChassisSkin.switchOrangeTop, ChassisSkin.switchOrangeBottom],
                                    startPoint: .top,
                                    endPoint: .bottom
                                )
                            )
                            .frame(width: 34, height: 36)
                            .shadow(color: .black.opacity(0.55), radius: 3, x: 0, y: 2)
                            .overlay(
                                Capsule().stroke(Color.white.opacity(0.28), lineWidth: 0.8)
                            )

                        VStack(spacing: 2.5) {
                            Text(isMeterMode ? "MTR" : "CAM")
                                .font(.system(size: 8.5, weight: .black, design: .monospaced))
                                .foregroundColor(.white)
                            HStack(spacing: 2) {
                                Rectangle().fill(Color.black.opacity(0.32)).frame(width: 12, height: 1.2)
                            }
                        }
                    }
                    if !isMeterMode { Spacer() }
                }
                .padding(.vertical, 5)
                .frame(width: 44, height: 72)
                .animation(.spring(response: 0.22, dampingFraction: 0.78), value: isMeterMode)
            }
        }
        .buttonStyle(.plain)
    }
}

// MARK: - 4. 좌상단 음각 원형 하드웨어 버튼 (!Camera 좌상단 2구 원형 버튼)
struct RecessedRoundHardwareButton: View {
    let symbolName: String?
    let textLabel: String?
    let isHighlighted: Bool
    let highlightColor: Color
    let skin: ChassisSkin
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            ZStack {
                Circle()
                    .fill(skin.socketWell)
                    .frame(width: 36, height: 36)

                Circle()
                    .fill(
                        LinearGradient(
                            colors: isHighlighted
                                ? [highlightColor, highlightColor.opacity(0.82)]
                                : [skin.raisedCapTop, skin.raisedCapBottom],
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        )
                    )
                    .frame(width: 30, height: 30)
                    .shadow(color: .black.opacity(0.45), radius: 2, x: 0, y: 1.5)
                    .overlay(
                        Circle().stroke(skin.rimHighlight, lineWidth: 0.8)
                    )

                if let sym = symbolName {
                    Image(systemName: sym)
                        .font(.system(size: 12, weight: .bold))
                        .foregroundColor(isHighlighted ? .black : skin.engravingInk)
                } else if let txt = textLabel {
                    Text(txt)
                        .font(.system(size: 12.5, weight: .black, design: .rounded))
                        .foregroundColor(isHighlighted ? .black : skin.engravingInk)
                }
            }
        }
        .buttonStyle(.plain)
    }
}

// MARK: - 5. 하단 정중앙 노란색 '+' 대구경 셔터 / 노출계 HOLD 잠금 버튼 (!Camera 시그니처 셔터)
struct YellowCrossShutterButton: View {
    let isMeterMode: Bool
    let isHeldLocked: Bool
    let skin: ChassisSkin
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            ZStack {
                // 바디 음각 원형 베젤 링
                Circle()
                    .fill(skin.socketWell)
                    .frame(width: 90, height: 90)
                    .overlay(
                        Circle().stroke(Color.black.opacity(0.65), lineWidth: 1.5)
                    )

                // 노란색 납작한 대구경 물리 버튼 캡
                Circle()
                    .fill(
                        LinearGradient(
                            colors: (isMeterMode && isHeldLocked)
                                ? [ChassisSkin.switchOrangeTop, ChassisSkin.switchOrangeBottom]
                                : [ChassisSkin.shutterYellowTop, ChassisSkin.shutterYellowBottom],
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        )
                    )
                    .frame(width: 76, height: 76)
                    .shadow(color: .black.opacity(0.5), radius: 3, x: 0, y: 2.5)
                    .overlay(
                        Circle().stroke(Color.white.opacity(0.32), lineWidth: 1.0)
                    )

                if !isMeterMode {
                    // !Camera 정중앙 '+' 십자 음각 각인
                    ZStack {
                        Capsule()
                            .fill(Color(red: 0.16, green: 0.13, blue: 0.06))
                            .frame(width: 16, height: 2.6)
                        Capsule()
                            .fill(Color(red: 0.16, green: 0.13, blue: 0.06))
                            .frame(width: 2.6, height: 16)
                    }
                } else {
                    // 동일 테마 필카 노출계 HOLD 물리 잠금 스탬프
                    VStack(spacing: 2) {
                        Image(systemName: isHeldLocked ? "lock.fill" : "scope")
                            .font(.system(size: 13, weight: .black))
                        Text(isHeldLocked ? "HOLD" : "METER")
                            .font(.system(size: 10.5, weight: .black, design: .monospaced))
                    }
                    .foregroundColor(isHeldLocked ? .white : Color(red: 0.16, green: 0.13, blue: 0.06))
                }
            }
        }
        .buttonStyle(PhysicalDepressButtonStyle())
    }
}

struct PhysicalDepressButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed ? 0.94 : 1.0)
            .brightness(configuration.isPressed ? -0.05 : 0.0)
            .animation(.easeOut(duration: 0.08), value: configuration.isPressed)
    }
}

// MARK: - 6. !Camera 테마 아날로그 기계식 노출계 2구 드럼 계기창 (노출계 모드 전용)
struct SkeuomorphicMeterGaugeHUD: View {
    let apertureText: String
    let shutterText: String
    let isAperturePriority: Bool
    let isHeld: Bool
    let evBias: Float
    let residualEV: Double
    let filmBadge: String
    let limitWarning: Bool
    let skin: ChassisSkin
    let onTogglePriority: () -> Void

    var body: some View {
        VStack(spacing: 5) {
            HStack(spacing: 8) {
                // 조리개 드럼 창 (A 우선일 때 노란 잠금 마크 점등)
                mechanicalDrumWindow(
                    title: "APERTURE",
                    value: apertureText,
                    isLockedPrimary: isAperturePriority,
                    isWarning: false
                )
                .onTapGesture { onTogglePriority() }

                // 셔터스피드 드럼 창 (S 우선일 때 노란 잠금 마크 점등)
                mechanicalDrumWindow(
                    title: "SHUTTER",
                    value: shutterText,
                    isLockedPrimary: !isAperturePriority,
                    isWarning: limitWarning
                )
                .onTapGesture { onTogglePriority() }

                // 우측 상태 스탬프 (HOLD 램프 & 필름 실효 감도)
                VStack(alignment: .trailing, spacing: 3) {
                    HStack(spacing: 4) {
                        Circle()
                            .fill(isHeld ? ChassisSkin.switchOrangeTop : ChassisSkin.shutterYellowTop)
                            .frame(width: 6, height: 6)
                        Text(isHeld ? "HOLD" : (isAperturePriority ? "A-PRI" : "S-PRI"))
                            .font(.system(size: 9.5, weight: .black, design: .monospaced))
                            .foregroundColor(isHeld ? ChassisSkin.switchOrangeTop : ChassisSkin.shutterYellowTop)
                    }
                    Text(filmBadge)
                        .font(.system(size: 10, weight: .bold, design: .monospaced))
                        .foregroundColor(ChassisSkin.counterCream.opacity(0.85))
                }
                .padding(.horizontal, 6)
            }

            // 하단 아날로그 -3 .. 0 .. +3 EV 물리 바늘 눈금창
            GeometryReader { geo in
                let w = geo.size.width
                let clamped = max(-3.0, min(3.0, Double(evBias) + residualEV * 0.35))
                let needleX = CGFloat((clamped + 3.0) / 6.0) * (w - 16) + 8

                ZStack(alignment: .leading) {
                    RoundedRectangle(cornerRadius: 5)
                        .fill(Color.black.opacity(0.65))
                        .overlay(
                            RoundedRectangle(cornerRadius: 5)
                                .stroke(Color.white.opacity(0.10), lineWidth: 0.7)
                        )

                    // 눈금자 (-3 ~ +3)
                    HStack(spacing: 0) {
                        ForEach([-3, -2, -1, 0, 1, 2, 3], id: \.self) { s in
                            Text(s > 0 ? "+\(s)" : "\(s)")
                                .font(.system(size: 8, weight: s == 0 ? .black : .semibold, design: .monospaced))
                                .foregroundColor(s == 0 ? ChassisSkin.shutterYellowTop : ChassisSkin.counterCream.opacity(0.6))
                                .frame(maxWidth: .infinity)
                        }
                    }

                    // 주황색 기계식 노출 지침 바늘
                    Capsule()
                        .fill(ChassisSkin.switchOrangeTop)
                        .frame(width: 3, height: 14)
                        .offset(x: needleX - 1.5)
                }
            }
            .frame(height: 16)
        }
        .padding(8)
        .background(
            RoundedRectangle(cornerRadius: 13, style: .continuous)
                .fill(Color(red: 0.10, green: 0.11, blue: 0.09).opacity(0.90))
                .overlay(
                    RoundedRectangle(cornerRadius: 13, style: .continuous)
                        .stroke(Color.white.opacity(0.14), lineWidth: 1)
                )
        )
        .shadow(color: .black.opacity(0.45), radius: 5, x: 0, y: 3)
    }

    private func mechanicalDrumWindow(title: String, value: String, isLockedPrimary: Bool, isWarning: Bool) -> some View {
        VStack(spacing: 1) {
            HStack(spacing: 3) {
                if isLockedPrimary {
                    Image(systemName: "lock.fill")
                        .font(.system(size: 7.5, weight: .black))
                        .foregroundColor(ChassisSkin.shutterYellowTop)
                }
                Text(title)
                    .font(.system(size: 7.5, weight: .bold, design: .monospaced))
                    .foregroundColor(ChassisSkin.counterCream.opacity(0.55))
            }
            Text(value)
                .font(.system(size: 16, weight: .black, design: .monospaced))
                .foregroundColor(isWarning ? ChassisSkin.switchOrangeTop : (isLockedPrimary ? ChassisSkin.shutterYellowTop : ChassisSkin.counterCream))
                .lineLimit(1)
                .minimumScaleFactor(0.75)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 4)
        .padding(.horizontal, 6)
        .background(
            RoundedRectangle(cornerRadius: 7, style: .continuous)
                .fill(Color.black.opacity(0.72))
                .overlay(
                    RoundedRectangle(cornerRadius: 7, style: .continuous)
                        .stroke(isLockedPrimary ? ChassisSkin.shutterYellowTop.opacity(0.55) : Color.white.opacity(0.10), lineWidth: 0.9)
                )
        )
    }
}
