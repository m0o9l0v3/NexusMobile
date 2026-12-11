import SwiftUI

/// 経路の要約を、1行の帯と開いたカードの間で指に追従して開閉する面（#269）。
///
/// 帯とカードを1枚の glass の面にまとめ、面の高さで開き具合を表す。下端は固定し、上端が指の位置に
/// そのまま付いていく（帯を上へ引けば上端が上がり、カードの見出しを下へ引けば下がる）。中身は上端に
/// 揃えて置き、はみ出した分は面の形で切る。開き具合に応じて帯の文字からカードの中身へ切り替える。
/// 指を離したら、勢いを含めた見込みの位置が中間より上なら開き、下なら帯へ戻す。いまの高さからばねで動く。
struct RouteSummaryPanel<Full: View>: View {
    let route: ResolvedRoute
    let isCollapsed: Bool
    /// 開いたカードを置ける高さの上限。カードはこの範囲で自然な高さ（長ければ中でスクロール）になる。
    let maximumFullHeight: CGFloat?
    let setCollapsed: (Bool) -> Void
    /// 落ち着いた状態（開いている／畳んでいる）の面の高さを伝える。引いている途中の高さは伝えない。
    /// Map タブは地図の下の余白をこの値で決める。引いている途中の高さで余白を変えると、地図がカメラを
    /// 動かし直して下の方の地図が描かれず、黒く（ライトでは白く）抜けるため（#269）。
    var onSettledHeightChange: (CGFloat) -> Void = { _ in }
    /// 案内を続けたまま通常の地図に戻る（#269）。帯に「地図に戻る」ボタンを出す。
    var onMinimize: (() -> Void)? = nil
    /// 開いたカード。見出しを引く操作は `RouteSummaryPanelDrag` で受け取る。
    @ViewBuilder let full: (RouteSummaryPanelDrag) -> Full

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    /// 引いている間の縦の移動量（下向きが正）。引いていないときは nil。指を離す・操作が中断されると
    /// 自動で nil に戻り、そのときの高さからばねで落ち着く。
    @GestureState(resetTransaction: Transaction(animation: NexusTheme.panelSpring))
    private var dragTranslation: CGFloat?
    @State private var fullHeight: CGFloat = 0
    @State private var compactHeight: CGFloat = 56

    var body: some View {
        let height = visibleHeight
        let progress = progress(for: height)
        let drag = RouteSummaryPanelDrag(gesture: AnyGesture(dragGesture.map { _ in () }))

        RouteSummaryRevealLayout(visibleHeight: height, contentMaxHeight: maximumFullHeight) {
            ZStack(alignment: .top) {
                full(drag)
                    // 中身の高さが変わったら（ステップ一覧の開閉など）、中身と同じばねで面の高さを追いかける。
                    // 一気に変えると、中身は広がっているのに面だけ跳んで、画面が切り替わったように見える。
                    .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { updateFullHeight($0) }
                    .opacity(fullOpacity(progress))
                    // 触れる対象は確定した状態で切り替える（引いている途中で切り替えると操作が途切れる）。
                    .allowsHitTesting(!isCollapsed)
                    .accessibilityHidden(isCollapsed)

                // 開いている間は帯のボタンを出さない（透明の帯のボタンが読み上げ・操作に残らないように）。
                RouteSummaryCompactView(route: route, onExpand: { animateCollapsed(false) },
                                        onMinimize: isCollapsed ? onMinimize : nil)
                    .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { compactHeight = $0 }
                    .opacity(compactOpacity(progress))
                    .allowsHitTesting(isCollapsed)
                    .accessibilityHidden(!isCollapsed)
                    // 帯はどこを引いても開ける。
                    .simultaneousGesture(dragGesture)
            }
        }
        .clipShape(RoundedRectangle(cornerRadius: NexusTheme.mapCardCornerRadius, style: .continuous))
        .nexusGlassCard()
        .onChange(of: settledHeight, initial: true) { _, height in
            if let height { onSettledHeightChange(height) }
        }
    }

    // MARK: - 高さと開き具合

    /// 引いていないときの面の高さ。測る前は nil。
    private var settledHeight: CGFloat? {
        if isCollapsed { return compactHeight }
        return fullHeight > 0 ? fullHeight : nil
    }

    /// 面の高さ。引いている間は上端を指に合わせ、範囲の外ではゴムのように弱める。
    private var visibleHeight: CGFloat? {
        guard fullHeight > 0 else { return isCollapsed ? compactHeight : nil }
        let base = isCollapsed ? compactHeight : fullHeight
        guard let dragTranslation else { return base }
        let raw = base - dragTranslation
        if raw > fullHeight { return fullHeight + (raw - fullHeight) * 0.2 }
        if raw < compactHeight { return max(compactHeight * 0.6, compactHeight - (compactHeight - raw) * 0.2) }
        return raw
    }

    private func progress(for height: CGFloat?) -> CGFloat {
        guard let height, fullHeight > compactHeight else { return isCollapsed ? 0 : 1 }
        return min(max((height - compactHeight) / (fullHeight - compactHeight), 0), 1)
    }

    /// 帯の文字は引き始めてすぐ消し、カードの中身は少し引いてから現す（重なって読みにくくならないように）。
    private func compactOpacity(_ progress: CGFloat) -> Double {
        Double(max(0, 1 - progress * 5))
    }

    private func fullOpacity(_ progress: CGFloat) -> Double {
        Double(min(1, max(0, (progress - 0.1) * 2.5)))
    }

    // MARK: - 引く操作

    /// 帯にも、カードの見出しにも付ける同じ操作。グローバル座標で測り、面の高さが変わっても指の位置とずれない。
    private var dragGesture: some Gesture<DragGesture.Value> {
        DragGesture(minimumDistance: 6, coordinateSpace: .global)
            .updating($dragTranslation) { value, state, transaction in
                // 指に遅れず付いていくよう、アニメーションを付けずに反映する。
                transaction.animation = nil
                state = value.translation.height
            }
            .onEnded { value in
                let base = isCollapsed ? compactHeight : fullHeight
                let predictedHeight = base - value.predictedEndTranslation.height
                let opens = fullHeight > 0 && predictedHeight > (compactHeight + fullHeight) / 2
                animateCollapsed(!opens)
            }
    }

    private func updateFullHeight(_ height: CGFloat) {
        guard fullHeight > 0, dragTranslation == nil, !reduceMotion else {
            fullHeight = height
            return
        }
        withAnimation(NexusTheme.panelSpring) { fullHeight = height }
    }

    private func animateCollapsed(_ collapsed: Bool) {
        withAnimation(reduceMotion ? nil : NexusTheme.panelSpring) {
            setCollapsed(collapsed)
        }
    }
}

/// パネルを引く操作。開いたカードの見出しに付ける（#269）。
struct RouteSummaryPanelDrag {
    let gesture: AnyGesture<Void>
}

/// 中身を上端に揃えて自然な高さで並べ、面としては `visibleHeight` の高さだけを占める（#269）。
///
/// 中身には `contentMaxHeight` を上限として高さを提案する。開いたカードは引いている間も同じ大きさで
/// 並ぶので、中のレイアウト（長ければスクロール）が開き具合で変わらない。
private struct RouteSummaryRevealLayout: Layout {
    let visibleHeight: CGFloat?
    let contentMaxHeight: CGFloat?

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let content = subviews.first?.sizeThatFits(contentProposal(width: proposal.width)) ?? .zero
        return CGSize(width: proposal.width ?? content.width, height: visibleHeight ?? content.height)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        subviews.first?.place(at: bounds.origin, anchor: .topLeading, proposal: contentProposal(width: bounds.width))
    }

    private func contentProposal(width: CGFloat?) -> ProposedViewSize {
        ProposedViewSize(width: width, height: contentMaxHeight)
    }
}

/// 中身が上限に収まる間は中身の高さ、超えたら上限の高さでスクロールする面（#269）。
///
/// `ViewThatFits` で「そのまま」と「スクロール」を切り替えると、上限を超えた瞬間に別の部品へ丸ごと
/// 差し替わり、動きが途切れて画面が切り替わったように見える。ここでは常に同じスクロール面を使い、
/// 高さだけを中身に合わせてばねで変える。
struct RouteFittingScrollView<Content: View>: View {
    let maxHeight: CGFloat?
    /// 現れたときに高さ 0 から中身の高さまで広げる（引き出すように見せる）。
    var revealsFromZero = false
    @ViewBuilder let content: Content

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var contentHeight: CGFloat = 0

    var body: some View {
        ScrollView {
            content
                .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { height in
                    guard contentHeight > 0 || revealsFromZero, !reduceMotion else {
                        contentHeight = height
                        return
                    }
                    withAnimation(NexusTheme.panelSpring) { contentHeight = height }
                }
        }
        .scrollBounceBehavior(.basedOnSize)
        .frame(height: fittedHeight)
    }

    private var fittedHeight: CGFloat? {
        guard contentHeight > 0 else { return revealsFromZero && !reduceMotion ? 0 : nil }
        guard let maxHeight else { return contentHeight }
        return min(contentHeight, maxHeight)
    }
}
