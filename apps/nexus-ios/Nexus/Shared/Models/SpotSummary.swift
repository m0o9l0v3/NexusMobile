import Foundation

/// 地点の種別。Figma `2622:818` のカテゴリチップと検索結果行の「種別」に対応する。
///
/// raw value は bundle の `spots[].kind`（E2-5 §5.2）の値と同じ。展示は地点の種別に含めず、
/// イベント側（`SpotEventContext`）で地点に関連付ける（E2-5 O-2b）。
enum SpotKind: String, Equatable, Hashable, Sendable, CaseIterable {
    case classroom
    case facility
    case service

    var displayName: String {
        switch self {
        case .classroom:
            return "教室"
        case .facility:
            return "施設"
        case .service:
            return "サービス"
        }
    }
}

/// 検索結果行と地点詳細ヘッダで共有する地点の要約。
///
/// `buildingName` / `floorName` が省略可能なのは意図的で、実測資料側に
/// 階が未記載の行・所属が未確定の行が残っているため（`nexus-map-data-review.md`）。
/// 未提供のときは推測せず「未提供」と表示する。`kind` が nil（bundle の `kind` が null または
/// 未知の値）のときは種別を表示しない（E2-5 O-2c）。canonical ID から `_` 区切りで
/// 建物・階を導出することも行わない（`ctc_main` / `hgr_a` のように ID 自体が
/// アンダースコアを含むため）。
struct SpotSummary: Identifiable, Equatable, Sendable {
    let canonicalSpotID: CanonicalSpotID
    let displayName: String
    let kind: SpotKind?
    let buildingName: String?
    let floorName: String?
    /// 地点そのものが地図上に位置を持つ（建物を目的地にした地点・座標のある目印。#265）。
    /// このとき建物・階が無くても場所は地図で示せるので、「場所は未提供」と言わない。
    let hasMapPlacement: Bool

    var id: CanonicalSpotID { canonicalSpotID }

    init(
        canonicalSpotID: CanonicalSpotID,
        displayName: String,
        kind: SpotKind?,
        buildingName: String? = nil,
        floorName: String? = nil,
        hasMapPlacement: Bool = false
    ) {
        self.canonicalSpotID = canonicalSpotID
        self.displayName = displayName
        self.kind = kind
        self.buildingName = Self.locationComponent(buildingName)
        self.floorName = Self.locationComponent(floorName)
        self.hasMapPlacement = hasMapPlacement
    }

    /// 「場所は未提供」と示すべき地点か。建物・階が無く、地図上の位置も無いときだけ true。
    var isLocationUnavailable: Bool {
        buildingName == nil && floorName == nil && !hasMapPlacement
    }

    static func locationComponent(_ name: String?) -> String? {
        guard let name = name?.trimmingCharacters(in: .whitespacesAndNewlines), !name.isEmpty else { return nil }
        return name
    }

    /// 「教室棟・2F」のような副次表示。未提供の要素は落とす。
    var locationText: String {
        [buildingName, floorName]
            .compactMap { $0 }
            .joined(separator: "・")
    }

    /// 種別と場所をまとめた1行表示。Figma の結果行2行目に対応する。未提供の要素は落とす。
    var supplementaryText: String {
        [kind?.displayName, locationText.isEmpty ? nil : locationText]
            .compactMap { $0 }
            .joined(separator: "・")
    }

    /// VoiceOver が「名称、種別、建物、階」を一まとまりで読むためのラベル。種別がなければ読まない。
    /// 建物・階が未提供で地図上の位置も無いときは「場所は未提供」と読み上げ、黙って省略しない。
    var accessibilityLabelText: String {
        var parts: [String] = [displayName]
        if let kind {
            parts.append(kind.displayName)
        }
        if let buildingName {
            parts.append(buildingName)
        }
        if let floorName {
            parts.append(floorName)
        }
        if isLocationUnavailable {
            parts.append("場所は未提供")
        }
        return parts.joined(separator: "、")
    }
}

/// 地点で行われるイベントの文脈。検索でイベントを選んだ場合に詳細へ引き継ぐ。
struct SpotEventContext: Equatable, Sendable {
    let eventID: String
    let title: String
    let scheduleText: String?
}

/// 地点詳細の表示内容。**生成できるのは `MapContentClient` だけ**。
/// これにより「探す」が独自の地点詳細を組み立てられない。
struct SpotDetailPresentation: Equatable, Sendable {
    let summary: SpotSummary
    let descriptionText: String?
    let scheduleText: String?
    let relatedEvent: SpotEventContext?
    /// Home の「詳細」などイベントを指定して開いたときのイベント情報（#48、E2-5 改訂1）。
    /// イベントを指定せずに開いたときは nil。
    let event: SpotEventSection?

    init(
        summary: SpotSummary,
        descriptionText: String? = nil,
        scheduleText: String? = nil,
        relatedEvent: SpotEventContext? = nil,
        event: SpotEventSection? = nil
    ) {
        self.summary = summary
        self.descriptionText = descriptionText
        self.scheduleText = scheduleText
        self.relatedEvent = relatedEvent
        self.event = event
    }
}

/// 地点詳細に出すイベント情報。地点と同じ bundle の版から作る（M1-7）。
enum SpotEventSection: Equatable, Sendable {
    case published(SpotEventDetail)
    /// 表示中の版にこのイベントがない（取り下げ済みなど）。別のイベントで代用しない。
    case notPublished(eventID: String)
}

struct SpotEventDetail: Equatable, Sendable {
    let eventID: String
    let title: String
    let category: String
    let descriptionText: String?
    /// すべての枠。日付・開始の早い順（同じ時刻は bundle の順）。中止の枠も含む（EV-O1）。
    let slots: [SpotEventSlot]
}

struct SpotEventSlot: Identifiable, Equatable, Sendable {
    let id: String
    /// 「8月1日」。日付が読めなければ bundle の値のまま。
    let dateText: String
    /// 「10:30〜11:15」。
    let timeText: String
    /// 「終日」「随時参加」「終日・随時参加」（EV-43）。どちらでもなければ nil。
    let modeText: String?
    let venues: [SpotEventVenue]
    /// 枠または開催日が中止か（EV-09）。
    let isCancelled: Bool
    let cancelNote: String?
}

struct SpotEventVenue: Identifiable, Equatable, Sendable {
    let canonicalSpotID: CanonicalSpotID
    /// 地点名。表示中の版に地点がなければ spot_id のまま（推測で置き換えない）。
    let name: String
    let note: String?

    var id: CanonicalSpotID { canonicalSpotID }
}
