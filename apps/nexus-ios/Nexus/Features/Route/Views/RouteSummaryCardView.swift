import SwiftUI

struct RouteSummaryCardView: View {
    let route: ResolvedRoute
    var savedMetadata: NexusSavedMetadata? = nil
    let onFitRoute: () -> Void
    let onEndGuidance: () -> Void
    var onChangeOrigin: (() -> Void)? = nil
    var onRecalculate: (() -> Void)? = nil
    /// 上部のつまみと見出しを下へ引いたときに1行の帯へ畳む（#269）。nil ならつまみを出さない。
    var onCollapse: (() -> Void)? = nil

    @Environment(\.dynamicTypeSize) private var typeSize
    private var row: AnyLayout {
        typeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: NexusTheme.spacing8))
            : AnyLayout(HStackLayout(spacing: NexusTheme.spacing12))
    }

    var body: some View {
        VStack(alignment: .leading, spacing: NexusTheme.spacing12) {
            if let savedMetadata {
                SavedContentBannerView(metadata: savedMetadata)
            }
            header
            row {
                Label("徒歩 \(RouteSummaryFormatter.formatWalkingDuration(seconds: route.totalEstimatedSeconds))（目安）",
                      systemImage: "figure.walk")
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel(RouteAccessibilityText.walkingDuration(route))
                Text(RouteSummaryFormatter.formatDistance(meters: route.totalDistanceMeters))
                    .accessibilityLabel(RouteAccessibilityText.distance(route))
            }
            .font(.subheadline.weight(.semibold))
            .monospacedDigit()

            if route.hasIndoorSteps {
                let floors = route.traversedFloorLabels.joined(separator: "、")
                Text(floors.isEmpty ? "屋内区間あり" : "屋内区間あり　\(floors)")
                    .font(.footnote)
                    .foregroundStyle(.primary)
            }
            if !route.outdoorSteps.isEmpty {
                RouteStepsSectionView(steps: route.outdoorSteps, routeID: route.requestID)
            }
            if onChangeOrigin != nil || onRecalculate != nil {
                row {
                    if let onChangeOrigin {
                        originButton("出発地を変更", action: onChangeOrigin)
                    }
                    if let onRecalculate {
                        originButton("現在地から再計算", action: onRecalculate)
                    }
                }
            }
            row {
                cardButton("全体を表示", action: onFitRoute)
                cardButton("案内を終了", role: .destructive, action: onEndGuidance)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(NexusTheme.spacing16)
        .nexusGlassCard()
    }

    /// 見出しと出発地。畳めるときは上につまみを出し、この部分を下へ引くと帯へ畳む（#269）。
    /// ステップ一覧のスクロールとぶつからないよう、引ける範囲はここだけにする。
    @ViewBuilder
    private var header: some View {
        let content = VStack(alignment: .leading, spacing: NexusTheme.spacing12) {
            if onCollapse != nil {
                RouteSummaryGrabber()
            }
            Text("\(route.destination.label)への経路")
                .font(.headline)
                .accessibilityAddTraits(.isHeader)
            if let name = route.origin.displayName {
                // glass の上の文字は .primary にし、階層は大きさで付ける（.secondary は glass 上で読みにくい、#269）。
                Text("出発地　\(name)")
                    .font(.subheadline)
                    .foregroundStyle(.primary)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        if let onCollapse {
            content
                .contentShape(Rectangle())
                .routeSummaryDragToggle(.down, action: onCollapse)
                .accessibilityAction(named: "経路の要約を畳む", onCollapse)
        } else {
            content
        }
    }

    private func originButton(_ title: String, action: @escaping () -> Void) -> some View {
        cardButton(title, action: action)
    }

    /// glass のカードの中のボタン。ガラスを重ねず、標準の半透明の塗りにする（#269）。
    private func cardButton(_ title: String, role: ButtonRole? = nil, action: @escaping () -> Void) -> some View {
        Button(role: role, action: action) {
            Text(title)
                .fixedSize(horizontal: false, vertical: true)
                .font(.subheadline.weight(.semibold))
                .frame(maxWidth: .infinity, minHeight: NexusTheme.minimumTapTarget - 12)
        }
        .nexusCardButton()
    }
}

/// 地図に触ったときに経路の要約を畳んだ1行の帯（#269）。押すと要約を開き直す。案内は続ける。
struct RouteSummaryCompactView: View {
    let route: ResolvedRoute
    let onExpand: () -> Void

    var body: some View {
        Button(action: onExpand) {
            VStack(spacing: 2) {
                RouteSummaryGrabber()
                    .padding(.top, NexusTheme.spacing4)
                HStack(spacing: NexusTheme.spacing8) {
                    Image(systemName: "figure.walk")
                        .accessibilityHidden(true)
                    ViewThatFits(in: .horizontal) {
                        Text("\(route.destination.label)へ　\(durationText)・\(distanceText)")
                        Text("\(route.destination.label)へ")
                    }
                    .lineLimit(1)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    Image(systemName: "chevron.up")
                        .font(.footnote.weight(.semibold))
                        .accessibilityHidden(true)
                }
                .font(.subheadline.weight(.semibold))
                .monospacedDigit()
                .foregroundStyle(.primary)
                .padding(.horizontal, NexusTheme.spacing16)
                .frame(maxWidth: .infinity, minHeight: 44)
            }
            .padding(.bottom, NexusTheme.spacing4)
            .contentShape(Capsule())
        }
        .buttonStyle(.plain)
        .nexusFloatingGlass(in: Capsule(), interactive: true)
        // 押すほか、上へ引いても開く（#269）。
        .routeSummaryDragToggle(.up, action: onExpand)
        .accessibilityLabel("\(route.destination.label)への経路、\(RouteAccessibilityText.walkingDuration(route))、\(RouteAccessibilityText.distance(route))")
        .accessibilityHint("経路の詳細を開きます")
    }

    private var durationText: String {
        RouteSummaryFormatter.formatWalkingDuration(seconds: route.totalEstimatedSeconds)
    }

    private var distanceText: String {
        RouteSummaryFormatter.formatDistance(meters: route.totalDistanceMeters)
    }
}

struct ActiveRouteBannerView: View {
    let route: ResolvedRoute
    let onReturn: () -> Void
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        let layout = typeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading))
            : AnyLayout(HStackLayout())
        layout {
            Text("案内中　\(route.destination.label)")
                .frame(maxWidth: .infinity, alignment: .leading)
            Button(action: onReturn) {
                Text("経路へ戻る")
            }
            .nexusCardButton()
        }
        .font(.subheadline.weight(.semibold))
        .padding(NexusTheme.spacing12)
        .nexusGlassCard(cornerRadius: NexusTheme.primaryCardCornerRadius)
    }
}

/// 経路の要約の帯とカードの上に出す、引けることを示すつまみ（#269）。
struct RouteSummaryGrabber: View {
    var body: some View {
        Capsule()
            .fill(Color.primary.opacity(0.3))
            .frame(width: 36, height: 5)
            .frame(maxWidth: .infinity)
            .accessibilityHidden(true)
    }
}

/// 帯を上へ・カードを下へ引いて開閉する（#269）。指に弱く付いていき、勢いを含めて一定以上引いたら開閉する。
private struct RouteSummaryDragToggle: ViewModifier {
    enum Direction { case up, down }

    let direction: Direction
    let action: () -> Void

    @GestureState private var translation: CGFloat = 0
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    /// 指を離したときの見込みの移動量（勢いを含む）がこれを超えたら開閉する。
    private static let threshold: CGFloat = 48

    func body(content: Content) -> some View {
        content
            .offset(y: reduceMotion ? 0 : followOffset)
            .simultaneousGesture(
                DragGesture(minimumDistance: 8)
                    .updating($translation) { value, state, _ in state = value.translation.height }
                    .onEnded { value in
                        let moved = direction == .up ? -value.predictedEndTranslation.height : value.predictedEndTranslation.height
                        if moved > Self.threshold { action() }
                    }
            )
            .animation(reduceMotion ? nil : .interactiveSpring(), value: translation)
    }

    /// 引く向きにだけ、弱めて付いていく（逆向きには動かさない）。
    private var followOffset: CGFloat {
        let raw = direction == .up ? min(translation, 0) : max(translation, 0)
        return raw * 0.35
    }
}

extension View {
    fileprivate func routeSummaryDragToggle(_ direction: RouteSummaryDragToggle.Direction, action: @escaping () -> Void) -> some View {
        modifier(RouteSummaryDragToggle(direction: direction, action: action))
    }
}

#if DEBUG
private struct RouteCardsPreview: View {
    var scenario: RouteCheckFixtures.Scenario = .indoor

    var body: some View {
        if case .accepted(let result) = BundleRouteSolver.resolve(
            in: RouteCheckFixtures.bundle, origin: RouteCheckFixtures.defaultOrigin,
            destinationSpotID: scenario.destination, requestedFrom: .map
        ), let route = result.resolvedRoute {
            ScrollView {
                VStack {
                    ActiveRouteBannerView(route: route, onReturn: {})
                    RouteSummaryCardView(route: route, onFitRoute: {}, onEndGuidance: {})
                }
                .padding()
            }
        }
    }
}

#Preview("ライト") { RouteCardsPreview().preferredColorScheme(.light) }
#Preview("ダーク") { RouteCardsPreview().preferredColorScheme(.dark) }
#Preview("AX3") { RouteCardsPreview().dynamicTypeSize(.accessibility3) }
#Preview("屋外・ライト") { RouteCardsPreview(scenario: .found).preferredColorScheme(.light) }
#Preview("屋外・ダーク") { RouteCardsPreview(scenario: .found).preferredColorScheme(.dark) }
#Preview("屋外・AX3") { RouteCardsPreview(scenario: .found).dynamicTypeSize(.accessibility3) }
#endif
