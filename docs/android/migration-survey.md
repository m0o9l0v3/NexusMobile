# Nexus Android版：移植前調査書

- 調査日：2027-01-02
- 位置付け：[実装計画書](implementation-plan.md) の根拠資料。実装の指示書ではない
- 状態：調査結果の記録。v1.0 の対象外という扱い（`docs/v1.0-scope.md:90`、`:98`）は、この文書では変えていない

## 1. 調べた範囲と書き方

### 1.1 基準コミット

| リポジトリ | ブランチ | コミット |
|---|---|---|
| NexusMobile | `develop` | `da309ef5666913c1791086bb29c4b05744d335e2` |
| NexusStudio | `develop` | `af9e46caa0baf1736877e60501fcf20ca453bdd0` |
| NexusInfra | `main` | `3984a07a032171629d2c6899a702936fc44e9dc2` |

### 1.2 書き方

- パスは NexusMobile のリポジトリ相対。ほかのリポジトリは `[Studio]`・`[Infra]` を付ける。長いものは次の2つだけ略す。
  - `N/` ＝ `apps/nexus-ios/Nexus/`
  - `T/` ＝ `apps/nexus-ios/NexusTests/`
- `#数字` は NexusMobile の Issue。ほかは `NexusStudio#数字`・`NexusInfra#数字`。
- 引用の無い判断や見込みは **推測** と書く。確かめられなかったことは **未確認** と書く。
- 公式資料は URL を付ける。確認日はすべて 2027-01-02。
- **【実測】** は、公開 URL への認証なしの GET、または配布物の中身を読んだ結果。
- iOS の挙動は、コードを読んだ結果である。アプリもテストも実行していない。

## 2. 要点

1. **public-api は今のまま使える。** 認証も OS の判定も無い。屋外地図・イベント・案内だけなら、サーバーと契約の変更は要らない（§6）。
2. **iOS 本体は 139 ファイル・20,403 行、単体テストは 52 ファイル・699 件。** 検証・経路・検索・日時の射影は OS に依存しない部分が多い。ただし試験データのほとんどが Swift コードの中にあり、Android から読めない（§9）。
3. **MapKit に求めている条件は多い。** 特に、通信断でも自前の図形が残ること、利用者の操作とアプリの移動を区別できること、国土地理院の出典を常に見せることが、地図 SDK の選定を左右する（§7）。
4. **座標は Apple の地図に合わせていない。** ただし「寄れる距離の下限」などの数値は、Apple の地図とのずれを隠すために決めたもので、そのまま写せない（§7.3）。
5. **契約と iOS の挙動が違う箇所がある。** 未公開時と更新が必要なときの表示、手動の再読み込み、旧 ID の解決、案内記事からの経路、案内中の再計算（§12.1）。
6. **国土地理院の承認が Android 版の配布を含むかは未確認。** 提出した申請書の実文がリポジトリに無いため、審査係への確認が要る（§13）。
7. **Google Play には、正確な位置情報の申告、新規の個人アカウントの公開前テストなど、待ち時間のある手続きがある**（§14.3）。
8. **地図データの来歴と国土地理院への申請の間に、オーナーが確かめるべき点がある。** 7棟が Google Earth で描いたと記録され、申請の下書きの「測って追加」と合わない（§7.3、§13.2）。屋内の実測（1/14 か 15）の前に照会したい。

## 3. 機能と状態の対応表（iOS 1.0 の実装）

### 3.1 `Features/` の全ディレクトリとの突き合わせ

| ディレクトリ | Swift ファイル | 行 | 載せた節 |
|---|---:|---:|---|
| `N/Application/` | 11 | 1,006 | §3.2 |
| `N/Features/Home/` | 16 | 1,676 | §3.3 |
| `N/Features/EventList/` | 5 | 658 | §3.4 |
| `N/Features/Guidance/` | 13 | 2,745 | §3.5 |
| `N/Features/Map/` | 29 | 4,057 | §3.6 |
| `N/Features/Search/` | 13 | 1,460 | §3.7 |
| `N/Features/Location/` | 11 | 2,188 | §3.8 |
| `N/Features/Route/` | 21 | 3,027 | §3.9 |
| `N/Shared/` | 20 | 3,586 | §3.10 |
| 合計 | 139 | 20,403 | |

状態の列は、読み込み中・0件・失敗・オフライン（保存版）・期限切れ・権限拒否のうち、コードで見つけたものを書いた。「オフライン」は、どの画面でも「保存版（最新未確認）」のバナーを指す。通信が切れたと検知した時点ですぐ出て、通信が戻っても、次の 200 か 304 で確かめるまで残る（`N/Shared/Data/PublishedBundle/PublishedBundleFetcher.swift:98-106`、`N/Application/PublishedBundleRuntime.swift:62-67`）。

### 3.2 アプリの外枠

| 機能 | ファイル | 状態 | 操作と遷移 | テスト |
|---|---|---|---|---|
| 3タブ（ホーム・マップ・案内）。タブごとに独立した戻るスタック | `N/Application/NexusAppShell.swift:57-111`、`N/Application/AppTab.swift:10-19` | なし | 画面は要求を送るだけで、行き先のタブは `AppRouteCoordinator` が決める（`N/Application/AppRouteCoordinator.swift:54-88`） | `T/AppRouterTests.swift`、`T/AppRouteCoordinatorTests.swift` |
| ホームタブの再タップ | `N/Application/AppShellModel.swift:112-121` | なし | 検索を捨てて通常のホームへ戻す | `T/AppRouterTests.swift` |
| 起動時・前面復帰時の更新確認 | `N/Application/NexusApp.swift:162-176` | なし | 前面で期限を確かめ、スケジューラを動かす。背面で再試行の予約を取り消す。端末の時刻が大きく変わったときも、期限と表示を見直す（同 `:337-342`） | `T/PublishedBundle/PublishedBundleUpdateSchedulerTests.swift` |
| 経路プレビューのシート（どのタブの上にも出る） | `N/Application/NexusAppShell.swift:112` | §3.9 | 「案内を開始する」でマップタブへ移る（`N/Application/AppRouteCoordinator.swift:38-43`） | `T/Route/RoutePreviewTests.swift` |

選んだタブ・スタック・検索条件・案内中の経路は、すべてメモリ上だけにある。プロセスが終わると消える。

### 3.3 ホーム

| 機能 | ファイル | 状態と文言 | 操作と遷移 | テスト |
|---|---|---|---|---|
| ホーム全体 | `N/Features/Home/Views/HomeView.swift`、`N/Features/Home/State/HomeStore.swift` | **読み込み中**：骨組みの表示<br>**0件**：「この後のイベントはありません」または「公開されているイベントはまだありません」（`N/Features/Home/Data/HomeClient+Bundle.swift:61-72`）<br>**失敗**：「ホームを読み込めませんでした」＋再試行（同 `:50-54`）<br>**期限切れ**：「保存版の有効期限が切れました」（`N/Shared/Data/PublishedBundle/PublishedBundleSnapshot.swift:66-70`）<br>**オフライン**：「保存版（最新未確認）」のバナー | 表示・前面復帰・データの変化で読み直す。引っ張って更新は無い | `T/HomeStoreTests.swift`、`T/HomeClientBundleTests.swift` |
| 開催日カード | `N/Features/Home/Views/HomeDayOverviewView.swift` | 開催前・開催中・終了・本日・中止。開催日が無ければカードを出さない | なし | `T/HomeDayOverviewProjectionTests.swift` |
| 次のイベント | `N/Features/Home/Views/NextEventSummaryView.swift` | 中止でない最も早い枠。無ければ出さない | 地点詳細、経路プレビュー | `T/HomeClientBundleTests.swift` |
| この後のイベント（最大10件） | `N/Features/Home/Views/HomeFeedView.swift`、`N/Features/Home/Views/HomeEventCardView.swift` | 中止の枠は「中止」と理由を出し、経路の操作を出さない | 「すべて見る」、地点詳細、経路プレビュー | `T/HomeClientBundleTests.swift`、読み上げ文は `T/AccessibilityTextTests.swift`。最大10件を直接確かめる試験は無い |
| 案内ショートカット | `N/Features/Home/Views/HomeGuidanceShortcutsView.swift` | 記事がある分だけ。失敗画面でも残る | 案内記事 | `T/BundledGuidanceCatalogTests.swift` |
| 検索の入口 | `N/Features/Home/Views/HomeSearchEntryView.swift` | なし | 同じ画面の中で検索に切り替わる | `apps/nexus-ios/NexusUITests/HomeSearchFlowTests.swift` |

残す枠の規則：随時参加は終了時刻が現在より後、それ以外は開始時刻が現在以降（`N/Features/Home/Data/HomeClient+Bundle.swift:139-144`）。

### 3.4 すべてのイベント

| 機能 | ファイル | 状態と文言 | 操作と遷移 | テスト |
|---|---|---|---|---|
| 一覧 | `N/Features/EventList/Views/EventListView.swift`、`N/Features/EventList/State/EventListStore.swift` | **読み込み中**<br>**0件**：「公開されているイベントはありません」<br>**失敗**：「イベントを読み込めませんでした」＋再試行<br>**期限切れ・オフライン**：ホームと同じ | 地点詳細、経路プレビュー（中止の枠には出さない） | `T/EventListStoreTests.swift`、`T/EventListProjectionTests.swift` |
| カテゴリの絞り込み | 同上 | 「このカテゴリのイベントはありません」。選択中のカテゴリが新しい版で消えたら「すべて」へ戻す | 1つだけ選ぶ | `T/EventListStoreTests.swift` |

### 3.5 案内

| 機能 | ファイル | 状態と文言 | 操作と遷移 | テスト |
|---|---|---|---|---|
| 目次（3分類11項目） | `N/Features/Guidance/Views/GuidanceTopView.swift`、`N/Features/Guidance/Models/GuidanceMenu.swift:81-87` | **読み込み中**<br>**失敗**：「案内を読み込めませんでした」＋再試行<br>記事が無い項目は「準備中」で押せない<br>経路を求めた結果の通知（`N/Features/Guidance/Views/GuidanceTopView.swift:17-28`）<br>同梱なのでオフライン・期限切れは無い | 記事へ | `T/GuidanceStoreTests.swift`、`T/BundledGuidanceCatalogTests.swift` |
| 記事（通常・困ったとき・交通アクセス・FAQ） | `N/Features/Guidance/Views/GuidanceArticleView.swift`、`N/Features/Guidance/Views/GuidanceAccessArticleView.swift`、`N/Features/Guidance/Views/GuidanceFAQArticleView.swift` | **読み込み中**<br>**失敗**：「案内を読み込めませんでした」＋再試行（`N/Features/Guidance/Views/GuidanceArticleView.swift:84-109`）<br>未知の記事 ID は「準備中」。別の記事に置き換えない | 電話、外部リンク、関連地点の「場所を見る」「経路を確認」<br>交通アクセスは電車・バス・自動車の切り替え、FAQ はカテゴリ別の開閉<br>画面の下に「関連する場所」「公式リンク」へ飛ぶ帯（同 `:113-161`）<br>記事を開いている間はタブバーを隠す（同 `:68-70`） | `T/BundledGuidanceCatalogTests.swift`、`T/GuidanceStoreTests.swift`、`apps/nexus-ios/NexusUITests/AccessibilityAuditTests.swift` |
| このアプリについて（国土地理院の出典の全文を含む） | `N/Features/Guidance/Data/BundledGuidanceCatalog.swift:82-116` | 記事と同じ | プライバシーポリシー、公開サイト | `T/GSIAttributionTests.swift` |

原稿は `N/Resources/Guidance/GuidanceArticles.json`（10記事）と、コード内の「このアプリについて」。1件でも公開条件を満たさなければ、ファイル全体を読まない（`N/Features/Guidance/Data/BundledGuidanceCatalog.swift:55-57`）。

### 3.6 マップ

| 機能 | ファイル | 状態と文言 | 操作と遷移 | テスト |
|---|---|---|---|---|
| 地図の描画面 | `N/Features/Map/Views/MapKitMapSurfaceView.swift`、`N/Features/Map/Models/MapContentState.swift` | **読み込み中**<br>**未公開（404）**：「構内地図はまだ公開されていません」<br>**0件**：「表示できる建物・地点がありません」<br>**失敗**：「地図を読み込めませんでした」＋再試行<br>**更新が必要**：「アプリの更新が必要です」<br>**期限切れ** | 移動・拡大・回転。傾けられない。地図に触ると、検索欄を閉じ、案内中の要約を1行に畳む。何も無い所のタップは、地点詳細を閉じる（`N/Features/Map/Views/MapRootView.swift:446-463`） | `T/MapContentStateTests.swift`、`T/CampusMapContentBundleTests.swift` |
| 保存版のバナー（オフライン） | `N/Features/Map/Views/MapRootView.swift:225-236` | 「保存版（最新未確認）」、版、公開日時、最終確認 | 案内中は題名だけ | `T/MapStoreTests.swift` |
| 地点の選択 | `N/Features/Map/Models/CampusMapHitTest.swift`、`N/Features/Map/Models/CampusMapFocus.swift` | 地図に無い ID では強調も移動もしない | ピン・建物名・建物の形のタップ | `T/CampusMapHitTestTests.swift`、`T/CampusMapFocusTests.swift` |
| 地点詳細カード | `N/Features/Map/Views/SpotDetailCardView.swift`、`N/Features/Map/Views/SpotEventSectionView.swift`、`N/Features/Map/State/MapStore.swift:169-197` | **読み込み中**<br>**未掲載**：「この地点は掲載されていません」<br>**失敗**：「地点情報を読み込めませんでした」<br>**期限切れ**、**オフライン**<br>「場所は未提供」「このイベントは掲載されていません」 | 経路プレビュー、出発地の選択。閉じると、新しい版への切り替えの機会になる | `T/MapStoreTests.swift`、`T/SpotEventProjectionTests.swift` |
| 地図の検索欄 | `N/Features/Map/Views/MapSearchPanelView.swift` | §3.7 と共通。確定したときだけ検索する | 地点詳細 | `T/SearchMapIntegrationTests.swift` |
| 国土地理院の出典 | `N/Features/Map/Views/MapGSIAttributionView.swift`、`N/Shared/Models/GSIAttribution.swift:10-42` | 検索欄が地図を覆う間だけ隠す（`N/Features/Map/Views/MapKitMapSurfaceView.swift:106-113`） | タップは地図へ通す | `T/GSIAttributionTests.swift` |
| コンパス・縮尺 | `N/Features/Map/Views/MapRootView.swift:194-223` | 場所が足りなければ出さない | なし | なし |

### 3.7 検索

| 機能 | ファイル | 状態と文言 | 規則 | テスト |
|---|---|---|---|---|
| 結果の一覧 | `N/Features/Search/Views/SearchRootView.swift`、`N/Features/Search/State/SearchStore.swift` | **読み込み中**<br>**0件**：「該当する地点はありません」<br>**掲載なし**：「掲載している地点はありません」<br>**失敗**：「検索データを読み込めませんでした」＋再試行<br>**更新が必要・期限切れ・オフライン** | ホームは1文字ごとに検索する。並びは配信データの順のまま | `T/SearchStoreTests.swift` |
| 種別の絞り込み（ホームだけ） | `N/Features/Search/Views/SearchCategoryFilterMenu.swift` | 未知の種別は「すべて」にして知らせる | 教室・施設・サービス | `T/SearchMapIntegrationTests.swift` |
| 履歴 | `N/Features/Search/State/SearchHistoryStore.swift:10-36` | なし | 検索語と、ホームで開いた地点の2種類。各10件まで。メモリ上だけで、保存しない。ホームで条件が空のときは、地点の履歴→検索語の履歴→全地点の順で、どれか1つを出す（`N/Features/Search/Views/SearchRootView.swift:170-180`）。消去はホームだけ | `T/SearchStoreTests.swift` |

### 3.8 現在地

| 機能 | ファイル | 状態と文言 | 操作 | テスト |
|---|---|---|---|---|
| 現在地ボタン | `N/Features/Location/Views/CurrentLocationViews.swift:8-60` | 取得中・追従中・追従していない・取得できない・位置情報オフ | 権限の確認、取得、追従。**経路の案内を始めたとき、案内中にマップへ戻ったときは、自動で取得と追従を始める**（`N/Features/Location/State/CurrentLocationStore.swift:137-152`）。位置情報がオフなら何もせず、同じ案内で説明を繰り返さない。拡大・縮小だけなら追従を続け、動かしたら止める（`N/Features/Location/Models/CurrentLocationModels.swift:84-122`） | `T/CurrentLocationStoreTests.swift` |
| 権限の説明 | `N/Features/Location/Views/LocationPermissionExplanationView.swift` | 「現在地を使いますか？」。地図の上と、経路プレビューのシートの中に出る | 使う、後で | `T/LocationPermissionStoreTests.swift` |
| 使えない理由の表示 | `N/Features/Location/Models/LocationPermissionState.swift:128-175` | **権限拒否**、サービスがオフ、機能制限、**精度が足りない（おおよその位置）**、取得失敗 | 設定を開く、もう一度試す、出発地を自分で選ぶ | `T/LocationPermissionStoreTests.swift` |
| 構外の知らせ | `N/Features/Location/Views/CurrentLocationViews.swift:63-162` | 「構内から離れています」 | 構内に戻る | `T/CurrentLocationStoreTests.swift` |

### 3.9 経路

| 機能 | ファイル | 状態と文言 | 操作と遷移 | テスト |
|---|---|---|---|---|
| 経路プレビュー | `N/Features/Route/Views/RoutePreviewSheet.swift`、`N/Features/Route/State/RouteRequestStore.swift:76-124` | **位置情報の説明**：まだ尋ねていないとき（「後で」を含む）、経路より先にシートの中に出す（`N/Features/Route/Views/RoutePreviewSheet.swift:28-48`）<br>**読み込み中**：「経路を確認中」<br>成功、失敗、**期限切れ**（再試行あり）、**オフライン** | 案内を開始（再探索しない）。失敗の画面に、出発地の選び直しは無い | `T/Route/RoutePreviewTests.swift` |
| 出発地の選択 | `N/Features/Route/Views/ManualRouteOriginSheetView.swift`、`N/Features/Route/Data/ManualRouteOriginClient.swift` | **読み込み中**、**0件**：「選べる出発地がありません」、**失敗**、**期限切れ**、**オフライン** | 屋外の到達ノードを持つ地点だけを選べる。選ぶとプレビューを通らずに案内を始め、その出発地を以後のプレビューにも使う | `T/Route/ManualRouteOriginTests.swift` |
| 経路を出せない理由 | `N/Features/Route/Models/RoutePresentationModels.swift:62-110`、`N/Features/Route/Data/RouteRequestHandling+Bundle.swift:4-13` | 同じ地点、未接続、到達不能、対象外、未掲載、歩行経路が未公開、出発地が未設定 | 出発地の選び直し。マップの通知だけに出て、同じ地点・未接続・到達不能・出発地側の問題のときに限る（`N/Features/Route/State/RouteRequestStore.swift:167-177`） | `T/Route/BundleRouteSolverTests.swift` |
| 案内中の要約カード | `N/Features/Route/Views/RouteSummaryCardView.swift`、`N/Features/Route/Views/RouteSummaryPanel.swift` | 到着時刻、時間、距離、「屋内区間あり」、**オフライン** | 畳む、地図に戻る、終了。案内中はタブバーを隠す。「地図に戻る」の後は「案内中／経路へ戻る」の帯を出す（`N/Features/Map/Views/MapRootView.swift:76-84`、`:177-182`）。**期限が来ると案内を終える**（`RouteRequestStore.swift:141-144`） | `T/Route/RoutePresentationTests.swift` |
| 屋外のステップ一覧 | `N/Features/Route/Views/RouteStepListView.swift`、`N/Features/Route/Models/OutdoorRouteStepModels.swift` | 現在のステップの強調や自動送りは無い | 開閉 | `T/Route/OutdoorRouteStepTests.swift` |

プレビュー中・案内中・出発地の選択中は、地図データの版を切り替えない（`N/Application/AppShellModel.swift:56-62`）。

### 3.10 共通部品

| 機能 | ファイル | テスト |
|---|---|---|
| bundle の取得・検証・保存・期限・版の固定 | `N/Shared/Data/PublishedBundle/`（9ファイル） | `T/PublishedBundle/` |
| 色・余白・角丸・影・押下 | `N/Shared/Styles/NexusTheme.swift`、`N/Shared/Styles/NexusPressFeedback.swift` | `T/AccessibilityContrastTests.swift` |
| 地点の要約と読み上げ文（種別が未知なら出さない） | `N/Shared/Models/SpotSummary.swift` | `T/CanonicalSpotIDTests.swift` |
| 状態の表示、保存版のバナー、地点の行 | `N/Shared/Views/`（3ファイル） | なし |
| 読み上げ文、状態の文言 | `N/Shared/Models/EventAccessibilityText.swift`、`N/Shared/Models/NexusStateMessage.swift` | `T/AccessibilityTextTests.swift` |

## 4. まだ iOS に無い機能

上の表とは分けて書く。どれもコードには無い。3月のオープンキャンパスは 2027-03-27・28。

| 機能 | Issue | 決定記録 | 状態 | iOS の期限 | Android で効くこと |
|---|---|---|---|---|---|
| 屋内マップ・屋内経路（`mb` の2階・昇降口・地下1階） | #36、#38〜#44 | `docs/decisions/E5-0-indoor-map-approach.md`、`docs/decisions/E1-4-r5-indoor-features.md` | 方針と契約は決定。契約と Studio の検証は済み、iOS は未着手（`docs/decisions/E1-4-r5-indoor-features.md:261-266`） | 2/1 判定、3/5 審査提出（`docs/decisions/E5-0-indoor-map-approach.md:85-92`） | 配信は WGS 84 の GeoJSON で OS に依存しない。階段の立体表示は描画技術が未決（同 `:28-29`） |
| 地点の写真 | #287〜#289、NexusStudio#73、NexusInfra#35 | `docs/decisions/E2-8-spot-photos.md` | 方針は決定。契約の改訂から未着手 | 3/5 審査提出（#289） | 画像の URL を読む形で OS に依存しない |
| プッシュ通知 | #290〜#292、NexusStudio#74、NexusInfra#36 | 決定記録は未作成。#290 の本文の NT-D1〜D10 | 方針は決定。実装は指示待ち | 3月上旬に提出（NT-D4） | iOS だけが対象。Android を足すには方針の改訂が要る（§10.4） |
| 送迎バス | #293、#294、NexusStudio#75〜#79 | なし | 契約が未決 | 記載なし | bundle に載る予定で OS に依存しない |
| カウントダウン、スタンプラリー、カレンダー、回遊の分析 | #305〜#309 | なし | 案。採否は未定 | なし | 対象外でよい |

**部屋の地点の公開順に注意が要る。** 屋内に対応していないアプリでは「部屋は見つかるが経路が出ない」状態になる（`docs/decisions/E1-4-r5-indoor-features.md:205`、`:218`）。初回の Android 版が屋内に対応しないなら、同じ状態になる。

**Issue の本文だけを読むと誤る箇所がある。** #36・#38 の本文は SVG の作成を前提にするが、E5-0 が GeoJSON の重ね描きに置き換えた（`docs/decisions/E5-0-indoor-map-approach.md:102`）。

## 5. 移植の区分

- **L**：そのまま移せるロジック。OS の画面や地図に触れない
- **U**：Android で作り直す UI
- **O**：OS の API に依存する部分

### 5.1 bundle の取得・検証・保存

| 型・関数 | 区分 | 場所 | 移すときの注意 |
|---|---|---|---|
| `ParticipantBundleValidator.validate`・`checkInvariants`・`semanticMajorVersion` | L | `N/Shared/Data/PublishedBundle/ParticipantBundleValidator.swift:69-142`、`:203-357` | 最初に見つけた違反だけを返すので、検査の順序も仕様になる。SHA-256 は `MessageDigest` に替える |
| `ParticipantBundle` のデコード | L | `N/Shared/Data/PublishedBundle/ParticipantBundle.swift:26-36`、`:368-410`、`:458-471` | 「必須だが null 可」のキーの欠落は拒否する。未知の geometry 型は全体を拒否し、未知の `feature_type` は通す |
| `PublishedBundleStore`（`accept`・`confirmNotModified`・`etagForRevalidation`・`loadCurrent`） | L（ファイル操作は O） | `N/Shared/Data/PublishedBundle/PublishedBundleStore.swift:116-242` | 切替の確定点は `pointer.json` の原子的な置換だけ。最高受信版は旧版へ戻っても下げない |
| `PublishedBundleFetcher.performCheck`・`accept`・`confirmNotModified`・`recheckInterval`・`retryAfterInterval` | L（通信は O） | `N/Shared/Data/PublishedBundle/PublishedBundleFetcher.swift:147-280` | 実行中の確認には合流する。通信ライブラリのキャッシュを使わない |
| `CappedDataTask`（上限付きの受信） | O | 同 `:309` 以降 | 展開後のバイト数を数え、10 MiB で止める |
| `PublishedBundleUpdateScheduler` | L | `N/Shared/Data/PublishedBundle/PublishedBundleUpdateScheduler.swift:10-151` | OS から受けるのは、前面・背面の通知、通信の状態、時刻の大きな変更 |
| `PublishedBundleSnapshot.expiresAt`・`usable` | L | `N/Shared/Data/PublishedBundle/PublishedBundleSnapshot.swift:16-24` | ちょうど7日で失効する |
| `PinnedBundleSource` | L | `N/Shared/Data/PublishedBundle/PinnedBundleSource.swift` | 待機の後に状態を確かめ直す処理を残す |
| `ExternalSpotIDResolver` | L | `N/Shared/Data/PublishedBundle/ExternalSpotIDResolver.swift:19-46` | iOS の本体では使われていない（§12.1） |
| `NexusAPIConfiguration` | L | `N/Application/PublishedBundleRuntime.swift:8-36` | 通信の監視と保存先は O（同 `:62-74`） |

### 5.2 経路探索

| 型・関数 | 区分 | 場所 | 移すときの注意 |
|---|---|---|---|
| `RoutingEngine.findRoute`・`BinaryHeap` | L | `N/Features/Route/Engine/RoutingEngine.swift:58-136`、`N/Features/Route/Engine/BinaryHeap.swift` | 同点の順は、主指標、副指標、辺の数、辺 ID の列の辞書順。比較に許容差は無い |
| `RoutingGraph` と GeoJSON からの変換 | L | `N/Features/Route/Engine/RoutingGraph.swift:23-104`、`N/Features/Route/Engine/RoutingGraph+MapGeoJSON.swift` | 重複した ID は種別をまたいで全件除く。不正な辺は落として理由を残す |
| `BundleRouteSolver` の解決順、始点の優先順 | L（距離計算だけ O） | `N/Features/Route/Data/RouteRequestHandling+Bundle.swift:16-184` | プレビューの始点は、現在地に近い屋外ノード→手で選んだ出発地→**正門 `campus_n_001`** の順（`:147-168`）。正門の ID はコードに直書き。現在地は「ノードまでの距離 ≤ 誤差の半径」のときだけ接続する（`:170-183`） |
| `OutdoorRouteStepBuilder` | L | `N/Features/Route/Models/OutdoorRouteStepModels.swift:97-288` | 角度は 25°・45°・150° で分ける |
| `RouteSummaryFormatter`・`RoutePolylineBuilder` | L | `N/Features/Route/Models/RoutePresentationModels.swift:112-188` | `kotlin.math.round` は偶数への丸めで、Swift と違う（[公式](https://kotlinlang.org/api/core/kotlin-stdlib/kotlin.math/round.html)） |
| `RouteRequestStore`・`ManualRouteOriginStore` | L | `N/Features/Route/State/` | 通し番号で古い結果を捨てる |
| `Views/` の6ファイル | U | `N/Features/Route/Views/` | |

距離と時間は配信値の合計で、座標から計算し直さない（`N/Features/Route/Engine/RoutingEngine.swift:101-102`、`docs/decisions/E1-4-geojson-schema.md:121`）。

### 5.3 検索

| 型・関数 | 区分 | 場所 | 移すときの注意 |
|---|---|---|---|
| `SpotNameMatcher.normalize` | O（結果は L として固定する） | `N/Features/Search/Data/SearchClient+Bundle.swift:85-91` | ひらがな→カタカナ、全角半角・大小の統一、濁点の合成（NFC）、空白の統一（前後を除き、連続と全角を半角1つにする）を Foundation に頼っている。`①` や `㈱` は変わらないので NFKC では代えられない。`android.icu.text.Transliterator` は API 29 から（[公式](https://developer.android.com/reference/android/icu/text/Transliterator)） |
| 照合・絞り込み・並び | L | 同 `:25-83` | 名前と検索別名の部分一致。並びは配信順のまま |
| `SearchStore`・`SearchHistoryStore` | L | `N/Features/Search/State/` | |
| `Views/` の6ファイル | U | `N/Features/Search/Views/` | |

### 5.4 画面遷移

| 型 | 区分 | 場所 | 移すときの注意 |
|---|---|---|---|
| `AppRoute`（`guidanceArticle`・`allEvents` の2つ） | L | `N/Application/AppRoute.swift:8-12` | 地点詳細は画面ではなく、地図の上のカード |
| `AppRouter` | L | `N/Application/AppRouter.swift:12-60` | 3本のスタックと選択中のタブ |
| `AppRouteRequest`（8種） | L | `N/Application/AppRouteRequest.swift:37-46` | 画面は行き先のタブを決めない |
| `AppRouteCoordinator.handle` | L | `N/Application/AppRouteCoordinator.swift:51-89` | 地点の読み込みを終えてからタブを切り替える |
| `AppShellModel` | L（位置情報の組み立てだけ O） | `N/Application/AppShellModel.swift` | 検索の状態はホームと地図で別、履歴だけ共有（`:45-51`） |
| `NexusAppShell`・`AppDestinationView` | U | `N/Application/` | |

### 5.5 地図・現在地・その他

| 対象 | 区分 | 注意 |
|---|---|---|
| `CampusMapContent(bundle:)`・`representativePoint` | L | 度のまま外積を取ると桁落ちするので、最初の点を原点に移す（`N/Features/Map/Data/CampusMapContent+Bundle.swift:86-185`） |
| `CampusMapHitTest` | L | 形を 5 m か 22 pt 相当の大きい方まで広げる。全部が平面計算 |
| `CampusMapZoomPolicy` | L（入力の単位だけ変える） | MapKit のカメラ距離が前提（`N/Features/Map/Models/CampusMapZoomPolicy.swift:55-61`） |
| `CampusMapCameraPolicy` | O | 0.5 と 0.92 は MapKit での実測値、1200 m はオーナーが決めた値（`N/Features/Map/Models/CampusMapCameraPolicy.swift:19-30`）。どれも写さない |
| `CampusMapFocus` | L（幅の係数だけ O） | |
| `MapStore`・`MapContentStore`・`MapContentState` | L | |
| `MapKitMapSurfaceView` | O＋U | 738行。操作・追従の配線に単体テストが無い。Android で最も新しい危険が集まる（推測） |
| `CurrentLocationStore` | L | 外部との境界は2つの protocol だけ |
| `LocationPermissionStore` | L（意味を変える） | 一時的な正確な位置（`N/Features/Location/State/LocationPermissionStore.swift:179-183`）に当たる API が無い |
| `CoreLocationUpdatesProvider`・`CoreLocationPermissionProvider` | O | |
| `HomeEventProjection`・`HomeDayOverviewProjection`・`EventListProjection`・`SpotEventProjection` | L | 日時は JST 固定 |
| `BundledGuidanceCatalog` の検証と目次の割り当て | L | 原稿 JSON に SF Symbols の名前が入っている（`N/Resources/Guidance/GuidanceArticles.json:12`、`:56`） |
| `GSIAttribution` | L | 一字一句変えない |
| `NexusTheme` の値 | L（部品は U） | |
| `HomeStore`・`HomeClient`・`EventListStore`・`EventListClient`・`GuidanceStore`・`GuidanceClient`・`GuidanceMenu`・`GuidanceModels` | L（同梱ファイルの読み込みだけ O） | `N/Features/Home/`・`EventList/`・`Guidance/` の State・Data・Models |
| `LocationPermissionState`・`CurrentLocationModels` | L（意味を変える） | 文言が iOS の設定の名前を含む（`N/Features/Location/Models/LocationPermissionState.swift:140-152`） |
| `BundleSpotCatalog`・`SpotSummary`・`EventAccessibilityText`・`NexusStateMessage` | L | アイコンの名前だけ対応表が要る |
| ホーム・イベント一覧・案内・現在地の `Views/`、案内の `Components/`、`N/Shared/Views/` | U | 表示の条件（中止には経路を出さない、など）は §3 を正とする |
| `MapRootView`・`SpotDetailCardView`・`SpotEventSectionView`・`MapSearchPanelView`・`CampusMapMarkers`・`MapGSIAttributionView`・`MapSurfaceStateView` | U | カードの優先順位と余白の計算だけ L |
| 各機能の `Fixtures/`、`LocationFixLog` | 移さない | DEBUG 用。入力の値は試験データに使える |
| `NexusAvailabilityShims`（Liquid Glass） | 移さない | iOS 26 以降の見た目のため |

移さなくてよいコード：呼び出し元が無い `N/Shared/Styles/NexusSearchTransition.swift`、試験だけが呼ぶ `RouteRequestStore.recalculate`（`N/Features/Route/State/RouteRequestStore.swift:48`。契約との関係は §12.1 の D21）。

## 6. 配信契約と API

### 6.1 判定

**今の API をそのまま使える。** 使うのは `GET /api/v2/bundle` だけである。

| 観点 | 事実 | Android での意味 |
|---|---|---|
| 認証・OS の判定 | 無い（`docs/decisions/E2-5-participant-data-delivery-v2.md:152`、`apps/public-api/Controllers/BundleController.cs:23`） | 鍵も登録も要らない |
| CORS | 許可は `/health` だけ（`apps/public-api/Program.cs:47-57`） | ネイティブの通信には関係しない |
| レート制限 | `/api/logs` だけ。bundle には無い（`docs/decisions/E2-5-participant-data-delivery-v2.md:207`） | 端末が増えても 429 は出ない。将来の予備策はあるので、処理は作る |
| 圧縮 | public-api は圧縮せず、Caddy が行う（同 `:174`） | `Accept-Encoding` を自分で付けない。付けると自動で展開されない（推測） |
| 本番の状態 | 【実測】版6、schema `2.1.0`、61,688 バイト、地点15、イベント0、`Nexus-Recheck-After: 300` | 手元の確認に使える。イベントの表示は試験データで確かめる |

### 6.2 Android が守る規則

出典の行は `docs/decisions/E2-5-participant-data-delivery-v2.md`。

| 規則 | 値 | 契約 | iOS の実装 | Android での注意 |
|---|---|---|---|---|
| 全量を1回で取る | 1回の GET | 458 | `N/Shared/Data/PublishedBundle/PublishedBundleFetcher.swift:147` | 差分取得は無い |
| ETag | 解釈せず保存し、そのまま `If-None-Match` に送る。接尾辞も残す | 466 | 同 `:157-160` | HTTP のキャッシュ機能を使わない（467） |
| 完全性の照合 | 展開後のバイト列の SHA-256、長さ、版。ETag は使わない | 459 | `N/Shared/Data/PublishedBundle/ParticipantBundleValidator.swift:69-100` | 文字列に変える前のバイト列で計算する。`Content-Length` は使わない |
| 照合ヘッダー | 200 では4種すべて必須。304 には Schema と Length が付かない | 162-177 | `PublishedBundleFetcher.swift:220-258` | 304 で4種を求めると常に失敗する |
| 大きさの上限 | 展開後 10 MiB | 465 | `ParticipantBundleValidator.swift:63` | `Nexus-Bundle-Length` が上限を超えていれば、本体を読まずに閉じる（`PublishedBundleFetcher.swift:388-399`）。受信中も数え、超えたら止める |
| 原子的な切替 | 一時書き込み、検証、置換。旧版を1世代残す | 460 | `PublishedBundleStore.swift:324-343` | バックアップの対象から外す |
| 版を戻さない | 保存済みより小さい版を採用しない。版番号は飛ぶ | 89、461 | 同 `:167-174` | `Long` で持つ。接続先ごとに保存先を分ける |
| 版の固定 | 表示中・案内中は差し替えない | 462 | `PinnedBundleSource.swift`、`N/Features/Map/State/MapStore.swift:62-83` | 地図・詳細・経路は同じ固定から読む |
| 未知のメジャー版 | 保存版を使い続け、更新が必要と示す | 463 | `ParticipantBundleValidator.swift:79`、`:94-97` | bundle と GeoJSON の両方を見る |
| 未知の項目 | 無視する | 463 | `ParticipantBundle.swift:7` | JSON Schema は未知の項目を拒否するので、端末の検証に使わない |
| 未知の種別 | `kind` は種別を出さない（349-350）。地図の `feature_type` などは無視する（`docs/decisions/E1-4-r5-indoor-features.md:37`） | 左記 | `N/Features/Route/Engine/RoutingGraph+MapGeoJSON.swift:17-18` | enum で厳密に受けると、全体を捨ててしまう |
| 確認の時期 | 起動時と前面復帰時だけ。定期の確認をしない | 468 | `PublishedBundleUpdateScheduler.swift:46-58` | 画面の回転で確認しない。WorkManager で定期取得しない |
| 最小間隔 | `Nexus-Recheck-After` を 60〜3600 秒に収める。無ければ 300 秒 | 469 | `PublishedBundleFetcher.swift:261-266` | |
| 再試行 | 429・503 は `Retry-After`。ほかは指数バックオフとゆらぎ | 468 | `PublishedBundleUpdateScheduler.swift:106-129` | |
| 手動の再読み込み | 用意し、最小間隔を守る。間隔内は保存版と最終確認を示す。`Retry-After` の待ち時間の間も通信しない | 470 | 失敗画面の再試行だけ | 契約に合わせる（§12.1） |
| 旧 ID の解決 | bundle の外から来た ID だけを、`spots[].id`→`id_aliases[].alias` の順に1段だけ解決する。無ければ「未掲載」 | 471-478 | 本体では未使用 | 案内記事の関連地点で使う。入力と結果をログに残さず、送らない。解決したことを画面に出さない。保存するなら解決後の ID |
| 7日の期限 | 最後の 200 か、照合できた 304 から7日。**表示と経路の案内を止め、再試行を出す**。データは消さず、確認できれば再開する | 479-481 | `PublishedBundleSnapshot.swift:16-24`、`RouteRequestStore.swift:141-144` | 表示中や案内中に期限が来た場合も同じ |
| 保存版の表示 | 版、公開日時、最終確認日時 | 464、482 | `N/Shared/Data/PublishedBundle/BundleSpotCatalog.swift:77-97` | |
| 初回 | データを同梱しない。初回は通信が要る | `docs/v1.0-scope.md:68` | 同左 | |

契約に書かれていないこと：端末の時計のずれ、開催日や枠の未知の `status` の扱い。iOS は時計を補正せず、`cancelled` 以外を通常として扱う。

### 6.3 変更の要否

| 対象 | 要否 | 理由 |
|---|---|---|
| public-api、Caddy、TLS、レート制限 | **不要** | §6.1 |
| bundle の契約と payload | **不要** | iOS 専用の項目は無い。E2-5 §6 の主語が「iOS」なので、Android も従う旨の文書の改訂は要る |
| NexusStudio | **不要**（表示の改善は任意） | §10.1 |
| NexusInfra | **不要** | App Links を使うときも `web/` にファイルを置くだけで足りる見込み（推測） |
| 公開サイト `web/` | **要** | §10.1 |
| 来場者ログ | 送らないので不要 | iOS も送らない（`docs/decisions/E8-4-r1-log-rate-limit-campus-nat.md:12`）。送るなら #299 の修正が先 |

## 7. 地図に求める条件

### 7.1 データ

- RFC 7946 の `FeatureCollection` 1つ。座標は `[経度, 緯度]` の WGS 84、小数6桁（`docs/decisions/E1-4-geojson-schema.md:193-197`、`docs/decisions/E1-5-coordinate-reference-system.md:13`、`:35`）。
- 【実測】本番の版6は、建物14・正式入口13・屋内ノード13・屋外ノード35・歩行辺39・目印1。穴のある建物は `lbh` の1棟。
- 階は `nexus.floors[]` にある。ID の文字から建物や階を推測しない。地下1階の部屋の ID は `mb_1f_*` のままである（`docs/decisions/E5-0-indoor-map-approach.md:50`）。
- 次の minor（2.2.0）で、階の外形・区画・開口・階段の4種別が加わる（`docs/decisions/E1-4-r5-indoor-features.md`）。

### 7.2 描画と操作

| # | 条件 | iOS の値 | 根拠 |
|---|---|---|---|
| M1 | 建物の塗り（穴を含む）。輪郭線は描かない | 通常と選択中の2色、明暗の2組 | `N/Features/Map/Views/MapKitMapSurfaceView.swift:125-145`、`N/Shared/Styles/NexusTheme.swift:60-66` |
| M2 | 建物名・ピンの文字はアプリが描く | 地図側の文字は通信断で消えた | `docs/decisions/E3-1-mapkit-adoption.md:34` |
| M3 | 経路線は縁と芯の二重。屋内は破線 | 屋外 9/5、屋内 7/4 | `MapKitMapSurfaceView.swift:328-339` |
| M4 | 始終点を最前面に出す | | 同 `:173-176`、`:595-646` |
| M5 | 建物の形をタップで選べる | 5 m か 22 pt の大きい方まで広げる | `N/Features/Map/Models/CampusMapHitTest.swift:20-34` |
| M6 | 利用者の操作とアプリの移動を区別できる | 追従の停止と、経路の収め直しに使う | `MapKitMapSurfaceView.swift:189-213` |
| M7 | 検索欄やカードに合わせて余白を変えられる | | `N/Features/Map/Views/MapRootView.swift:150-156` |
| M8 | 傾けない。背景の施設名を出さない | | `N/Features/Map/Models/CampusMapCameraPolicy.swift:45-53` |
| M9 | **通信断でも、建物・建物名・ピン・経路が出る** | iOS はシミュレーターで確認 | `docs/decisions/E3-1-mapkit-adoption.md:29-56` |
| M10 | 国土地理院の字句と、地図側の出典を同時に見せる | 省略せず折り返す | `N/Features/Map/Views/MapGSIAttributionView.swift:42-57` |
| M11 | 個々のピンを読み上げ、選べる | 「建物、名前」など | `MapKitMapSurfaceView.swift:457-535` |
| M12 | 拡大の段階で教室のピンを出し分ける | 表示の幅が構内の 0.6 倍以下、**またはカメラの距離が 1,440 m 以下**で詳細。寄れる下限のため、今の構内では後者だけが働く見込み（計算。推測） | `N/Features/Map/Models/CampusMapZoomPolicy.swift:27-61` |
| M13 | 階ごとの形を重ねて切り替えられる（後続） | | `docs/decisions/E5-0-indoor-map-approach.md:19` |

### 7.3 MapKit を選んだ理由は Android でどこまで成り立つか

`docs/decisions/E3-1-mapkit-adoption.md` の理由ごとに見る。

| 理由 | Android では |
|---|---|
| OS の標準で、依存・ライセンス・更新の追従が要らない（`:17`） | **成り立たない。** Android に同じ位置付けの標準の地図は無い |
| GeoJSON を変換なしで渡せる（`:18`） | **成り立つ。** 経度と緯度の順だけ注意する |
| 塗り・ピン・回転・縮尺が宣言的な API で揃う（`:19`） | SDK による |
| 外部 SDK は依存・API キー・規約の管理が増える（`:26`） | SDK による。MapLibre はキーが要らない |
| 自前で描くと、拡大・回転・周辺との位置関係を自作することになる（`:27`） | 同じく当てはまる |
| 通信断でも構内の表示が欠けない（`:13`、`:58`） | 採用の条件として引き継ぐ。実機での確認が要る |

**座標を Apple の地図に合わせる決定は取り消されている。** 改訂3で合わせると決めたが、描き直す前に改訂4が取り消した（`docs/decisions/E1-4-r4-independent-geometry.md:13-17`、`:113`）。ただし後の表のとおり、7棟は Google Earth で描いたと記録されている。

寄れる距離の下限 1200 m は、コードでは Apple の建物とのずれを見せないためと説明し（`N/Features/Map/Models/CampusMapCameraPolicy.swift:6-30`）、E5-0 は構内全体を見せるためと書く（`docs/decisions/E5-0-indoor-map-approach.md:30`）。背景の地図が変われば、両方の目的を見て決め直す。

**建物の形の来歴は2種類ある。**

| 棟 | 来歴 | 根拠 |
|---|---|---|
| `ab`・`aptr`・`ar`・`dh`・`lbh`・`mb`・`ptb` | 国土地理院の基盤地図情報の外周線 | `map-data/normalized/building-provenance.csv:2-8` |
| `amh`・`ctc_main`・`ctc2`・`dvh`・`hgr_a`・`hgr_b`・`sab` | 既存の構内作業データ。精度は未検証。改訂4は、この7棟を「**Google Earth でポリゴンを置く機能を使い、実測値と照らし合わせながら描いた**」と記録し、Apple・Google の地図に由来するものとして再利用しないと決めていた。その後 2026-12-10 に、オーナーが時間の制約を理由に採用した | 同 `:9-15`、`docs/decisions/E1-4-r4-independent-geometry.md:150`、`:156`、`:172-178` |

国土地理院の最適化ベクトルタイルと公開中の bundle を重ねた計算では、前の7棟は頂点の差が 0.1〜0.2 m で、後の7棟は背景に建物が無かった。この計算は比較の担当が1回行ったもので、再現の確認はしていない。

### 7.4 地図 SDK の事実

| 項目 | MapLibre Native | Google Maps SDK | Mapbox | 背景なしの自前描画 |
|---|---|---|---|---|
| ライセンス・鍵 | BSD 2-Clause、鍵は不要（[公式](https://github.com/maplibre/maplibre-native)） | 鍵と、課金を有効にしたプロジェクトが必須（[公式](https://developers.google.com/maps/documentation/android-sdk/get-api-key)） | 独自ライセンス、トークンが必須（[公式](https://docs.mapbox.com/android/maps/guides/install/)） | なし |
| 料金 | SDK は無料。背景の提供元による | 地図の表示は無料・無制限（[公式](https://developers.google.com/maps/billing-and-pricing/pricing)）。map ID を付けると課金の対象（[公式](https://developers.google.com/maps/documentation/android-sdk/map-ids/mapid-over)） | 月間 25,000 人まで無料（[公式](https://www.mapbox.com/pricing)） | なし |
| Google Play 開発者サービス | 不要 | 必要（[公式](https://developers.google.com/maps/documentation/android-sdk/config)） | 不要（未確認） | 不要 |
| 通信断での自前の図形 | ソース上は残る作り。実機は未確認 | 公式の記述が見つからない | 背景も範囲を決めて保存できる | 影響なし |
| 屋内の階の重ね描き | GeoJSON の層を切り替える | Polygon で重ねる。自前の階データを渡す API は見当たらない | 層を切り替える | 自作 |
| プライバシー | SDK からの収集は見当たらない（未確認） | 端末情報や仮名の識別子を自動で送る（[公式](https://developers.google.com/maps/documentation/android-sdk/play-data-disclosure)） | 位置を含む情報を送る報告がある（[Issue](https://github.com/mapbox/mapbox-maps-android/issues/2744)） | なし |
| 注意 | 既定の配布物は Vulkan。OpenGL 版が別にある（[公式](https://github.com/maplibre/maplibre-native/blob/main/platform/android/docs/artifacts.md)） | Compose 版は約1年で大きな版上げが4回（[公式](https://github.com/googlemaps/android-maps-compose/releases)） | 既定の配布物は 16 KB ページに非対応（[公式](https://docs.mapbox.com/android/maps/guides/)） | 慣性・投影・カメラを自作 |

**§7.2 の条件との対応。** ○は公式の API かソースで確かめたもの、△は自作が要るもの、？は未確認。実機では、どれも試していない。

| 条件 | MapLibre Native | Google Maps SDK | Mapbox | 自前描画 |
|---|---|---|---|---|
| M1 塗り（穴） | ○ GeoJSON の塗りの層 | ○ `addHole` | ○ 塗りの層 | △ |
| M2 建物名・ピンの文字 | △ Compose の重ね描き | ○ Compose のピンを画像にして置く | ○ 任意の部品を地図上に置ける | △ |
| M3・M4 経路線と始終点 | ○ 線の層を2枚 | ○ 線を2本、重なり順あり | ○ | △ |
| M5 建物のタップ | △ 座標に変えて自前で判定 | △ 同左 | △ 同左 | △ |
| M6 操作の区別 | ○ 動いた理由の定数 | ○ 動いた理由の値 | ○ 操作の通知（詳細は未確認） | △ |
| M7 余白 | ○ カメラの余白。累積する不具合の報告があり確認が要る（[Issue](https://github.com/maplibre/maplibre-native/issues/3197)） | ○ `setPadding` | ○ | △ |
| M8 傾き禁止、施設名なし | ○ スタイルを自分で持つ | ○ 操作の設定とスタイル | ○ | ○ |
| M9 通信断 | ？ ソース上は残る | ？ 公式の記述なし | ？ | ○ 外部に頼らない |
| M10 出典の併置 | ○ 表示を自作できる。背景の提供元の出典は必須 | ○ ロゴと出典を隠せない。位置は余白で動かす | ○ ロゴと出典が必須 | ○ 国土地理院だけ |
| M11 ピンごとの読み上げ | △ 重ねた部品に付ける | △ ピンが画像になるので別に作る | △ 置いた部品に付ける見込み（未確認） | △ |
| M12 段階の出し分け | △ 自前の計算 | △ | △ | △ |
| M13 屋内の階 | ○ 層の絞り込み | △ 図形の出し入れ | ○ 層の絞り込み | △ |

**鍵の管理：** Google Maps の鍵はアプリに入るので秘密にはできない。パッケージ名と署名の指紋、使える API で制限する（[公式](https://developers.google.com/maps/documentation/android-sdk/get-api-key)）。Play の署名鍵の指紋の登録も要る。Mapbox も公開トークンをアプリに入れる。MapLibre と自前描画には鍵が無い。

- 【実測】`org.maplibre.gl:android-sdk-opengl` 13.8.1 は minSdk 23。マニフェストに、位置情報と Wi-Fi の状態の権限が最初から入っている。
- `maplibre-compose` 0.22.0（2026-12-17）は、描画エンジンを実験的な Rust 製へ替えた。作者は「bugs are still likely lurking」と書いている（[公式](https://github.com/maplibre/maplibre-compose/releases/tag/v0.22.0)）。

### 7.5 背景の地図の入手先

| 候補 | 利用条件 | 注意 |
|---|---|---|
| 国土地理院 最適化ベクトルタイル（PMTiles 版） | コンテンツ利用規約に従い、「国土地理院最適化ベクトルタイル」などと出典を示す | **試験公開**。基本測量成果とは位置付けられていない（[公式](https://github.com/gsi-cyberjapan/optimal_bvmap)）。分割ファイル版は更新を止めており、使わない |
| 地理院タイル（画像） | リアルタイムに読むなら申請は不要。出典と、地理院タイル一覧のページへのリンクが要る（[公式](https://maps.gsi.go.jp/development/ichiran.html)） | 建物と文字が画像に入っている |
| Protomaps（OpenStreetMap） | 必要な範囲を切り出して自分で配れる。OpenStreetMap の出典が必要（[公式](https://docs.protomaps.com/basemaps/downloads)） | 構内周辺のデータの充実度は未確認 |
| OpenFreeMap | 無料、鍵は不要 | 予告なく終わることがある（[公式](https://openfreemap.org/tos/)） |

背景のデータをアプリに同梱してよいかは、国土地理院のタイルについては未確認。

## 8. 位置情報

### 8.1 iOS の今の決まり

| 項目 | 値 | 根拠 |
|---|---|---|
| 経路プレビューで始点を待つ時間 | 最大 2 秒。取れなければ手で選んだ出発地か正門 | `N/Features/Location/Data/LocationUpdatesProviding.swift:23-50` |
| 最初の点を待つ時間（マップ） | 15 秒 | `N/Features/Location/Models/CurrentLocationModels.swift:53-59` |
| 使う点の誤差の上限 | 50 m | 同上 |
| 間引き | 1 秒 | 同上 |
| 構内の余白 | 100 m | 同上 |
| 経路の始点に使う点の古さ | 15 秒以内 | 同 `:12-16` |
| 背面 | 取得しない | `N/Features/Location/Data/LocationUpdatesProviding.swift:78` |
| おおよその位置 | 点にも始点にも使わない | 同 `:92-94` |
| 送信 | しない | `apps/nexus-ios/Config/Info.plist:12-19` |

これらは「仮の値」で、電池の計測記録は空のままである（`docs/verification/ios-gps-battery-check.md:349-351`）。

本番の青い点は MapKit が描いていて、50 m の制限は点の位置に効かない（`N/Features/Map/Views/MapKitMapSurfaceView.swift:306-325`）。Android で自前の点を描くなら、この差をどう扱うか決める。

### 8.2 Android で意味が変わること

| iOS | Android | 出典 |
|---|---|---|
| 権限と精度は別の設定 | 正確とおおよそを同時に求め、利用者が選ぶ。「おおよそ」だけの許可がある（Android 12 以降） | [公式](https://developer.android.com/develop/sensors-and-location/location/permissions/runtime) |
| 一時的に正確な位置を求める | 同じ API は無い。正確への格上げを、もう一度求める | 同上 |
| 拒否は1種類 | 同じ権限を2回以上拒否すると、ダイアログが出なくなる | [公式](https://developer.android.com/training/permissions/requesting) |
| 未要求が分かる | `shouldShowRequestPermissionRationale` だけでは、未要求と再要求不可を見分けられない（推測）。要求した記録を保存する | 同上 |
| 精度を下げると点を消す | 正確からおおよそへ下げると、**アプリのプロセスが再起動される** | [公式](https://developer.android.com/develop/sensors-and-location/location/permissions/runtime) |
| 誤差の半径 | `getAccuracy()` は 68% の信頼度の半径。iOS と同じ意味かは未確認。50 m の制限と始点の接続に影響する | [公式](https://developer.android.com/reference/android/location/Location) |
| 低電力モード | 端末により、画面が消えている間は GPS を止める・間引くことがある。前面だけで使うので、影響は画面を消したときが中心と見込む（推測） | [公式](https://developer.android.com/reference/android/os/PowerManager) |
| 長く使わない | 数か月使わないと権限が初期化される。年に数回のアプリでは起こりやすい（推測） | [公式](https://developer.android.com/topic/performance/app-hibernation) |

おおよその位置の精度は約 3 km² で（[公式](https://developer.android.com/develop/sensors-and-location/location/permissions)）、構内の案内には使えない。公式は、おおよそだけでも動くことを求めているので、出発地を手で選ぶ道を必ず残す。

## 9. 共有できる試験

### 9.1 区分

`func test` を数えた 699 件を、ファイル単位で見て分けた。ほかに UI テストが2ファイルある（`apps/nexus-ios/NexusUITests/`。Android では作り直す）。

| 区分 | 主なファイル（件数） |
|---|---|
| **同じ入力・同じ期待結果で共有できる** | `T/PublishedBundle/ParticipantBundleValidatorTests.swift`（47）、`T/PublishedBundle/BundleClientsTests.swift`（21）、`T/CampusMapHitTestTests.swift`（17）、`T/CampusMapContentBundleTests.swift`（17）、`T/HomeClientBundleTests.swift`（14）、`T/HomeDayOverviewProjectionTests.swift`（12）、`T/EventListProjectionTests.swift`（12）、`T/Route/RoutingEngineTests.swift`（11）、`T/Route/OutdoorRouteStepTests.swift`（10）、`T/PublishedBundle/ExternalSpotIDResolverTests.swift`（8）、`T/Route/DestinationNodeResolverTests.swift`（6）、`T/SpotEventProjectionTests.swift`（6）、`T/Route/RoutingGeoJSONDecodingTests.swift`（4）、`T/AccessibilityTextTests.swift`（8）、`T/CanonicalSpotIDTests.swift`（8）、`T/PublishedBundle/ParticipantBundleSchemaExampleTests.swift`（1）。計202 |
| **一部を共有できる** | `T/BundledGuidanceCatalogTests.swift`（36）、`T/SearchMapIntegrationTests.swift`（17）、`T/Route/BundleRouteSolverTests.swift`（14）、`T/CampusMapZoomPolicyTests.swift`（13）、`T/Route/RoutePresentationTests.swift`（11）、`T/GSIAttributionTests.swift`（8）、`T/MapContentStateTests.swift`（16）、`T/Route/ManualRouteOriginTests.swift`（14）、`T/CampusMapFocusTests.swift`（10）、`T/CampusMapContentTests.swift`（9）。計148 |
| **同じ観点で Kotlin に書き直す** | `T/CurrentLocationStoreTests.swift`（58）、`T/LocationPermissionStoreTests.swift`（45）、`T/PublishedBundle/PublishedBundleFetcherTests.swift`（28）、`T/PublishedBundle/PublishedBundleStoreTests.swift`（19）、`T/MapStoreTests.swift`（19）、`T/SearchStoreTests.swift`（19）、`T/PublishedBundle/PublishedBundleUpdateSchedulerTests.swift`（12）、`T/PublishedBundle/PinnedBundleSourceTests.swift`（10）、`T/AppRouteCoordinatorTests.swift`（15）、`T/HomeStoreTests.swift`（15）、`T/MapSnapshotTests.swift`（12）、`T/GuidanceStoreTests.swift`（11）、`T/EventListStoreTests.swift`（9）、`T/Route/RoutePreviewTests.swift`（9）、`T/AppRouterTests.swift`（6）、`T/AppRouteRequestTests.swift`（6）、`T/ClientBoundaryTests.swift`（6）、`T/MapCardLayoutTests.swift`（5）。計304 |
| **iOS だけのもの** | `T/CampusMapCameraPolicyTests.swift`（7）、`T/LocationFixLogTests.swift`（12）、`T/LocationStatusSheetLayoutTests.swift`（7）、`T/AccessibilityContrastTests.swift`（19。組み合わせと基準値は使える）。計45 |

### 9.2 今の置き場所

- JSON ファイルとして共有できているのは `docs/schemas/examples/participant-bundle-v2.example.json` だけ。iOS の5つのテストが、相対パスで直接読む（例 `T/PublishedBundle/ParticipantBundleSchemaExampleTests.swift:10-16`）。
- ほかは Swift コードの中にある。`T/PublishedBundle/BundleFixtures.swift` は辞書から JSON を作り、`N/Features/Route/Fixtures/RouteCheckFixtures.swift` と `N/Features/Search/Fixtures/SearchCheckFixtures.swift` は本体の DEBUG コードにある。
- SHA-256 は本体のバイト列で変わる。共有するときは、出来上がったバイト列を保存する。
- NexusStudio は、NexusMobile の JSON Schema をコピーで持ち、SHA-256 を試験で固定している（[Studio] `README.md:147`、[Studio] `apps/studio-api-tests/ParticipantBundleSchema.cs:8-14`）。元が変わっても自動では気づかない。

### 9.3 ずれやすい値

| 値 | iOS の結果 | Kotlin で起きること |
|---|---|---|
| `published_at` の小数7桁（【実測】`2026-12-11T17:51:18.3597711Z`） | 受け入れる | ミリ秒3桁に決め打ちした書式では読めない。iOS のテストに7桁の例は無い。契約は `+00:00` も許すが、古い Android の `Instant.parse` は読めないおそれがある（未確認）。`OffsetDateTime` で読む |
| 時間の丸め（150秒） | 2.5分を3分にする | `kotlin.math.round` は偶数へ丸めて2分にする。90秒はどちらも2分で、今の iOS の試験だけでは違いに気づけない |
| `ｶﾞｸﾓﾝ` と `がくもん` | 同じ `ガクモン` になる | 半角カナの濁点を合成する処理が要る |
| 前後・連続・全角の空白、タブ、改行 | 前後を除き、半角1つにまとめる | 自分で書く |
| `か` と結合文字の濁点 | `ガ` の1文字に合成する | `Normalizer` の NFC が要る |
| `①`、`㈱`、`〜` | 変わらない | NFKC を使うと変わってしまう |
| `2027-02-30`、`24:00` | 3月2日、翌日0時と読む | 既定の書式は例外。`ofPattern` で作った書式は、2月28日、翌日0時と黙って読む |
| `status` などの未知の値 | 通常として扱う | enum で厳密に受けると全体を捨てる |

iOS の結果は、Mac の Swift で同じ式を動かして得た。iOS の端末では確かめていない。

## 10. Studio・Infra・公開サイト・QR・通知

### 10.1 iOS が前提の箇所

| 場所 | 内容 | Android 版を公開するとき |
|---|---|---|
| `web/src/pages/top.tsx:9`、`:25-43`、`:52` | App Store のリンクとバッジだけ。「/ iOS」「iPhone で」 | 変更が必要 |
| `web/src/pages/privacy.tsx:46`、`:60`、`:85` | 対象は「iOS アプリ」、背景地図は「Apple MapKit」 | 変更が必要 |
| `web/privacy/index.html:7`、`web/index.html:7-8`、`web/src/components/Layout.tsx:106` | 説明文と題名が iOS だけ | 変更が必要 |
| `web/src/pages/tech.tsx:199`、`:219`、`:307` | 技術の説明が SwiftUI と MapKit | 変えたほうがよい |
| `docs/overview.md:9`、`:14`、`:37` | 公開サイトの目的を「アプリ（iOS）の告知」、機能を iOS に限定、QR の着地後は App Store へ案内、と決めている（#131） | **変更が必要**。決定の改訂を伴う |
| `docs/design-rules.md:59-64` | アプリの画面の枠とバッジの規則 | Android の扱いを足す |
| [Studio] `apps/studio-web/src/publishing/PublishReviewPage.tsx:519` | 「全iOS端末への反映完了を意味しません」 | 変えたほうがよい |
| [Studio] `apps/studio-web/src/ui/IPhoneFrame.tsx`、[Studio] `apps/studio-web/src/pages/events/editor/PreviewPanel.tsx` | iPhone の枠のプレビュー | 任意 |
| [Infra] `Caddyfile.pg17-with-studio` | iOS 専用の設定は無い | 不要 |

### 10.2 配信の経路

`api.nexus-app.jp`・`www.nexus-app.jp`・`studio.nexus-app.jp` は、同じ VPS の Caddy が受ける（[Infra] `docs/studio-hosting.md:11`、`:27-33`）。CDN は無い。公開サイトは静的ファイルで、`web/dist` の中身を手で置き換える（[Infra] `docs/pg17-public-edge.md:262-270`）。

Caddyfile は検査用のスクリプトで固定されている（[Infra] `scripts/validate-pg17-edge.py:24-43`）。1行でも足すと、検査も直す必要がある。

### 10.3 QR と外部リンク

- QR は公開サイトの `/?code=XXXX` を開く。値は使わず、トップに着地して App Store へ案内する（`docs/overview.md:37`、`web/src/pages/top.tsx:2`）。
- iOS の Universal Links も、Android の App Links も無い。`apple-app-site-association`・`assetlinks.json`・entitlements はどのリポジトリにも無い。
- 配布済みの QR があるかは未確認。

**App Links に必要なもの**（[公式](https://developer.android.com/training/app-links/configure-assetlinks)）

| 必要なもの | Nexus での形 |
|---|---|
| `https://ホスト/.well-known/assetlinks.json`。`application/json`、HTTPS、リダイレクトなし | `web/public/.well-known/assetlinks.json` を足し、`www.nexus-app.jp` から配る |
| 署名の指紋 | Play のアプリ署名鍵のもの。手元のアップロード鍵ではない。新しいアプリは鍵が3つになり、全部を登録する（[公式](https://support.google.com/googleplay/android-developer/answer/9842756)） |
| `autoVerify` を付けた intent-filter | ホストは `www.nexus-app.jp` だけ |
| パスの切り分け | 今の QR はパスが `/` なので、そのまま使うとトップページへのリンクもアプリが奪う。QR 専用のパスを足すのが安全（推測） |

`code` を地点の表示に使うなら、「値は使わない」という決定（`docs/overview.md:37`）の変更になる。

### 10.4 通知

iOS の方針（#290）は、自前の APNs 送信（NT-D1）と、専用サービスの新設（NT-D5）。FCM のトピックなどの外部サービスは、自前の送信が重すぎる場合の代替にとどめる（NT-D1）。対象は iOS だけと明記している（論点11）。

Android を加える場合の差は次のとおり。

| 領域 | 差 |
|---|---|
| 方針 | 閉じているアプリへすぐ届けるには FCM が要る（推測）。NT-D1 と論点11の改訂が先 |
| 受け口と表（#292） | 端末の種類を分ける列が要る。今の案は sandbox と production の区別だけで、保存する項目を限った NT-D9 の改訂も要る |
| 送信 | FCM の HTTP v1。サービスアカウントの鍵の保管が要る（[公式](https://firebase.google.com/docs/cloud-messaging/send/v1-api)） |
| 識別子 | FCM は token から Firebase Installation ID へ移る途中で、token の API は非推奨（[公式](https://firebase.google.com/docs/cloud-messaging/migrate/tokens-to-fids)） |
| アプリ | Android 13 以降は実行時の許可が要り、新規インストールでは既定でオフ（[公式](https://developer.android.com/develop/ui/compose/notifications/notification-permission)） |
| 申告 | Firebase が集める情報を Play に申告する（[公式](https://firebase.google.com/docs/android/play-data-disclosure)） |

FCM のトピックなら、自前のサーバーに識別子を置かずに全員へ送れる（[公式](https://firebase.google.com/docs/cloud-messaging/topic-messaging)）。保存する項目を限る NT-D9 の考えとは合うが、#290 の方式の比較では、第三者の SDK に識別子を渡す点が難点とされた（案 C）。

## 11. iOS との差が残る点

Android で同じにできない、または同じにしないほうがよい点。

| 項目 | iOS | Android |
|---|---|---|
| 背景の地図 | Apple の地図 | 別の提供元。見た目と、寄れる限度が変わる |
| 現在地の点 | OS が描く | 自前で描く |
| 一時的な正確な位置 | ある | 無い |
| 向き | 縦だけ | 対象 API 36 以上では、最小幅 600dp 以上の画面で、縦の固定が既定で効かない。36 の間だけ除外を指定でき、37 ではできない（[公式](https://developer.android.com/about/versions/16/behavior-changes-16)） |
| 戻る操作 | 左端のスワイプ | システムの戻る。検索やカードを閉じる順を決める |
| 文字の拡大 | AX5 まで上限なし | Android 14 以降は最大 200%、非線形。それより前は上限が小さい（推測）（[公式](https://developer.android.com/about/versions/14/features)） |
| タップ領域 | 44 pt | 48 dp（[公式](https://developer.android.com/develop/ui/compose/accessibility/api-defaults)） |
| 見た目 | Liquid Glass、SF Symbols | 使わない |
| 補足の文字の色 | `secondaryLabel`（OS の設定と連動する前提で承認。`docs/decisions/M1-v1.0-spec-decisions.md:27`） | 根拠が iOS 固有なので、4.5:1 を満たす色を別に決める |
| アプリの再起動 | 権限を変えても終了しない | 精度を下げると再起動する |

## 12. リポジトリ内の食い違い

どちらにも合わせず、記録だけする。

### 12.1 Android の仕様に効くもの

| # | 一方 | もう一方 |
|---|---|---|
| D1 | 404 は「掲載なし」、503 は「通信できない」と分けて表示する（`docs/decisions/E2-5-participant-data-delivery-v2.md:234`） | ホームとイベント一覧は分けず、どちらも「通信状態を確認して」と出す（`N/Features/Home/Data/HomeClient+Bundle.swift:21-23`、`:50-54`、`N/Features/EventList/Data/EventListClient.swift:28-30`）。更新が必要なときも同じ文言になる |
| D2 | 未知のメジャー版では保存版を使い続け、更新が必要と示す（E2-5 `:463`） | 保存版があると「保存版（最新未確認）」だけが出る。地図と検索では、更新の案内は保存版が無いときだけ（`N/Features/Map/Models/MapContentState.swift:58-63`） |
| D3 | 引っ張って更新などの手動の再読み込みを用意する（E2-5 `:470`） | 失敗画面などの「再試行」だけ |
| D4 | 案内記事の関連地点は解決器を通す（E2-5 `:471-476`） | `ExternalSpotIDResolver` は本体で使われていない |
| D5 | 記事の「経路を確認」は経路プレビューを開く（`docs/verification/v1.0-integration-test.md:78`） | `.route` を送り、プレビューを通らない（`N/Features/Guidance/Components/GuidanceRelatedPlaceView.swift:151`、`:161`、`N/Application/AppRouteCoordinator.swift:75-77`）。本番は既定の出発地を渡しておらず（`N/Application/NexusApp.swift:141`）、「出発地が設定されていません」になると読める。記事の画面には結果が出ず、案内の目次（`N/Features/Guidance/Views/GuidanceTopView.swift:17-28`）とマップに戻ると通知が出る。マップの通知からは出発地を選べる。**実機では未確認** |
| D6 | 受信はファイルへ流しながら数える（E2-5 `:465`） | メモリに溜める（`N/Shared/Data/PublishedBundle/PublishedBundleFetcher.swift:303-307`）。上限では止まる |
| D7 | 国土地理院の出典は「常時表示」（`docs/decisions/M1-v1.0-spec-decisions.md:21`） | 検索欄が覆う間は隠す（`docs/decisions/E1-4-r4-k3-gsi-procedure.md:128`） |
| D8 | 影と押下の色の値は `web/src/styles/theme.css` の `--elev-1/2/3`・`--state-pressed` を基にする（`docs/design-rules.md:35`） | その変数は今の `theme.css` に無い。影の値は `N/Shared/Styles/NexusTheme.swift:107-137` と Asset `ElevationShadow`、押下の色は Asset `StatePressed`（値は `docs/design-rules.md:42`）にある |
| D9 | **地図の**検索欄の案内は「学科・施設・イベントを検索」（`N/Features/Search/Views/SearchFieldView.swift:21-23`）、履歴が無いときは「教室名・施設名・イベント名で検索できます。」（`N/Features/Map/Views/MapSearchPanelView.swift:128`） | 調べるのは地点の名前と検索別名だけ（`N/Features/Search/Data/SearchClient+Bundle.swift:78-83`） |
| D10 | 経路の画面は候補の選択・逸脱の検知・到着の判定を持つ（`docs/phase1/route-ui-event-contract.md`） | iOS には無い。Android の要件にしない |
| D21 | 案内中の「現在地から再計算」を提供する（E2-5 `:482`、`docs/v1.0-scope.md:70`、`docs/decisions/M1-v1.0-spec-decisions.md:45`） | 案内中のカードに、再計算と出発地の変更のボタンを置かない。2026-12-11 の後からのオーナー決定（`N/Features/Route/Views/RouteSummaryCardView.swift:3-5`、#269） |
| D22 | 保存版で今後の枠が0件のとき、「すべて終了」と断定しない（`docs/decisions/E2-5-r1-event-delivery.md:107`） | 保存版でも「公開されているイベントは、すべて終了しています。」と出す。バナーは併せて出る（`N/Features/Home/Data/HomeClient+Bundle.swift:30-37`、`:60-65`） |

### 12.2 地図データと国土地理院

| # | 一方 | もう一方 |
|---|---|---|
| D11 | 14棟すべてが独立した資料になるまで本番に公開しない（`docs/decisions/E1-4-r4-independent-geometry.md:190`） | 7棟（§7.3 の Google Earth で描いたと記録のあるもの）は、既存の作業データをオーナーの判断で採用して公開した（`map-data/normalized/building-provenance.csv:9-15`） |
| D12 | アプリの表示は「建物の形の一部は、…独自に測量して作成しました」（`N/Shared/Models/GSIAttribution.swift:56`） | 記録は「追加の現地測量を行わず」（`map-data/metadata/nexus-campus-map-metadata.xml`）。一方、改訂4は元の形を「Google Earth でポリゴンを置く機能を使い、実測値と照らし合わせながら描いた」と書く（`docs/decisions/E1-4-r4-independent-geometry.md:150`）。実測を含むので誤りとは断定できないが、「独自に測量」と言えるかは、この来歴を踏まえてオーナーが決める。文言を Android に写す前に確認が要る |
| D13 | 最新版の再取得と台帳の記入は「未着手」（`docs/decisions/E1-4-r4-k3-gsi-procedure.md:188`） | 台帳には確認済みの記録がある（`map-data/normalized/building-provenance.csv:2`） |

### 12.3 古い記述

| # | 内容 |
|---|---|
| D14 | `docs/app-store-submission.md:180` は審査の提出が未チェック。実際は公開済み（`docs/design-rules.md:64`、【実測】App Store の公開日時 2026-12-12T22:44:07Z） |
| D15 | `docs/decisions/E2-5-r1-event-delivery.md:7` は「起案」のまま。本番の配信は 2.1.0 |
| D16 | `docs/verification/ios-a11y-check.md:80` は「必須 CI は単体試験を実行」。GitHub では iOS を試験しない（`docs/ios-ci.md:3`） |
| D17 | `docs/ios-native-migration-plan.md:3` は4タブ。実装は3タブ |
| D18 | `docs/branch-policy.md:7` は GitLab を既定とする。正本は GitHub（`README.md`） |
| D19 | `openapi/public.yaml:10` は「spot と地図の単一の版」。実際はイベントなどを含む |
| D20 | `docs/v1.0-scope.md:52` の屋内は SVG と `ptb` を含む。E5-0 は GeoJSON で `mb` だけ |

### 12.4 旧 Expo アプリをやめた経緯

2026-09-29 に削除した（`docs/v1.0-scope.md:24`）。基準コミットに、理由を正面から書いた決定記録は無い。

近い記録は2つある。#7 は、iOS に限った理由を「開発・検証範囲を抑えるため」「`web/`とiOSアプリの二重実装および機能同期の負担を避けるため」と書く。取り込まれていない決定記録 E0-6（コミット `07735a0`）は、Expo 版を正本として残す案を「二重実装の維持コストに見合わない」、両方を併存させる案を「機能同期の負担が発生」するとして退けた。どちらも iOS 向けの2つの実装の話で、Android の否定ではない。

**React Native の性能や欠陥は、理由に挙がっていない。** 「前にやめたから使えない」とは言えず、二重実装を避ける考えが根拠として残る。

## 13. 国土地理院の承認と Android 版

断定はしない。出典の行は `docs/decisions/E1-4-r4-k3-gsi-procedure.md`。

### 13.1 文書から分かること

- 承認は測量法第30条第1項の使用承認。目的は「アプリケーションソフト『Nexus 構内地図データ』作成のため」（`:18-19`）。この要約に OS の限定は無い。
- 使用期間は 2026-12-09〜2027-12-08。図面を更新しない限り、期限後も配布できると審査係から回答を得ている（`:21`、`:24`）。
- 条件(1)の字句 `測量法に基づく国土地理院長承認（使用）R 8JHs 652` を一字一句そのまま示す（`:30`）。
- 条件(2)の成果品の提出と URL の報告は、文書上は**準備済み・未提出**（`:31`、`:191`）。
- 公式の Q&A には、近い項目が2つある（[公式](https://www.gsi.go.jp/LAW/2930-qa.html)）。
  - Q1-24（二次利用）：「使用承認を得て作成した成果を更に複製・使用する場合は、申請は不要です」。承認を得た者からの許諾が前提。
  - Q1-25（増刷）：承認を得て作成した成果品の増刷は「引き続き承認番号を明示することにより申請不要です」。
- 同じ Q&A の Q5-2 は、承認番号と出所を「地図等が表示画面に表示されている間は、常に表示画面に見えるように」と求める。今の iOS は、検索欄が地図を覆う間だけ隠す（`:128`）。

### 13.2 文書から分からないこと

- 申請書の下書きは、配布の形を「App Store の無料アプリ・API 経由の配信・公開リポジトリ・不特定多数・無償」としている（`:180`）。判断の表も「無料の iOS アプリ（App Store）」と書く（`:86`）。**実際に提出した申請書の文面は、リポジトリに無い。**
- Android 版が「増刷」「二次利用」「別の製品」のどれに当たるのか。
- 使用承認で作った GeoJSON を配るのに、第29条の複製承認が別に要るか。文書でも未解決のまま（`:86`、`:100`）。
- **申請書の使用方法と、公開したデータの作り方が合っているか。** 下書きは「新しい7棟と入口を測って追加」とするが（`:177`）、公開したデータは追加の現地測量をせず、既存の作業データを採用した（`map-data/metadata/nexus-campus-map-metadata.xml`）。提出した申請書と照らす必要がある。
- 条件(2)の提出を Android 版でもう一度求められるか。
- 屋内の形を足すことが「図面の更新」に当たるか。**屋内の実測は 2027-01-14 か 15 の予定**で（`docs/decisions/E5-0-indoor-map-approach.md:87`）、基盤地図情報から作った外周の角を位置合わせに使う。承認は「あらかじめ」得るもの（`:74`）なので、この測量が今の承認に含まれるかは、実測の前に確かめたい。

### 13.3 審査係への質問文の案

送る前に、次の3つを済ませる。

1. 提出した申請書と承認書の控えを、§13.2 と照らし合わせる。公開したデータの作り方と違っていれば、その扱いを先に、または同じ連絡で尋ねる。
2. **承認条件(2)の成果品の提出と URL の報告を、先に済ませるか、同じメールで行う。** 記録では未提出である。
3. 屋内の実測（1/14 か 15）より前に届くように送る。

宛先は国土地理院の[成果品の提出](https://www.gsi.go.jp/LAW/2930-seika.html)のページにある審査係。質問5の最適化ベクトルタイルは基本測量成果ではないので、[公式の説明](https://github.com/gsi-cyberjapan/optimal_bvmap)にある問い合わせ先にも送る。〈 〉は、送る前に事実を確かめて埋める。

> 件名：測量成果の使用承認（国地情使 第652号）に係る成果品の配布先の追加についてのお尋ね
>
> 国土地理院 地理空間情報部 情報企画課 審査係 御中
>
> お世話になっております。令和8年12月9日付で測量法第30条第1項の使用承認（国地情使 第652号、R 8JHs 652）をいただきました〈申請者名〉と申します。
>
> 承認をいただいて作成した「Nexus 構内地図データ」は、現在、iPhone 向けの無料アプリと、アプリへデータを配信するサーバーで公開しております。成果品の提出と URL の報告は〈提出した日／本メールに添付〉です。
>
> このたび、同じデータを表示する Android 向けの無料アプリ（Google Play での配布）を検討しております。次の点をご教示いただけますでしょうか。
>
> 1. 承認をいただいて作成し、現在公開している地図データの内容を変えずに、Android 向けアプリでも表示・配布する場合、既存の承認の範囲と考えてよろしいでしょうか。新たな申請または届出、第29条の複製承認が必要でしたら、手続をお教えください。
> 2. 範囲に含まれる場合、表示する字句は「測量法に基づく国土地理院長承認（使用）R 8JHs 652」のままでよろしいでしょうか。
> 3. 成果品の提出と URL の報告は、Android 版についても改めて必要でしょうか。
> 4. 使用期間（令和9年12月8日まで）の後に、地図データを変えずに Android 版を新しく公開する場合、改めて承認は必要でしょうか。
> 5. Android 版の背景に「最適化ベクトルタイル」をリアルタイムに読み込んで表示し、その上に本データを重ねる場合、出典の明示のほかに必要な手続はございますか。構内周辺だけを切り出してアプリに同梱する場合はいかがでしょうか。
> 6. 使用期間内の令和9年1月中旬に、建物内の通路や部屋の形を独自に測量し、本データに追加する予定です。位置合わせに、基盤地図情報から作成した建物の外周の角を用います。測量の前に、新たな承認や届出は必要でしょうか。
> 7. 現在の iPhone 版では、検索中に地図の大部分が検索欄で覆われる間だけ、出典の表示を隠しています。この扱いで差し支えないでしょうか。
>
> 必要でしたら、申請書の控え、画面の写し、データの説明資料をお送りいたします。どうぞよろしくお願いいたします。
>
> 〈氏名・連絡先〉

## 14. Android の公式情報

### 14.1 OS の版と普及率

| 最低 API | 版 | 世界の累計 | 日本の推計 |
|---|---|---:|---:|
| 26 | 8.0 | 99.0% | 99.5% |
| **28** | 9 | **97.0%** | **98.7%** |
| 29 | 10 | 93.9% | 97.5% |
| 30 | 11 | 88.2% | 95.3% |
| 31 | 12 | 77.7% | 93.0% |

- 世界：【実測】[Android Studio の配布データ](https://dl.google.com/android/studio/metadata/distributions.json)。集計の時期は書かれていない。
- 日本：[StatCounter](https://gs.statcounter.com/android-version-market-share/mobile/japan) の 2026-12 の値からの計算。ウェブの閲覧に基づく推計で、公式の情報ではない。
- AndroidX の既定の下限は API 24（[公式](https://developer.android.com/jetpack/androidx/versions)）。

### 14.2 道具の版

| 部品 | 版 | 確かめたこと |
|---|---|---|
| Kotlin | 2.5.0 | 完全に対応するのは Gradle 8.14〜9.8.1、AGP 8.8.2〜9.4.1（[公式](https://kotlinlang.org/docs/gradle-configure-project.html)） |
| Android Gradle Plugin | 9.4.1 | 9.4 は API 37 まで、Gradle 9.6.0 以上、JDK 17（[公式](https://developer.android.com/build/releases/agp-9-4-0-release-notes)）。最新の 9.5.3 は Kotlin の対応表の外 |
| Kotlin のプラグイン | | AGP 9 からは `org.jetbrains.kotlin.android` を使わない。AGP が選ぶ Kotlin は古いので、版を指定する（[公式](https://developer.android.com/build/migrate-to-built-in-kotlin)） |
| Compose BOM | 2026.12.00 | 【実測】`ui` 1.13.1 は compileSdk 37.1 以上を求める（[公式](https://developer.android.com/develop/ui/compose/bom)） |
| MapLibre Native | 13.8.1（2026-12-22）、13.9.0（2026-12-29） | [公式](https://github.com/maplibre/maplibre-native/releases) |
| OkHttp | 5.5.1 | [公式](https://github.com/square/okhttp/releases) |
| kotlinx.serialization | 1.13.0 | [公式](https://github.com/Kotlin/kotlinx.serialization/releases) |
| Navigation 3 | 1.2.2 | [公式](https://developer.android.com/jetpack/androidx/releases/navigation3) |

### 14.3 Google Play

| 項目 | 内容 | 出典 |
|---|---|---|
| 登録料 | 25 米ドル、1回だけ | [公式](https://support.google.com/googleplay/android-developer/answer/6112435) |
| 年齢 | 18歳以上 | 同上 |
| 個人アカウントで公開される情報 | 法的な氏名、国、メール（無料アプリの場合） | [公式](https://support.google.com/googleplay/android-developer/answer/13628312) |
| 組織アカウント | D-U-N-S 番号（取得に最長30日）が必須。住所と電話も公開される | 同上 |
| 公開前テスト | 2023-11-13 より後に作った個人アカウントは、12人以上が連続14日以上参加するクローズドテストが必要 | [公式](https://support.google.com/googleplay/android-developer/answer/14151465) |
| 製品版の申請の審査 | 通常7日以内 | 同上 |
| 審査 | 数時間から最大7日、例外的にそれ以上。一般公開だけでなく、変更は公開の前に処理される。クローズドテストの最初の版にもかかると読める（名指しの記述は見つからず、推測） | [公式](https://support.google.com/googleplay/android-developer/answer/9859654) |
| 実機の確認 | 個人アカウントは、アプリを公開する前に、Android 10 以上の root 化していない実機での確認が要る | [公式](https://support.google.com/googleplay/android-developer/answer/14316361) |
| 対象 API | 新規と更新は 36 以上（2026-08-31 から） | [公式](https://developer.android.com/google/play/requirements/target-sdk) |
| 対象 API の次の引き上げ | 2027年8月に 37 と推測。公式の日付は未掲載 | |
| 正確な位置情報 | `ACCESS_FINE_LOCATION` を求める**すべてのアプリ**に申告が必要。2027-01-27 から順守が必須。Play Console の実際の画面は未確認 | [公式](https://support.google.com/googleplay/android-developer/answer/17033915) |
| 位置情報ボタン | 対象 API 37 以上では、一度きりの用途に必須。継続して使う中核の機能は除かれる | 同上 |
| データセーフティ | 何も集めなくても、フォームとプライバシーポリシーが必須 | [公式](https://support.google.com/googleplay/android-developer/answer/10787469) |
| 署名 | アプリの署名鍵は Google が持つ。アップロード鍵は失っても作り直せる | [公式](https://support.google.com/googleplay/android-developer/answer/9842756) |
| 形式 | AAB が必須 | [公式](https://developer.android.com/guide/app-bundle) |
| 16 KB ページ | 非対応の更新は 2027-02-01 から出せない | [公式](https://developer.android.com/guide/practices/page-sizes) |
| 名義の変更 | 個人から組織へ変えられる。逆はできない（逆は検索結果の要約だけで確認） | [公式](https://support.google.com/googleplay/android-developer/answer/16260648) |
| 開発者確認 | 2027年1月から世界で順に始まる。日本の開始日は未確認。Play で配るアプリはパッケージ名が自動で登録される | [公式](https://developer.android.com/blog/posts/android-developer-verification-2027) |
| アプリ ID | 英数字と `_` だけ。iOS の `jp.nexus-app.mobile` はハイフンを含み、使えない | [公式](https://developer.android.com/build/configure-app-module) |

### 14.4 手元の環境と CI

| 項目 | 状態 |
|---|---|
| 開発機 | Apple M4、メモリ 16 GB、空き 64 GB、macOS 27.3.1、Xcode 27.2 |
| Android | Android Studio と SDK（API 37.0、エミュレーター1台）は入っている。単体の JDK 17 は無く、`java` と `adb` は PATH に無い。API 37.1 と、API 28 のエミュレーターの画像の追加が要る |
| CI | `.github/workflows/ci.yml` のジョブはすべて `ubuntu-latest`。iOS は macOS が遅いため外した（`docs/ios-ci.md:3`） |
| CI での Android | `ubuntu-latest`（今は Ubuntu 26.04）に、API 37.1 と JDK 17 が入っている。既定の Java は 25 なので、`JAVA_HOME_17_X64` を指定する（[公式](https://github.com/actions/runner-images/blob/main/images/ubuntu/Ubuntu2604-Readme.md)） |

### 14.5 実装方式の事実

採点と結論は計画書 §2.1。作り直す量は iOS の行数（本体 20,403 行）で示す。

| 案 | iOS で変わるもの | 成熟度 | 主な危険 |
|---|---|---|---|
| Kotlin＋Jetpack Compose | なし | Kotlin と Compose は Android の標準 | 同じ規則を2回書く。丸め・文字・日時がずれやすい（§9.3） |
| Kotlin Multiplatform でロジックだけ共有 | 置き換える場合、経路・取得・検証・射影など。Xcode のビルドに Gradle の実行を足し、スクリプトのサンドボックスを切る（[公式](https://kotlinlang.org/docs/multiplatform/multiplatform-direct-integration.html)） | 本体は Stable（[公式](https://kotlinlang.org/docs/components-stability.html)）。Swift への出力は Beta で、iOS 18 以上が条件（[公式](https://kotlinlang.org/docs/native-swift-export.html)） | 公開中の中核を差し替える。iOS は CI で試験されない（`docs/ios-ci.md:3`） |
| Compose Multiplatform で UI も共有 | 全画面 | iOS 版は Stable（[公式](https://kotlinlang.org/docs/multiplatform/supported-platforms.html)） | Liquid Glass には SwiftUI の外枠が要る（[公式](https://kotlinlang.org/docs/multiplatform/ios-liquid-glass.html)）。地図は OS ごとに残る |
| Swift コードの Android 利用 | ロジックを部品に分け、Android で動かない OS の機能を切り離す | SDK は Swift 6.3 から正式（[公式](https://www.swift.org/blog/swift-6.3-released/)）。Kotlin との橋渡しの swift-java は 0.7.0（[公式](https://github.com/swiftlang/swift-java/releases)） | アプリが約60 MB 増える（Skip の記述。[公式](https://skip.dev/docs/modes/)）。橋渡しとネイティブのビルドを保守する |
| Flutter、React Native | 両OSで使うなら全画面。Android だけなら変わらない | どちらも安定版がある | MapKit と Liquid Glass を失うか、OS ごとの部品を足す。Android だけに使うと、二重実装のまま層が増える |

**最近の変更の中心は画面だった。** 2026-11-15 から基準コミットまでの、`N/` の Swift の追加と削除の行数（マージを除く）を、パスで分けて数えた。画面（`Views/`・`Components/`・`Shared/Styles/`）が 7,529 行、ロジック（`Data/`・`Engine/`・`Models/`・`State/`）が 3,906 行、その他が 891 行。画面は 61% を占める。

書き直しの危険は、bundle の保存と版の切替に集まる見込み（推測）。並行に動く処理の試験は共有できず（§9.1 の「書き直す」区分）、Kotlin で同じ観点の試験を書くことになる。

## 15. 未確認のまま残ったこと

| 項目 | 確かめ方 |
|---|---|
| Android 版の配布が国土地理院の承認に入るか | 審査係への質問（§13.3） |
| MapLibre で、初回起動からの通信断でも自前の図形が出るか | 計画の段階1で実機を使う |
| ピンの追従、読み上げ、長時間の安定性 | 計画の段階2の最初の試作 |
| 背景の地図の見た目、止まったときの挙動 | 計画の段階2 |
| 正確な位置情報の申告の実際の画面と、審査の日数 | Play Console |
| 夏のオープンキャンパスの日程 | 学校への確認 |
| 配布済みの QR の有無 | オーナーへの確認 |
| iOS の D5（案内からの経路）が実機でも起きるか | iOS 1.0 の実機 |
| 日本での開発者確認の開始日 | 公式ページの更新 |
