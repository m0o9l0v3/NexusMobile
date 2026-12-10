import SwiftUI

/// 地図の描画面でピン・建物を選んだことを Map タブへ伝える経路（M1 決定記録 §5.1-3）。
///
/// 描画面は `MapSurfaceProvider` が作り、`MapStore` を直接持たない。`MapSurfaceContext` は
/// 等価比較する値なのでクロージャを入れず、環境で渡す。
struct MapSpotSelectionHandlerKey: EnvironmentKey {
    static let defaultValue: @MainActor (CanonicalSpotID) -> Void = { spotID in
        #if DEBUG
        // 配線漏れを無言のデッドエンドにしない。
        print("[Nexus] 未処理の地図上の地点選択: \(spotID.rawValue)")
        #endif
    }
}

extension EnvironmentValues {
    var mapSpotSelectionHandler: @MainActor (CanonicalSpotID) -> Void {
        get { self[MapSpotSelectionHandlerKey.self] }
        set { self[MapSpotSelectionHandlerKey.self] = newValue }
    }
}

/// 地図の「再試行」で版の切替点を通す経路（#31）。描画面は `MapStore` を持たないため環境で渡す。
struct MapContentRetryHandlerKey: EnvironmentKey {
    static let defaultValue: @MainActor () async -> Void = {}
}

extension EnvironmentValues {
    var mapContentRetryHandler: @MainActor () async -> Void {
        get { self[MapContentRetryHandlerKey.self] }
        set { self[MapContentRetryHandlerKey.self] = newValue }
    }
}

/// 地図そのもの（ピン・建物以外）への操作（#269）。Map タブが検索欄やカードを畳む・閉じるのに使う。
enum MapBackgroundInteraction: Equatable, Sendable {
    /// ピンにも建物にも当たらない所をタップした。
    case tapOutsideSpots
    /// 利用者が地図を動かした・拡大縮小した。
    case userMovedCamera
}

struct MapBackgroundInteractionHandlerKey: EnvironmentKey {
    static let defaultValue: @MainActor (MapBackgroundInteraction) -> Void = { _ in }
}

extension EnvironmentValues {
    var mapBackgroundInteractionHandler: @MainActor (MapBackgroundInteraction) -> Void {
        get { self[MapBackgroundInteractionHandlerKey.self] }
        set { self[MapBackgroundInteractionHandlerKey.self] = newValue }
    }

    /// 地図の大半が検索欄などに覆われていて、出典の短い表示を隠してよいとき true（#269）。
    @Entry var mapIsCoveredByPanel = false
}
