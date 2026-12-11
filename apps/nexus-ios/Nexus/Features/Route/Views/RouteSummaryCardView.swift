import SwiftUI

/// 案内中の経路の要約（#269）。Apple の「マップ」の案内中のカードにならい、
/// 上に到着・時間・距離の大きな数字、行き先の欄、屋外のステップの欄、下に「案内を終了」だけを置く。
/// 出発地の変更・現在地からの再計算・全体の表示のボタンは置かない（2026-12-11 オーナー決定）。
struct RouteSummaryCardView: View {
    let route: ResolvedRoute
    var savedMetadata: NexusSavedMetadata? = nil
    let onEndGuidance: () -> Void
    /// 上部のつまみと見出しを下へ引く操作（#269）。`RouteSummaryPanel` の中で使う。nil ならつまみを出さない。
    var headerDrag: RouteSummaryPanelDrag? = nil
    /// 畳む操作（VoiceOver 用）。
    var onCollapse: (() -> Void)? = nil
    /// glass の面を自分で描くか。`RouteSummaryPanel` の中ではパネルが描くので false。
    var drawsBackground = true
    /// 案内を続けたまま通常の地図に戻る（#269）。nil ならボタンを出さない。
    var onMinimize: (() -> Void)? = nil

    /// `RouteStepsSectionView` と同じ開閉の記憶。変わったらカード全体（行の出現・下のボタンの移動）を
    /// 同じばねで動かす（#269）。@SceneStorage の変更には withAnimation が乗らないため、ここで見張る。
    @SceneStorage("route.expandedOutdoorStepsRequestID") private var expandedStepsRouteID: String?
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        VStack(alignment: .leading, spacing: NexusTheme.spacing16) {
            header
            if let savedMetadata {
                SavedContentBannerView(metadata: savedMetadata)
            }
            destinationRow
            if !route.outdoorSteps.isEmpty {
                RouteStepsSectionView(steps: route.outdoorSteps, routeID: route.requestID)
            }
            Button(role: .destructive, action: onEndGuidance) {
                Text("案内を終了")
                    .font(.headline)
                    .frame(maxWidth: .infinity, minHeight: NexusTheme.minimumTapTarget)
            }
            .buttonStyle(.borderedProminent)
            .buttonBorderShape(.capsule)
            .controlSize(.large)
            .tint(.red)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, NexusTheme.spacing16)
        .padding(.top, headerDrag == nil ? NexusTheme.spacing16 : NexusTheme.spacing8)
        .padding(.bottom, NexusTheme.spacing16)
        .animation(reduceMotion ? nil : NexusTheme.panelSpring, value: expandedStepsRouteID)
        .modifier(GlassCardIfNeeded(enabled: drawsBackground))
    }

    /// つまみと、到着・時間・距離の大きな数字。畳めるときはこの部分を下へ引くと帯へ畳む（#269）。
    /// ステップ一覧のスクロールとぶつからないよう、引ける範囲はここだけにする。
    @ViewBuilder
    private var header: some View {
        let content = VStack(spacing: NexusTheme.spacing12) {
            if headerDrag != nil {
                RouteSummaryGrabber()
            }
            RouteSummaryFigures(route: route)
        }
        .frame(maxWidth: .infinity)
        if let headerDrag {
            content
                .contentShape(Rectangle())
                .gesture(headerDrag.gesture)
                .accessibilityAction(named: "経路の要約を畳む") { onCollapse?() }
        } else {
            content
        }
    }

    /// 行き先と出発地の欄。
    private var destinationRow: some View {
        HStack(spacing: NexusTheme.spacing12) {
            Image(systemName: "figure.walk")
                .font(.title3.weight(.semibold))
                .foregroundStyle(NexusTheme.onAccent)
                .frame(width: 44, height: 44)
                .background(Color.accentColor, in: Circle())
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 2) {
                Text(route.destination.label)
                    .font(.headline)
                    .foregroundStyle(.primary)
                if let name = route.origin.displayName {
                    Text("出発地　\(name)")
                        .font(.subheadline)
                        .foregroundStyle(.primary)
                }
                if route.hasIndoorSteps {
                    let floors = route.traversedFloorLabels.joined(separator: "、")
                    Text(floors.isEmpty ? "屋内区間あり" : "屋内区間あり　\(floors)")
                        .font(.footnote)
                        .foregroundStyle(.primary)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .accessibilityElement(children: .combine)
            .accessibilityLabel(destinationAccessibilityLabel)
            .accessibilityAddTraits(.isHeader)
            if let onMinimize {
                RouteMinimizeButton(action: onMinimize)
            }
        }
        .padding(NexusTheme.spacing12)
        .background(NexusTheme.glassGroupedFill, in: RoundedRectangle(cornerRadius: 20, style: .continuous))
    }

    /// 行き先の欄の読み上げ。画面に出している屋内区間と階も読む（PR #270 のレビュー）。
    private var destinationAccessibilityLabel: String {
        var parts = ["\(route.destination.label)への経路"]
        if let name = route.origin.displayName { parts.append("出発地、\(name)") }
        if route.hasIndoorSteps {
            let floors = route.traversedFloorLabels.joined(separator: "、")
            parts.append(floors.isEmpty ? "屋内区間あり" : "屋内区間あり、\(floors)")
        }
        return parts.joined(separator: "、")
    }
}

/// 到着・時間・距離を大きな数字で3つ並べる（Apple の「マップ」の案内中の表示にならう、#269）。
/// 到着は今の時刻に徒歩の目安を足した目安。分が変わるたびに描き直す。
struct RouteSummaryFigures: View {
    let route: ResolvedRoute
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        TimelineView(.everyMinute) { context in
            let layout = typeSize.isAccessibilitySize
                ? AnyLayout(VStackLayout(alignment: .leading, spacing: NexusTheme.spacing8))
                : AnyLayout(HStackLayout(alignment: .top, spacing: 0))
            layout {
                figure(arrivalText(now: context.date), label: "到着")
                    .accessibilityLabel("到着の目安、\(arrivalText(now: context.date))")
                figure(durationValue, label: durationUnit)
                    .accessibilityLabel(RouteAccessibilityText.walkingDuration(route))
                figure(distanceValue, label: distanceUnit)
                    .accessibilityLabel(RouteAccessibilityText.distance(route))
            }
        }
    }

    private func figure(_ value: String, label: String) -> some View {
        VStack(spacing: 2) {
            Text(value)
                .font(.title.weight(.bold))
                .monospacedDigit()
                .foregroundStyle(.primary)
                .lineLimit(1)
                .minimumScaleFactor(0.7)
            Text(label)
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(.primary)
                .opacity(0.7)
        }
        .frame(maxWidth: .infinity)
        .accessibilityElement(children: .ignore)
    }

    private func arrivalText(now: Date) -> String {
        let seconds = route.totalEstimatedSeconds.isFinite ? max(route.totalEstimatedSeconds, 0) : 0
        return now.addingTimeInterval(seconds).formatted(.dateTime.hour(.defaultDigits(amPM: .omitted)).minute(.twoDigits))
    }

    /// 「約5分」を数字「5」と単位「分（目安）」に分ける。1分未満などはそのまま出す。
    private var durationValue: String {
        let minutes = (route.totalEstimatedSeconds / 60).rounded()
        guard route.totalEstimatedSeconds.isFinite, route.totalEstimatedSeconds >= 60, minutes < 60 else {
            return RouteSummaryFormatter.formatWalkingDuration(seconds: route.totalEstimatedSeconds)
        }
        return "\(Int(minutes))"
    }

    private var durationUnit: String {
        let minutes = (route.totalEstimatedSeconds / 60).rounded()
        guard route.totalEstimatedSeconds.isFinite, route.totalEstimatedSeconds >= 60, minutes < 60 else { return "目安" }
        return "分（目安）"
    }

    /// 「375 m」「1.2 km」を数字と単位に分ける。
    private var distanceValue: String {
        let text = RouteSummaryFormatter.formatDistance(meters: route.totalDistanceMeters)
        return text.split(separator: " ").first.map(String.init) ?? text
    }

    private var distanceUnit: String {
        let parts = RouteSummaryFormatter.formatDistance(meters: route.totalDistanceMeters).split(separator: " ")
        return parts.count > 1 ? String(parts[1]) : "距離"
    }
}

/// 地図に触ったときに経路の要約を畳んだ1行の帯（#269）。押すと要約を開き直す。案内は続ける。
struct RouteSummaryCompactView: View {
    let route: ResolvedRoute
    let onExpand: () -> Void
    /// 案内を続けたまま通常の地図に戻る（#269）。nil ならボタンを出さない。
    var onMinimize: (() -> Void)? = nil
    /// glass の面を自分で描くか。`RouteSummaryPanel` の中ではパネルが描く（既定）。
    var drawsBackground = false

    var body: some View {
        // Button にしない。Button は指が少し動いても離したときに押したことになり、引く操作と取り合うため、
        // 動かさずに離したときだけ開くタップにする（#269）。読み上げではボタンとして扱う。
        VStack(spacing: 0) {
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
                    .accessibilityElement(children: .ignore)
                    .accessibilityAddTraits(.isButton)
                    .accessibilityAction(.default, onExpand)
                    .accessibilityLabel("\(route.destination.label)への経路、\(RouteAccessibilityText.walkingDuration(route))、\(RouteAccessibilityText.distance(route))")
                    .accessibilityHint("経路の詳細を開きます")
                    if let onMinimize {
                        RouteMinimizeButton(action: onMinimize)
                            .padding(.trailing, -NexusTheme.spacing8)
                    }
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
        .onTapGesture(perform: onExpand)
        .modifier(GlassCapsuleIfNeeded(enabled: drawsBackground))
        // 帯そのものは入れ物。読み上げでは「経路の要約（開く）」と「地図に戻る」を別々に読む。
        .accessibilityElement(children: .contain)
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

/// 案内を続けたまま通常の地図に戻るボタン（#269）。帯とカードの行き先の欄に置く。
/// glass の上に置くので、ガラスを重ねず半透明の塗りの丸にする。当たりは 44pt。
struct RouteMinimizeButton: View {
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Image(systemName: "map")
                .font(.body.weight(.semibold))
                .foregroundStyle(.primary)
                .frame(width: 36, height: 36)
                .background(NexusTheme.glassGroupedFill, in: Circle())
                .frame(width: NexusTheme.minimumTapTarget, height: NexusTheme.minimumTapTarget)
                .contentShape(Circle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel("地図に戻る")
        .accessibilityHint("案内を続けたまま、通常の地図に戻ります")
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

private struct GlassCardIfNeeded: ViewModifier {
    let enabled: Bool
    func body(content: Content) -> some View {
        if enabled { content.nexusGlassCard() } else { content }
    }
}

private struct GlassCapsuleIfNeeded: ViewModifier {
    let enabled: Bool
    func body(content: Content) -> some View {
        if enabled { content.nexusFloatingGlass(in: Capsule(), interactive: true) } else { content }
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
                    RouteSummaryCardView(route: route, onEndGuidance: {})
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
