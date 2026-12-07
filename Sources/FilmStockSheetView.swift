import SwiftUI

struct FilmStockSheetView: View {
    @ObservedObject var cam: CameraEngine
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        let skin = cam.skin
        ZStack {
            LinearGradient(colors: [skin.bodyTop, skin.bodyBottom], startPoint: .top, endPoint: .bottom)
                .ignoresSafeArea()

            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    HStack {
                        Text("FILM CARTRIDGE")
                            .font(.system(size: 14, weight: .black, design: .monospaced))
                            .foregroundColor(ChassisSkin.shutterYellowTop)
                        Spacer()
                        Button(action: {
                            cam.persistSettings()
                            cam.recomputeLightMeter()
                            dismiss()
                        }) {
                            Text("DONE")
                                .font(.system(size: 12, weight: .black, design: .monospaced))
                                .foregroundColor(.black)
                                .padding(.horizontal, 14)
                                .padding(.vertical, 7)
                                .background(Capsule().fill(ChassisSkin.shutterYellowTop))
                        }
                    }

                    // 1. 필름 이름 자유 입력 & 8종 카트리지 버튼
                    VStack(alignment: .leading, spacing: 9) {
                        Text("STOCK NAME · 희귀/단종 필름 자유 입력")
                            .font(.system(size: 10.5, weight: .bold, design: .monospaced))
                            .foregroundColor(ChassisSkin.counterCream.opacity(0.8))

                        TextField("필름 이름 입력", text: $cam.filmName)
                            .font(.system(size: 15, weight: .bold, design: .monospaced))
                            .foregroundColor(ChassisSkin.counterCream)
                            .padding(10)
                            .background(RoundedRectangle(cornerRadius: 10).fill(Color.black.opacity(0.45)))
                            .onSubmit { cam.persistSettings() }

                        ScrollView(.horizontal, showsIndicators: false) {
                            HStack(spacing: 6) {
                                ForEach(FilmQuickPreset.presets) { p in
                                    let active = (cam.filmName == p.name)
                                    Button(action: {
                                        HapticManager.shared.rollerTick(major: false)
                                        cam.filmName = p.name
                                        cam.filmEmulsion = p.emulsion
                                        if let idx = CameraEngine.filmISOTable.firstIndex(of: p.iso) {
                                            cam.filmISOIndex = idx
                                        }
                                        cam.persistSettings()
                                        cam.recomputeLightMeter()
                                    }) {
                                        Text(p.name)
                                            .font(.system(size: 11.5, weight: .heavy, design: .monospaced))
                                            .foregroundColor(active ? .black : ChassisSkin.counterCream)
                                            .padding(.horizontal, 11)
                                            .padding(.vertical, 7)
                                            .background(
                                                RoundedRectangle(cornerRadius: 8)
                                                    .fill(active ? ChassisSkin.shutterYellowTop : Color.black.opacity(0.35))
                                            )
                                    }
                                }
                            }
                        }
                    }
                    .padding(12)
                    .background(RoundedRectangle(cornerRadius: 16).fill(skin.socketWell))

                    // 2. 4대 유제 & BOX ISO
                    VStack(alignment: .leading, spacing: 10) {
                        Text("EMULSION & BOX ISO")
                            .font(.system(size: 10.5, weight: .bold, design: .monospaced))
                            .foregroundColor(ChassisSkin.counterCream.opacity(0.8))

                        LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], spacing: 7) {
                            ForEach(EmulsionType.allCases) { em in
                                let active = (cam.filmEmulsion == em)
                                Button(action: {
                                    HapticManager.shared.rollerTick(major: false)
                                    cam.filmEmulsion = em
                                    cam.persistSettings()
                                    cam.recomputeLightMeter()
                                }) {
                                    Text(em.rawValue)
                                        .font(.system(size: 11.5, weight: .bold))
                                        .foregroundColor(active ? .black : ChassisSkin.counterCream)
                                        .frame(maxWidth: .infinity)
                                        .padding(.vertical, 9)
                                        .background(
                                            RoundedRectangle(cornerRadius: 9)
                                                .fill(active ? ChassisSkin.shutterYellowTop : Color.black.opacity(0.35))
                                        )
                                }
                            }
                        }

                        ScrollView(.horizontal, showsIndicators: false) {
                            HStack(spacing: 6) {
                                ForEach(0..<CameraEngine.filmISOTable.count, id: \.self) { idx in
                                    let val = CameraEngine.filmISOTable[idx]
                                    let active = (cam.filmISOIndex == idx)
                                    Button(action: {
                                        HapticManager.shared.rollerTick(major: false)
                                        cam.filmISOIndex = idx
                                        cam.persistSettings()
                                        cam.recomputeLightMeter()
                                    }) {
                                        Text("ISO \(val)")
                                            .font(.system(size: 12, weight: .heavy, design: .monospaced))
                                            .foregroundColor(active ? .black : ChassisSkin.counterCream)
                                            .padding(.horizontal, 11)
                                            .padding(.vertical, 7)
                                            .background(
                                                RoundedRectangle(cornerRadius: 8)
                                                    .fill(active ? ChassisSkin.counterCream : Color.black.opacity(0.35))
                                            )
                                    }
                                }
                            }
                        }
                    }
                    .padding(12)
                    .background(RoundedRectangle(cornerRadius: 16).fill(skin.socketWell))

                    // 3. 유통기한 경과 필름 인지 및 자동 노화 보정
                    VStack(alignment: .leading, spacing: 10) {
                        Toggle(isOn: Binding(
                            get: { cam.isFilmExpired },
                            set: { v in
                                HapticManager.shared.switchClack()
                                cam.isFilmExpired = v
                                cam.persistSettings()
                                cam.recomputeLightMeter()
                            }
                        )) {
                            Text("EXPIRED FILM · 유통기한 경과 보정")
                                .font(.system(size: 12, weight: .heavy, design: .monospaced))
                                .foregroundColor(ChassisSkin.shutterYellowTop)
                        }
                        .tint(ChassisSkin.switchOrangeTop)

                        if cam.isFilmExpired {
                            HStack(spacing: 8) {
                                Button("-5Y") {
                                    cam.filmExpiryYear = max(1975, cam.filmExpiryYear - 5)
                                    cam.persistSettings()
                                    cam.recomputeLightMeter()
                                }
                                .font(.system(size: 12, weight: .black, design: .monospaced))
                                .foregroundColor(ChassisSkin.counterCream)
                                .padding(.horizontal, 10)
                                .padding(.vertical, 6)
                                .background(RoundedRectangle(cornerRadius: 7).fill(Color.black.opacity(0.4)))

                                Button("-1Y") {
                                    cam.filmExpiryYear = max(1975, cam.filmExpiryYear - 1)
                                    cam.persistSettings()
                                    cam.recomputeLightMeter()
                                }
                                .font(.system(size: 12, weight: .black, design: .monospaced))
                                .foregroundColor(ChassisSkin.counterCream)
                                .padding(.horizontal, 10)
                                .padding(.vertical, 6)
                                .background(RoundedRectangle(cornerRadius: 7).fill(Color.black.opacity(0.4)))

                                Spacer()
                                Text("\(String(cam.filmExpiryYear))년")
                                    .font(.system(size: 16, weight: .black, design: .monospaced))
                                    .foregroundColor(ChassisSkin.switchOrangeTop)
                                Spacer()

                                Button("+1Y") {
                                    cam.filmExpiryYear = min(2025, cam.filmExpiryYear + 1)
                                    cam.persistSettings()
                                    cam.recomputeLightMeter()
                                }
                                .font(.system(size: 12, weight: .black, design: .monospaced))
                                .foregroundColor(ChassisSkin.counterCream)
                                .padding(.horizontal, 10)
                                .padding(.vertical, 6)
                                .background(RoundedRectangle(cornerRadius: 7).fill(Color.black.opacity(0.4)))
                            }

                            HStack(spacing: 6) {
                                ForEach(StorageCondition.allCases) { st in
                                    let active = (cam.filmStorage == st)
                                    Button(action: {
                                        cam.filmStorage = st
                                        cam.persistSettings()
                                        cam.recomputeLightMeter()
                                    }) {
                                        Text("\(st.label) 보관")
                                            .font(.system(size: 12, weight: .bold))
                                            .foregroundColor(active ? .black : ChassisSkin.counterCream)
                                            .frame(maxWidth: .infinity)
                                            .padding(.vertical, 8)
                                            .background(
                                                RoundedRectangle(cornerRadius: 8)
                                                    .fill(active ? ChassisSkin.switchOrangeTop : Color.black.opacity(0.35))
                                            )
                                    }
                                }
                            }

                            Text("\(cam.expiryNote) → 실효 EI \(cam.effectiveFilmEI)")
                                .font(.system(size: 11.5, weight: .bold, design: .monospaced))
                                .foregroundColor(ChassisSkin.shutterYellowTop)
                                .padding(9)
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .background(RoundedRectangle(cornerRadius: 8).fill(Color.black.opacity(0.45)))
                        }
                    }
                    .padding(12)
                    .background(RoundedRectangle(cornerRadius: 16).fill(skin.socketWell))
                }
                .padding(16)
            }
        }
    }
}

struct LastPhotoQuickLookView: View {
    let image: UIImage
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        ZStack(alignment: .topTrailing) {
            Color.black.ignoresSafeArea()
            Image(uiImage: image)
                .resizable()
                .scaledToFit()
                .padding(12)
            Button(action: { dismiss() }) {
                Image(systemName: "xmark.circle.fill")
                    .font(.system(size: 28))
                    .foregroundColor(.white.opacity(0.85))
                    .padding(20)
            }
        }
    }
}
