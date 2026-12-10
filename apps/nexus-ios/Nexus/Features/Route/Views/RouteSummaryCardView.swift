import SwiftUI

struct RouteSummaryCardView: View {
    let route: ResolvedRoute
    var savedMetadata: NexusSavedMetadata? = nil
    let onFitRoute: () -> Void
    let onEndGuidance: () -> Void
    var onChangeOrigin: (() -> Void)? = nil
    var onRecalculate: (() -> Void)? = nil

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
            Text("\(route.destination.label)への経路")
                .font(.headline)
                .accessibilityAddTraits(.isHeader)
            if let name = route.origin.displayName {
                // glass の上の文字は .primary にし、階層は大きさで付ける（.secondary は glass 上で読みにくい、#269）。
                Text("出発地　\(name)")
                    .font(.subheadline)
                    .foregroundStyle(.primary)
            }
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
            .frame(maxWidth: .infinity, minHeight: 52)
            .contentShape(Capsule())
        }
        .buttonStyle(.plain)
        .nexusFloatingGlass(in: Capsule(), interactive: true)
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
