import SwiftUI

/// Home の検索を開く・閉じるときのモーション。
///
/// 画面が丸ごと入れ替わって見えないよう、次の順で動かす。
/// 1. Home の入口の検索欄（ガラス）が、そのまま画面上部の検索欄へ移る（`matchedGeometryEffect`）。
///    同時に Home の残り（見出し・カード）は少し沈みながら薄れる。Home は検索画面の下に残る
/// 2. 移り終わる頃に、絞り込みボタンが検索欄のガラスから分かれて出る（`glassEffectID`）。
///    同時に、検索欄の左端の虫眼鏡が「＜」（閉じる）に置き換わる
/// 3. 下の一覧は少し遅れて、下から浮かび上がるように出る
///
/// 閉じるとき（「＜」か左端からのスワイプ）は逆に、絞り込みボタンを検索欄へ戻し「＜」を虫眼鏡に戻してから、検索欄を入口の位置へ戻し、
/// Home の残りを少し遅れて浮かび上がらせる。
/// ガラスには opacity の遷移を付けない（Liquid Glass の指針）。入口と検索欄の2枚のガラスは
/// 同じ枠で重なって動くので、入口は即座に出し入れし、検索欄は出ていくときだけ薄くする。
///
/// 「視差効果を減らす」では位置と大きさを動かさず、短いクロスフェードだけにする（デザインルール「モーション」）。
enum NexusSearchTransition {
    /// 入口の検索欄と検索画面の検索欄を結ぶ ID。
    static let fieldID = "homeSearchField"

    /// 検索欄の移動。
    static func move(reduceMotion: Bool) -> Animation {
        reduceMotion ? .easeInOut(duration: 0.2) : .spring(duration: 0.45, bounce: 0.12)
    }

    /// 絞り込みボタンの出入り。
    static func filter(reduceMotion: Bool) -> Animation {
        reduceMotion ? .easeInOut(duration: 0.15) : .spring(duration: 0.35, bounce: 0.2)
    }

    /// 検索欄が移り終わる頃まで、絞り込みボタンを出すのを待つ。
    static let filterDelay: Double = 0.18
    /// 閉じるとき、絞り込みボタンが戻りきるまでの時間。
    static let filterCollapseDuration: Double = 0.16

    /// 入れ替わる画面の遷移。入ってくる側は中身を自分で順に出すので、そのまま置く。
    static func screen(reduceMotion: Bool) -> AnyTransition {
        reduceMotion ? .opacity : .asymmetric(insertion: .identity, removal: .opacity)
    }
}

extension View {
    /// `namespace` があり「視差効果を減らす」が切なら、入口と検索欄を同じ枠として動かす。
    ///
    /// 枠の基準（`isSource`）は、検索中は検索欄、それ以外は入口。
    @ViewBuilder
    func nexusSearchFieldGeometry(in namespace: Namespace.ID?, isSource: Bool = true, reduceMotion: Bool) -> some View {
        if let namespace, !reduceMotion {
            matchedGeometryEffect(id: NexusSearchTransition.fieldID, in: namespace, isSource: isSource)
        } else {
            self
        }
    }

    /// 検索中に下に残る Home の見出し・カード。開くときはすぐ沈んで薄れ、閉じるときは少し遅れて浮かび上がる。
    func nexusSearchBackdrop(isSearchActive: Bool) -> some View {
        modifier(NexusSearchBackdropModifier(isSearchActive: isSearchActive))
    }

    /// 画面が入ってきたとき、中身を少し遅れて下から浮かび上がらせる。
    ///
    /// `isEnabled` が false なら何もしない（プレビューなど、遷移で開いたのでないとき）。
    func nexusStagedAppear(isEnabled: Bool = true, delay: Double = 0.08) -> some View {
        modifier(NexusStagedAppearModifier(isEnabled: isEnabled, delay: delay))
    }
}

private struct NexusStagedAppearModifier: ViewModifier {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    let isEnabled: Bool
    let delay: Double
    @State private var isVisible = false

    func body(content: Content) -> some View {
        let isHidden = isEnabled && !isVisible
        content
            .opacity(isHidden ? 0 : 1)
            .offset(y: isHidden && !reduceMotion ? 16 : 0)
            .onAppear {
                guard isEnabled, !isVisible else { return }
                let animation: Animation = reduceMotion
                    ? .easeOut(duration: 0.2)
                    : .smooth(duration: 0.4).delay(delay)
                withAnimation(animation) { isVisible = true }
            }
    }
}

private struct NexusSearchBackdropModifier: ViewModifier {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    let isSearchActive: Bool

    func body(content: Content) -> some View {
        content
            .opacity(isSearchActive ? 0 : 1)
            .offset(y: isSearchActive && !reduceMotion ? 16 : 0)
            .animation(animation, value: isSearchActive)
    }

    private var animation: Animation {
        if reduceMotion { return .easeInOut(duration: 0.2) }
        return isSearchActive ? .easeOut(duration: 0.18) : .smooth(duration: 0.4).delay(0.06)
    }
}
