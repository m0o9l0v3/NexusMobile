import Foundation

/// 国土地理院の測量成果（基盤地図情報）の出典表記（E1-4 改訂4 K-3 §4.1・§4.2、M1 v1.0 仕様決定 テーマ2）。
///
/// 測量法第 30 条第 1 項に基づく使用承認（国地情使 第 652 号、2026-12-09 承認）の条件(1)により、
/// 「測量法に基づく国土地理院長承認（使用）R 8JHs 652」を一字一句そのまま明示する。
/// メイン地図画面・経路プレビューのミニ地図・案内タブ「このアプリについて」の出典表記は、
/// すべてこのファイルの `requiredNotice(approvalNumber:)` から組み立てる。
enum GSIAttribution {
    /// 承認書の条件(1) に記載された明示字句中の承認番号（半角スペースの位置を含め承認書どおり）。
    static let approvalNumber: String? = "R 8JHs 652"

    /// 承認書の条件(1) が定める明示字句のうち、承認番号の前に付く固定部分。
    static let requiredNoticePrefix = "測量法に基づく国土地理院長承認（使用）"

    /// 承認書の条件(1) が定める明示字句（`測量法に基づく国土地理院長承認（使用）R 8JHs 652`）。
    static var requiredNotice: String? {
        requiredNotice(approvalNumber: approvalNumber)
    }

    /// メイン地図画面下部に常時表示する短い出典表記（K-3 §4.2）。条件(1) の明示字句を省略せずに含める。
    static var mapShortNotice: String {
        mapShortNotice(approvalNumber: approvalNumber)
    }

    /// 経路プレビューのミニ地図下に表示する短い出典表記。
    static var routePreviewNotice: String {
        mapShortNotice(approvalNumber: approvalNumber)
    }

    /// 案内タブ「このアプリについて」に掲載する測量法第 30 条に基づく出典表記（K-3 §4.1）。
    static var aboutParagraphs: [String] {
        fullNoticeParagraphs(approvalNumber: approvalNumber)
    }

    /// 承認番号から条件(1) の明示字句を組み立てる。番号は前後の空白だけを除き、内部の空白は変えない。
    static func requiredNotice(approvalNumber: String?) -> String? {
        normalizedApprovalNumber(approvalNumber).map { requiredNoticePrefix + $0 }
    }

    /// 承認番号の有無に応じて地図画面用の短い表記を組み立てる。
    static func mapShortNotice(approvalNumber: String?) -> String {
        guard let notice = requiredNotice(approvalNumber: approvalNumber) else {
            return "建物の出典：国土地理院"
        }
        return "建物：基盤地図情報を加工　\(notice)"
    }

    /// 承認番号の有無に応じて案内画面用の全文段落を組み立てる（K-3 §4.1）。
    /// 承認後は、使用の明示・条件(1) の明示字句・加工の明示の 3 段落にする。
    static func fullNoticeParagraphs(approvalNumber: String?) -> [String] {
        guard let notice = requiredNotice(approvalNumber: approvalNumber) else {
            return [
                "この地図の作成に当たっては、国土地理院の基盤地図情報（建築物の外周線・道路縁）を使用しました。",
                "建物の形の一部は、基盤地図情報を基準に独自に測量して作成しました。",
            ]
        }
        return [
            "この地図の作成に当たっては、国土地理院長の承認を得て、同院の基盤地図情報（建築物の外周線・道路縁）を使用しました。",
            notice,
            "建物の形の一部は、基盤地図情報を基準に独自に測量して作成しました（基盤地図情報を加工して作成）。",
        ]
    }

    /// 地図表示状態に応じてメイン地図画面に出典を表示するかを決める。
    /// 地図を描画している間（`loaded`）だけ常時表示し、読込中・未公開・取得失敗・失効などの
    /// 状態表示（`MapSurfaceStateView`）のみが出ている間は表示しない（K-3 §4.2）。
    static func showsMapAttribution(for state: MapContentState) -> Bool {
        state.isLoaded
    }

    /// VoiceOver 向けの読み上げラベル。
    static func accessibilityLabel(for notice: String = mapShortNotice) -> String {
        notice
    }

    private static func normalizedApprovalNumber(_ rawValue: String?) -> String? {
        guard let trimmed = rawValue?.trimmingCharacters(in: .whitespacesAndNewlines),
              !trimmed.isEmpty
        else {
            return nil
        }
        return trimmed
    }
}
