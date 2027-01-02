# Nexus Android版：実装計画書

- 作成日：2027-01-02
- 根拠：[移植前調査書](migration-survey.md)（以下「調査書」）。基準コミットと略記は調査書 §1 と同じ
- 状態：**計画。実装の着手は、オーナーの明示の指示と §11.1 のスコープ変更の後**
- 読み手：このリポジトリのオーナーと、後日 Issue に着手する Claude Code

## 1. 目的と範囲

### 1.1 目的

公開中の iOS アプリと同じ公開データを使い、Android の来場者に、構内の地図・経路・イベント・案内を届ける。iOS の開発を遅らせず、実質1名で保守できる量に収める。

### 1.2 目標の時期

- 着手：2027-03-27・28 のオープンキャンパスが終わった後の4月（2027-01-02 決定）
- 公開：**2027年夏の開催**を目標にする。日程は未確認で、分かった時点で §9.3 の逆算を行う。**開催が8月1日なら、開発に使えるのは3月29日から5月30日までの約9週間**しかない。間に合わなければ次の開催へ送る
- 3月までは、コードを書かない。待ち時間のある手続きと決定だけを進める（§7 の段階0）

### 1.3 初回リリースに含めるもの

公開中の iOS 1.0 と同等の機能（2027-01-02 決定）。

- 3タブ（ホーム・マップ・案内）
- 開催日カード、次のイベント、この後のイベント、すべてのイベント
- 地点の検索（ホームとマップ）
- 屋外の構内地図、地点の詳細
- 出発地の選択、経路プレビュー、経路の案内、屋外のステップ一覧
- 現在地の表示と追従
- 案内の記事と「このアプリについて」
- 保存したデータでのオフライン表示（最終確認から7日まで）

### 1.4 初回リリースに含めないもの

| 項目 | 扱い |
|---|---|
| 屋内マップ・屋内経路、写真、プッシュ通知、送迎バス | 後続版。iOS で仕様が固まってから作る（§7 の後続） |
| 来場者ログの送信 | 送らない。iOS と同じ |
| QR からアプリを開く機能（App Links） | 後続版。iOS も未対応で、両方を同時に決める |
| ウィジェット、Live Updates、タブレット専用の配置 | 対象外。大きな画面でも崩れないことだけは確かめる |
| 参加者の氏名・年齢・高校名などの収集 | しない |

**部屋の地点の扱い：** iOS の屋内対応の後に部屋の地点が公開されると、屋内に未対応の Android では経路が出ない。黙って別の地点へ置き換えず、「屋内の経路はまだ案内できません」と示し、利用者が選べば建物の入口まで案内する。

### 1.5 現在地を外して出す条件

次のどちらかなら、現在地の表示と追従を外して公開する。

- §9.3 の判断の日に、現在地（段階5）だけが終わっていない
- 正確な位置情報の申告が、A-28 で Google Play に認められない

出発地は手で選べ、選ばなければ正門から案内するので、経路の機能は残る。外した場合は、後の Issue の依存から A-23 と A-24 を除いて読む。段階5を独立させているのは、外しやすくするためである。

## 2. 決定事項

2027-01-02 にオーナーが推奨案で承認した。**AD-3 だけは、推奨として採って進めているもので、明示の承認はまだ無い。** 変えるなら A-01 の前に決める。AD は Android の決定の番号。

| ID | 決定 | 理由 |
|---|---|---|
| AD-1 | Kotlin と Jetpack Compose で作り、iOS は変えない。両OSの二重実装を受け入れる | §2.1 |
| AD-2 | 地図は MapLibre Native の OpenGL 版。薄い自作の部品で包む | §2.2 |
| AD-3 | 同じリポジトリの `apps/nexus-android/` に置く | 契約・試験データ・案内の原稿を同じファイルで参照し、同じ PR で直せる。別リポジトリにすると、NexusStudio のようにコピーとハッシュの固定が要り、更新に自動で気づけない（調査書 §9.2） |
| AD-4 | 初回は iOS 1.0 と同等。4月に着手し、夏の開催を目標にする | 3月の iOS の更新と競合しない |
| AD-5 | 契約と iOS の挙動が違う箇所は、**契約に合わせる** | 契約が両OSの共通の正になる。対象は §2.3 |
| AD-6 | Google Play は個人名義で始め、後で組織に変える | iOS の進め方と同じ。個人から組織へは変えられ、逆はできない（調査書 §14.3） |
| AD-7 | 最低は Android 9（API 28）、対象は API 36 で始める | 世界の 97.0%、日本の推計で 98.7%。API 37 を対象にすると、位置情報ボタンの規則と、大画面の除外の廃止が同時に加わる |
| AD-8 | アプリ ID は `jp.nexusapp.mobile` を案とする | iOS の ID はハイフンを含み使えない。**最初のアップロードで固定され、後から変えられない**ので、段階6の直前にオーナーが最終確認する |

### 2.1 実装方式

案ごとに賛成と反対の最も強い理由を別々に集め、それを作っていない審査役が、同じ基準で10点満点で採点した。**点は判断であり、測定ではない。** 事実の出典は調査書 §14.5。

| 案 | 部品と二重実装の量（25） | 公開済み iOS への危険（20） | 挙動の一致（15） | 最初の公開まで（15） | OS の機能（10） | 成熟と引き継ぎ（15） | 合計 |
|---|---:|---:|---:|---:|---:|---:|---:|
| **Kotlin＋Compose** | 5 | 9 | 6 | 7 | 9 | 8 | **71.0** |
| Kotlin Multiplatform、Android だけ先行 | 4 | 8 | 6 | 6 | 9 | 7 | 63.5 |
| Kotlin Multiplatform、iOS のロジックも置き換え | 5 | 4 | 8 | 5 | 9 | 6 | 58.0 |
| Compose Multiplatform（UI も共有） | 6 | 3 | 8 | 5 | 7 | 6 | 56.5 |
| Flutter／React Native を Android だけ | 3 | 9 | 5 | 6 | 6 | 4 | 54.0 |
| Flutter で両OS | 7 | 2 | 8 | 3 | 5 | 6 | 52.0 |
| Swift のロジックを共有 | 4 | 6 | 7 | 4 | 8 | 3 | 51.0 |
| React Native で両OS | 6 | 2 | 7 | 3 | 6 | 5 | 47.5 |
| Skip で UI も共有 | 4 | 3 | 5 | 3 | 4 | 3 | 36.5 |

却下の理由：

- **Kotlin Multiplatform（Android だけ先行）**：iOS が使うまで二重実装は減らず、共通コードの制約だけを先に負う
- **Kotlin Multiplatform（iOS も）**：公開中の中核を差し替える。iOS に Gradle と外部の依存が入り、CI で試験されないので壊れても気づけない
- **Compose Multiplatform、Flutter・React Native の両OS**：iOS 20,403 行の全画面を作り直す
- **Flutter・React Native を Android だけ**：二重実装のまま、層が増える
- **Swift の共有、Skip**：橋渡しの部品が 1.0 前で、保守する仕組みが増える

旧 Expo をやめた経緯は、React Native の技術的な否定ではない（調査書 §12.4）。

**決め手：** 2026-11-15 以降の iOS の変更行数は、画面が 61%、ロジックが 32% だった（数え方は調査書 §14.5）。ロジックを共有しても、二重に作る量の多くは残る。

**見直す条件（どれか1つで、Kotlin Multiplatform でのロジック共有を検討する）：**

- 段階1の共有試験データで、両OSの結果を揃えられない
- Android の公開から半年で、両OSに同じロジックの変更を入れた PR が、ロジックの変更全体の半分を超える
- 判定のずれが利用者に2回以上届く

純粋なロジックを `:core` に分け、Android の API に触れさせない。見直すときに、共有のモジュールへ移す余地を残すためである。

### 2.2 地図

採点の方法は §2.1 と同じ。条件ごとの対応は調査書 §7.4。

| 案 | 必要な機能（20） | 通信断（20） | 屋内と拡大（15） | 保守と成熟（15） | 料金・鍵・規約（15） | 開発者サービスなし・申告（5） | 背景とずれ（10） | 合計 |
|---|---:|---:|---:|---:|---:|---:|---:|---:|
| **MapLibre Native** | 7 | 8 | 9 | 6 | 8 | 9 | 8 | **77.0** |
| 背景なしの自前描画 | 6 | 9 | 9 | 5 | 9 | 10 | 3 | 72.5 |
| Google Maps SDK | 7 | 5 | 6 | 7 | 6 | 2 | 6 | 59.5 |
| Mapbox | 8 | 6 | 8 | 5 | 3 | 3 | 6 | 59.5 |

却下の理由：

- **背景なしの自前描画**：慣性・回転・カメラを自作し、1人で持つことになる。**MapLibre が不合格のときの代替**として残す
- **Google Maps SDK**：通信断で自前の図形が残るという公式の記述が無い。課金口座と鍵が引き継ぎの対象になる。開発者サービスの無い端末で動かない
- **Mapbox**：位置を外部へ送る報告があり、今のプライバシー方針（`web/src/pages/privacy.tsx:70`）と合わない

1位と2位の差は小さく、**実機では誰も確かめていない**。そのため、段階1と段階2の最初で合否を決める。

**使い方の決まり：**

- 配布物は `org.maplibre.gl:android-sdk-opengl`。既定の `android-sdk` は Vulkan を使うので選ばない。版は 13.7.1 以上の安定版で、着手時に公開から1か月以上たったものに固定する。`-globe` や `-pre` の付く版は使わない
- `maplibre-compose` は使わない。描画エンジンが実験的なものに替わったばかりである（調査書 §7.4）
- 地図のスタイルは明暗2つをアプリに同梱し、URL から読まない。文字とアイコンの層を置かない
- SDK の現在地の部品を使わない。現在地の点は自前で描く
- 建物の選択は、`CampusMapHitTest` を移した自前の計算で行う
- SDK のマニフェストにある位置情報と Wi-Fi の権限は、使わない間は `tools:node="remove"` で外す

**見直す条件：** 段階1の通信断の試験、または段階2の試作（A-09）に不合格なら、自前描画に替える。地図の部品を1つの境界の裏に置くので、ほかの画面は変わらない。

### 2.3 契約に合わせる箇所（AD-5）

番号は調査書 §12.1。iOS の修正は別の Issue にする（§11.5）。

| 番号 | Android の挙動 |
|---|---|
| D1 | ホームとイベント一覧でも、未公開（404）・更新が必要・確認の失敗を分けて示す |
| D2 | 未知のメジャー版のときは保存版を使い続け、「アプリの更新が必要です」を併せて示す |
| D3 | ホーム・イベント一覧・地図に手動の再読み込みを置く。最小間隔と `Retry-After` の待ち時間の間は通信せず、最終確認の日時を示す |
| D4 | 案内記事の関連地点は、解決器を通してから使う |
| D5 | 記事の「経路を確認」は、経路プレビューを開く |
| D6 | 受信はファイルへ流しながら数える |
| D7 | 国土地理院の出典は、地図が見えている間は常に出す。検索欄が覆う間も隠さない。iOS と同じように隠すなら、先に審査係へ確かめる |
| D22 | 保存版で今後の枠が0件のときは、「すべて終了」と断定せず、最新の情報を確認できていないことを示す |

D21（案内中の「現在地から再計算」）だけは、契約の後に出たオーナーの決定とぶつかるので、ここでは決めない（AU-10）。

契約に規定が無い点は、iOS と同じにする。未知の geometry の型は全体を拒否し、未知の `status` は通常として扱い、端末の時計は補正しない。

## 3. 未決事項

| ID | 決めること | 決める人 | 期限 | 決まるまでの仮の扱い |
|---|---|---|---|---|
| AU-1 | 国土地理院の承認に Android 版の配布が含まれるか | — | **解決済み（2027-01-02）** | オーナーが iOS 版の審査のときに Android 版も作る予定だと明記し、了解の返答を得ている（オーナーの報告。返答の原本はリポジトリに無い）。地図データの内容を変えずに配布する前提で進める |
| AU-2 | 夏の開催の日程 | オーナー・学校 | 4月の着手時 | §9.3 の逆算を空欄にしておく |
| AU-3 | 背景の地図の提供元 | オーナー | A-13 | 第一候補は国土地理院の最適化ベクトルタイル（PMTiles 版）。予備は地理院タイルの淡色地図（出典と一覧ページへのリンクが要る）、その次が背景なし |
| AU-4 | 位置の取得に、OS の `LocationManager` と Google の部品のどちらを使うか | 実測で決める | A-24 | `LocationManager` で始める。依存が増えず、開発者サービスの無い端末でも動く。公式は Google の部品を推奨している |
| AU-5 | 出典の「独自に測量して作成しました」の文言 | オーナー | 段階4の A-22b の前 | 7棟が Google Earth で描いたと記録されていることを踏まえて決める（調査書 §7.3、D12）。直すなら両OSを同時に直す |
| AU-6 | 補足の文字の色 | オーナー | 段階4 | 4.5:1 を満たす色にする。iOS の承認の根拠は Android に当てはまらない |
| AU-7 | アプリ ID の最終確認 | オーナー | 段階6の前 | `jp.nexusapp.mobile` |
| AU-8 | 対象 API を 37 へ上げる時期 | オーナー | Google の発表の後 | 36 のまま。2027年8月に必須になると推測 |
| AU-9 | 端末の再起動やプロセスの終了の後、どこまで復元するか | 段階3で決める | A-18 | 選んだタブと戻るスタックだけ復元する。案内中の経路は復元せず、もう一度選んでもらう |
| AU-10 | 案内中の「現在地から再計算」と出発地の変更を置くか（調査書 D21） | オーナー | A-18 の前 | 置かない。契約より後の、iOS のオーナー決定（#269）に合わせる。決まったら、契約 E2-5 の規則12 か iOS のどちらかを直す |

## 4. 構成

### 4.1 モジュール

```text
apps/nexus-android/
├── settings.gradle.kts
├── build.gradle.kts
├── gradle/libs.versions.toml      # 版はここだけに書く
├── core/                          # Kotlin/JVM。android.* を使えない
│   └── src/main/kotlin/jp/nexusapp/core/
│       ├── bundle/                # デコード、検証、期限、解決器、確認の間隔
│       ├── routing/               # グラフ、探索、手順文、始点の決定
│       ├── map/                   # 建物とピンの組み立て、当たり判定、ズームの段階
│       ├── search/                # 正規化、照合、履歴
│       ├── event/                 # ホーム・一覧・地点のイベントの射影
│       ├── guidance/              # 原稿の検証、目次
│       └── text/                  # 距離・時間の書式、読み上げ文、国土地理院の字句
└── app/                           # Android アプリ
    └── src/main/kotlin/jp/nexusapp/mobile/
        ├── AppContainer.kt        # 依存の組み立て（手書き）
        ├── data/                  # OkHttp、ファイル保存、前面・背面・通信状態・時刻変更の通知
        ├── location/              # 権限と取得
        ├── shell/                 # 3タブ、遷移、共通のシート
        ├── ui/theme/、ui/common/
        └── feature/home、map、search、route、eventlist、guidance
```

モジュールは2つだけにする。画面ごとに分けると、1人で保守する設定が増える。`core` を Kotlin/JVM のモジュールにすると、Android の API を使ったコードはコンパイルできない。

### 4.2 データの流れ

```text
GET /api/v2/bundle
  → BundleDownloader（app：受信しながら数え、一時ファイルへ書く）
  → BundleValidator（core：大きさ、長さ、SHA-256、版、デコード、不変条件）
  → BundleStore（app：世代のフォルダーと pointer.json。原子的に切り替える）
  → BundleRepository（StateFlow：現在の版、確認の状態、失効）
       ├─ ホーム・イベント一覧・ホームの検索：常に最新の保存版
       └─ PinnedBundle（core）：地図・詳細・地図の検索・経路が共有する固定版
            → 射影（core）→ ViewModel（StateFlow）→ Compose
```

更新を確認するきっかけは次の4つだけ。画面の回転や作り直しでは確認しない。定期的な確認もしない。

1. 起動
2. 前面への復帰（最小間隔が過ぎているとき）
3. 利用者の再読み込み（同じ）
4. 前面にいる間の、失敗の後の再試行。429・503 は `Retry-After`、ほかは指数バックオフ。背面に移ったら取り消す

通信が切れたと分かった時点で、表示を「保存版」に変える。通信が戻っても、次の 200 か 304 までは保存版のままにする。

### 4.3 状態管理

- 画面ごとに `ViewModel` を1つ置き、`StateFlow<UiState>` を公開する。状態は閉じた型で表す。
  - `Loading`、`Content`、`Empty`（公開済みで0件）、`NotPublished`（404）、`Failed`（確認の失敗）、`Expired`、`UpdateRequired`（保存版が無く、更新が必要）
  - `Content` と `Empty` には、保存版の情報（版・公開日時・最終確認）と、「アプリの更新が必要」かどうかを属性として付ける。保存版を見せながら更新を促す D2 と、保存版で0件の D22 を表すためである
- iOS の `AppRouteRequest` と `AppRouteCoordinator` の形を写す。画面は「何をしたいか」を送り、行き先のタブは1か所で決める。
- 検索・経路・地点の読み込みは、通し番号か `collectLatest` で古い結果を捨てる。
- 確認・取得・版の切替は、画面ではなくアプリ全体の範囲で動かす。画面が消えても止めない。

### 4.4 保存

| 内容 | 場所 | 理由 |
|---|---|---|
| bundle | `noBackupFilesDir/PublishedBundle/<接続先ごとの名前>/`。中身は iOS と同じ `pointer.json`・`v<版>/bundle.json`・`v<版>/meta.json` | 端末のバックアップから古い版が戻るのを防ぐ。接続先を変えたとき、版の大小が混ざらない |
| 位置情報の許可を求めたことがあるか | `SharedPreferences` に真偽値1つ | 「未要求」と「再要求できない」を見分けるため |
| 検索の履歴、選んだ出発地、現在地 | 保存しない | iOS と同じ |

データベース（Room）は使わない。bundle は1つの文書として検証し、丸ごと切り替えるので、表に分けると契約の保証を作り直すことになる。

### 4.5 主要ライブラリ

版は 2027-01-02 に公式で確かめたもの。着手時に見直し、Kotlin の対応表の範囲に収める。

| 部品 | 版 | 採用の理由 | 使わない代替 |
|---|---|---|---|
| Kotlin | 2.5.0 | 公式の標準 | |
| Android Gradle Plugin／Gradle | 9.4.1／9.8.1 | Kotlin 2.5.0 が完全に対応する上限 | 最新の 9.5.3／9.9.4 は対応表の外 |
| Compose BOM、Material 3 | 2026.12.00 | 公式の UI の標準。compileSdk 37.1 が要る | View |
| Navigation 3 | 1.2.2 | 戻るスタックをアプリが一覧として持つので、iOS の `AppRouter` の規則をそのまま写せる | Navigation Compose |
| Activity Compose | 1.13.1 | Compose の画面を `Activity` に載せるのに必須。BOM に含まれない | |
| Lifecycle（`viewmodel-compose`、`runtime-compose`、`process`） | 2.11.1 | 回転しても状態を保つ。アプリ全体の前面・背面を知る | |
| kotlinx.serialization | 1.13.0 | 未知の項目を無視し、必須の項目の欠落を拒否できる | Moshi、Gson |
| kotlinx.coroutines | 1.11.0 | 非同期の標準 | |
| OkHttp | 5.5.1 | 304 を自分で扱え、キャッシュを付けない限り自動処理が入らない。試験用のサーバーがある | Ktor、HttpURLConnection |
| MapLibre Native（OpenGL） | 13.7.1 以上 | §2.2 | Google Maps、Mapbox |
| JUnit 4、coroutines-test、MockWebServer、Compose UI Test | | 試験 | |

依存の注入のライブラリ（Hilt など）、画像のライブラリ、分析の SDK は入れない。組み立ては `AppContainer` に手で書く。写真に対応する版で、画像のライブラリを改めて選ぶ。

### 4.6 デザイン

| 共通に保つ | Material 3 に合わせる |
|---|---|
| アクセントなどの色と、明暗の2組（`N/Resources/Assets.xcassets`） | ナビゲーションバー、シート、検索欄、ボタンの形と動き |
| 余白 4／8／12／16／20、角丸 16／20／28 | 押したときの表示（標準の ripple） |
| 状態を色だけで示さない。中止は文字とアイコンを添える | タップ領域 48dp |
| 距離と時間の数字は等幅 | 文字の段階は Material 3 の type scale |
| 読み上げの文、画面の文言 | 影は Material 3 の elevation |
| 動きを減らす設定では、色の変化だけにする | 端のスワイプによる「戻る」の予告 |

- 端末の壁紙に合わせる配色（dynamic color）は使わない。コントラストの試験の前提が崩れる。
- 文字はシステムのフォント。フォントを同梱しない。
- アイコンは Material Symbols。SF Symbols の名前との対応表を `app` に1つ置く。`GuidanceArticles.json` は変えない。
- Liquid Glass の見た目は写さない。

この内容は A-00 の PR で `docs/design-rules.md` に「Android アプリ」の節として加える。

## 5. 両OSの挙動をそろえ続ける方法

### 5.1 共有試験データ

`docs/schemas/fixtures/` に、入力と期待結果の JSON を置く。iOS の XCTest と Kotlin の JUnit が、同じファイルを相対パスで読む。

```text
docs/schemas/fixtures/
├── README.md                 # 形式、コードの対応表、直し方
├── bundle-validation/
│   ├── cases.json
│   └── bodies/*.json         # 受信したとおりのバイト列
├── semver.json               # A-02 で作る
├── map-content.json          # A-10（建物の代表点、ズームの段階）
├── map-hit-test.json         # A-11
├── routing/cases.json        # A-15
├── route-steps.json          # A-16
├── search-normalization.json # A-12
├── event-projection.json     # A-19
└── formatting.json           # A-16
```

決まり：

1. **期待値の正は契約と決定記録。** iOS の今の結果を、確かめずに正としない。違えば Issue にして決める。
2. bundle の本体は、出来上がったバイト列のまま保存する。読む側で整形し直さない。改行の変換も防ぐ（`.gitattributes` に `docs/schemas/fixtures/** -text`）。
3. 小数を比べるケースには、許す誤差を書く。
4. 実在の人や連絡先、本番の正確な位置を入れない。

### 5.2 契約を変えるときの手順

1. 決定記録を書く。Android の最低対応版も読めることを、受け入れ条件に含める
2. JSON Schema、正常例、共有試験データを同じ PR で直す
3. NexusStudio のコピーとハッシュを直す
4. iOS と Android が、知らない項目を受け取っても壊れないことを共有試験データで確かめる
5. iOS と Android の対応をそれぞれ別の PR で入れる。順番は問わない
6. 両方の対応版が公開されてから、新しいデータを公開する。公開の前に、**古い版の両アプリ**が読めることを確かめる

追加だけの変更（minor）なら、対応の遅い OS は新しい項目を無視する。壊す変更（major）は、原則として行わない。行うときは E2-5 §7（`docs/decisions/E2-5-participant-data-delivery-v2.md:484-490`）に従い、`/api/v3/...` に分けて、移行の間は v2 の配信を続ける。

### 5.3 ずれに気づく仕組み

| 仕組み | 内容 |
|---|---|
| Android | 共有試験データの試験を、GitHub Actions ですべての PR に走らせる |
| iOS | GitHub では走らない。`docs/schemas/fixtures/` を変える PR では、手元の単体テストの結果を PR の本文に書くことを必須にする（`docs/ios-ci.md:3` の運用と同じ） |
| 差の一覧 | `docs/android/parity.md` を A-00 で作り、機能ごとに「同じ」「意図して違う」「未対応」を書く。両OSの機能の PR で更新する |
| 見直しの記録 | ロジックの変更が両OSに及んだ PR に `parity` のラベルを付け、半年ごとに §2.1 の条件と比べる |

## 6. 規模の目安

日数は書かない。区分の根拠は、移植元の iOS の行数と、確かめていない技術の有無である。

| 区分 | 目安 |
|---|---|
| 小 | 移植元がおよそ300行まで。新しい OS の境界が無い |
| 中 | 移植元がおよそ300〜1,000行。または、新しい OS の境界が1つ |
| 大 | 移植元が1,000行を超える。または、実機でしか合否が分からない |

## 7. 段階

| 段階 | 目的 | Issue | 依存 | 規模 |
|---|---|---|---|---|
| 0 | 待ち時間のある手続き（1〜3月） | なし。§10 のオーナーの作業 | なし | 小 |
| 1 | スコープを変え、実データを取得し、建物を描き、オフラインで再表示する | A-00〜A-07 | 段階0、3月28日の経過 | 大 |
| 2 | 地図の操作（試作の合否を含む） | A-08〜A-14 | 段階1 | 大 |
| 3 | 経路 | A-15〜A-18 | 段階2 | 大 |
| 4 | ホーム・イベント・検索・案内 | A-19〜A-22c | 段階3 | 大 |
| 5 | 現在地 | A-23〜A-24 | 段階3 | 大 |
| 6 | 公開 | A-25〜A-29 | 段階4・5 | 大 |

段階4と段階5は入れ替えられる。どちらも経路プレビューを使うので、段階3の後に置く。

### 段階0：手続き（2027年1月〜3月）

- **目的**：4月に止まらず着手できるようにする
- **変更範囲**：リポジトリは変えない。この計画書と調査書を `develop` に入れる PR だけは、オーナーの指示があれば先に出してよい。スコープの文書を変える A-00 は、3月28日の後に行う
- **完了条件**
  - [ ] Android 版について国土地理院から得た了解の日付と要旨を、A-00 に書けるように控えてある。個人情報は書かない
  - [ ] 3月の来場者アンケートに「端末の種類」の項目がある（NexusStudio#83）
  - [ ] Google Play の個人アカウントを作り、本人確認が終わった
  - [ ] 試験用の Android 実機を2台、用意した（§10.2）
- **検証方法**：それぞれの記録（Issue のコメント）を確かめる

### 段階1：縦に通る最小構成

- **目的**：取得・検証・保存・描画・オフラインを1本でつなぎ、MapLibre の最大の危険を最初に確かめる
- **変更範囲**：`apps/nexus-android/`、`docs/schemas/fixtures/`、iOS の単体テスト、`.github/workflows/ci.yml`
- **含めないもの**：ピン、建物名、選択、経路、背景の地図。画面は地図1枚だけ
- **完了条件**
  - [ ] 本番の `https://api.nexus-app.jp/api/v2/bundle` を取得し、建物14棟の形（`lbh` の穴を含む）が実機に出る
  - [ ] 取得した後、機内モードで、強制終了の後と端末の再起動の後に開いても、14棟が3秒以内に出る。**2台で各10回、合計40回すべて**
  - [ ] 一度も取得していない状態で機内モードにすると、失敗の表示と再試行が出る。0件や未公開とは表示しない
  - [ ] 最終確認から7日を過ぎた状態（試験用の時計）で、地図が消え、再取得を促す表示になる
  - [ ] bundle 検証の共有試験データが、iOS と Kotlin の両方で全件合格する
  - [ ] 国土地理院の字句が、地図と一緒に見えている
  - [ ] A-00 がマージされ、スコープの文書が Android 版を認めている
- **検証方法**：`./gradlew :core:test :app:testDebugUnitTest`、iOS の単体テスト、実機2台の手順書に沿った確認
- **不合格のとき**：オフラインの40回に1回でも失敗したら、原因を1回だけ調べる。直らなければ地図を自前描画へ替え、A-06 を作り直す

### 段階2：地図の操作

- **目的**：地点を見つけて選び、詳細を読める地図にする
- **変更範囲**：`core/map`・`core/search`、`app/feature/map`・`search`・`shell`
- **完了条件**
  - [ ] A-09 の試作が全項目に合格し、記録がある
  - [ ] ピン、建物名、建物の形のどれからでも、正しい地点の詳細が開く
  - [ ] 地図の検索で、共有試験データの正規化のケースが全件合格する
  - [ ] 背景の地図が取れなくても、建物・建物名・ピンが残る
  - [ ] 背景の出典と国土地理院の字句が、明暗の両方と文字の拡大200%で重ならない
  - [ ] 表示中に新しい版が届いても、地点の詳細を閉じるまで切り替わらない
  - [ ] 調査書 §3.6 と §3.7（地図の検索）の状態を、すべて試験データで再現できる
  - [ ] 地図で D2・D3 の挙動になっている
  - [ ] 検索欄を開いている間も、地図が見えていれば国土地理院の字句が出ている（D7）
- **検証方法**：単体テスト、Compose の UI テスト、実機2台、TalkBack

### 段階3：経路

- **目的**：出発地を選び、経路を確かめ、案内を始められるようにする
- **変更範囲**：`core/routing`、`app/feature/route`
- **完了条件**
  - [ ] 経路の共有試験データが全件合格する。辺 ID の並びまで一致する
  - [ ] 本番の bundle で、正門から14棟すべてについて、iOS と同じ距離・時間・手順文になる。経路が出ない棟は、失敗の理由が一致する
  - [ ] オフラインでも探索と案内ができ、「保存版（最新未確認）」が出る
  - [ ] 案内中に新しい版が届いても、案内を終えるまで切り替わらない
  - [ ] 案内中に7日の期限が来たら、案内が終わり、再取得を促す
  - [ ] 出発地を選ばなければ、正門から案内する
  - [ ] 調査書 §3.9 の状態を、位置情報の説明を除いてすべて再現できる
  - [ ] 部屋の地点で、建物の入口までの案内を選べる（試験データで確かめる）
- **検証方法**：共有試験データ、iOS の結果を書き出した表との比較、実機

### 段階4：ホーム・イベント・検索・案内

- **目的**：iOS 1.0 と同じ画面をそろえる
- **変更範囲**：`core/event`・`core/guidance`、`app/feature/home`・`eventlist`・`search`・`guidance`
- **完了条件**
  - [ ] 調査書 §3.3〜§3.5 と §3.7 の状態を、すべて試験データで再現できる
  - [ ] §2.3 の D1〜D5 と D22 の挙動になっている
  - [ ] `GuidanceArticles.json` を iOS と同じファイルから同梱し、10記事が出る。コピーを作らない
  - [ ] 「このアプリについて」に、国土地理院の出典の全文、背景の地図の出典、使ったライブラリのライセンスがある
- **検証方法**：共有試験データ、UI テスト、画面ごとの目視（明暗×標準と200%の4通り）

### 段階5：現在地

- **目的**：現在地を見ながら歩けるようにする
- **変更範囲**：`app/location`、地図と経路の接続
- **完了条件**
  - [ ] 許可・おおよそだけ・拒否・再要求できない・端末の設定がオフ、の5つで、理由と次にできる操作が出る
  - [ ] どの状態でも、出発地を手で選んで案内を始められる
  - [ ] 背面に回ると取得が止まる
  - [ ] 経路の案内を始めると、自動で取得と追従が始まる。拡大・縮小だけでは追従が止まらず、動かすと止まる
  - [ ] まだ尋ねていないとき、経路プレビューの中で位置情報の説明が先に出る。「後で」を選んでも経路が出る
  - [ ] 現在地を送信も保存もしていない（通信の記録とファイルを確かめる）
  - [ ] 構内の実機で、屋外に出てから15秒以内に点が出る。2台で各5回のうち4回以上
  - [ ] 30分の連続利用で、現在地なしの場合との電池の差を記録した
  - [ ] 低電力モードをオンにして画面を点けたまま歩き、点が更新されることを1回確かめた
- **検証方法**：単体テスト（偽の位置）、構内での実機の確認

### 段階6：公開

- **目的**：Google Play で一般に公開する
- **変更範囲**：ビルドの設定、`web/`、ストアの情報、文書
- **完了条件**
  - [ ] 国土地理院の了解（AU-1）の日付と要旨が、決定記録にある
  - [ ] アクセシビリティの確認表が全項目合格（A-25）
  - [ ] プライバシーポリシーは申告の前に、公開サイトの案内とバッジは公開と同時に、Android 版を含む形へ変わった
  - [ ] クローズドテストに12人以上が連続14日以上参加し、製品版の申請が承認された
  - [ ] 審査に合格し、管理対象公開で公開の日時を選べる状態になった
  - [ ] 公開した版で、統合試験の表が全項目合格（A-29）
- **検証方法**：Play Console の状態、統合試験の記録

### 後続版

| 機能 | 始める条件 |
|---|---|
| 屋内マップと屋内経路 | iOS の屋内対応が公開され、実データで受け入れが終わった後。階段の立体表示は、描画の方法を両OSで決めてから |
| 地点の写真 | 契約の改訂（#288）の後 |
| 送迎バス | 契約の改訂（#293）の後 |
| プッシュ通知 | #290 の NT-D1 と論点11の改訂の後。**iOS の #292 で表を決めるときに、端末の種類を足せる形にするかを、オーナーが先に決めておくとよい。** 後の移行を減らせる見込みだが（推測）、保存する項目を限った NT-D9 の改訂が要る |
| QR からアプリを開く | iOS と一緒に決める。必要な設定は調査書 §10.3 |

## 8. Issue の一覧

依存の順に並べる。A-00〜A-03 の本文は §11。A-04 以降は、この表と §8.2 の範囲をもとに、**段階に入る前に A-01〜A-03 と同じ形の本文を作り、オーナーが確認する**。前の段階で分かったことを入れるためである。Issue の番号は、作成したときに付く。

移植元が1,000行を超えるものは、本文を作るときに、1つの PR で読める大きさまで分ける。

| ID | 題 | 依存 | 規模 | 完了条件の要点 |
|---|---|---|---|---|
| A-00 | Android 版をスコープに加える（決定と文書） | なし | 小 | §11.1 |
| **A-01** | Android プロジェクトの骨組みと CI を作る | A-00 | 中 | §11.2 |
| **A-02** | bundle 検証の試験データを JSON に切り出し、iOS のテストで読む | A-00 | 中 | §11.3 |
| **A-03** | `core`：bundle のデコードと検証を作る | A-01、A-02 | 中 | §11.4 |
| A-04 | bundle の保存（世代、ポインタ、破損からの復旧、期限） | A-03 | 中 | `T/PublishedBundle/PublishedBundleStoreTests.swift` の19件と同じ観点の試験が合格。書き込みの途中で失敗しても、元の版が残る |
| A-05 | bundle の取得と確認の間隔 | A-04 | 中 | MockWebServer で 200・304・404・429・503・欠けたヘッダー・10 MiB 超（ヘッダーの時点と受信中の両方）を再現し、`PublishedBundleFetcherTests`（28件）と `PublishedBundleUpdateSchedulerTests`（12件。iOS 固有の2件は除く）の観点が合格。本番から取得した版の SHA-256 が一致。受信中は一時ファイルへ書き、全量をメモリに溜めてから数えない（D6）。通信が切れたら保存版の表示に変わる |
| A-06 | MapLibre で建物の形と国土地理院の字句を描く | A-01、A-03 | 大 | A-02 で足す「穴のある建物」の bundle で、建物と穴が出る。色は明暗の2組。地図からの外部への通信が0件。位置情報の権限がマニフェストに残っていない |
| A-07 | 取得から表示までをつなぎ、オフラインを受け入れる | A-05、A-06 | 中 | §7 段階1の完了条件。端末の時刻や日付が変わったときも、期限を見直す |
| A-08 | 3タブと画面の遷移 | A-07 | 中 | 要求8種ごとの行き先が `AppRouteCoordinator` と一致。D5 だけは契約に合わせる。戻る操作の順を試験で固定 |
| A-09 | 試作：ピンの追従・読み上げ・安定性の合否を決める | A-07 | 大 | §8.1 |
| A-10 | ピン・建物名・ズームの段階 | A-09 | 中 | `CampusMapContent` の代表点と、段階ごとの表示を共有試験データで確かめる |
| A-11 | 建物のタップ、地点の詳細、版の固定 | A-08、A-10 | 大 | `CampusMapHitTestTests`（17件）を共有化して合格。未掲載・失敗・読み込み中の表示が出る |
| A-12 | 名前の正規化と地図の検索 | A-11 | 中 | 調査書 §9.3 の文字と空白のケースが全件合格。API 28 の端末でも同じ結果。検索欄を開いても国土地理院の字句を隠さない（D7） |
| A-13 | 背景の地図と出典、ダーク | A-10 | 中 | AU-3 を決める。背景が止まっても、自前の図形が残る |
| A-14 | 手動の再読み込みと、状態の表示 | A-11 | 小 | D2・D3 の挙動 |
| A-15 | `core`：経路のグラフと探索 | A-03 | 中 | `RoutingEngineTests`・`DestinationNodeResolverTests`・`RoutingGeoJSONDecodingTests` を共有化して合格 |
| A-16 | `core`：手順文、距離と時間の書式 | A-15 | 中 | 90秒・150秒の丸めを含めて全件合格 |
| A-17 | 出発地の選択と経路プレビュー | A-11、A-16 | 中 | 失敗の理由ごとの文言。再探索せずに案内へ引き継ぐ。始点は、手で選んだ出発地→正門の順。部屋は建物の入口までの案内を選べる |
| A-18 | 案内中の地図・要約・手順の一覧 | A-17 | 大 | 経路線、始終点、収め直し。案内中は版が変わらず、期限が来たら終わる。AU-9・AU-10 を決める |
| A-19 | `core`：イベントの射影 | A-03 | 中 | ホーム・開催日・一覧・地点の4種を共有化して合格 |
| A-20a | ホーム | A-08、A-14、A-17、A-19 | 大 | 調査書 §3.3 の全状態。D1・D3・D22 の挙動 |
| A-20b | すべてのイベント | A-20a | 中 | 調査書 §3.4 の全状態。D1・D3 の挙動 |
| A-21 | ホームの検索 | A-12、A-20a | 小 | 種別の絞り込み、2種類の履歴、戻る操作 |
| A-22a | 案内：原稿の検証と目次 | A-08 | 中 | 同じ JSON から3分類11項目。`BundledGuidanceCatalogTests` の公開条件の観点が合格 |
| A-22b | 案内：通常の記事、困ったとき、このアプリについて | A-17、A-22a、AU-5 | 大 | 電話・リンク・関連地点。D4・D5 の挙動。開けないときの表示。出典とライセンス |
| A-22c | 案内：交通アクセスと FAQ | A-22b | 中 | 交通手段の切り替え、FAQ の開閉。10記事がそろう |
| A-23 | 位置情報の許可と説明 | A-18 | 中 | 5つの状態。経路プレビューの中の説明。プロセスの再起動の後も落ちない |
| A-24 | 現在地の表示・追従・経路の始点 | A-23 | 大 | §7 段階5。始点の順に「現在地に近いノード」を加える。案内の開始での自動の取得。AU-4 を実測で決める |
| A-25 | アクセシビリティと大きな画面の確認 | A-14、A-20b、A-21、A-22c、A-24 | 中 | TalkBack、200%（Android 14 以降の端末）、48dp、コントラスト、最小幅600dp 以上、横向き |
| A-26a | プライバシーポリシーに Android 版を加える | A-13、A-24 | 小 | 対象の OS、背景の地図の提供元、現在地の扱いが実装と一致。**A-28 の前に本番へ反映** |
| A-27 | 署名、AAB、縮小、アイコン、内部テスト | A-25 | 中 | 署名の情報がリポジトリに無い。16 KB ページの検査に合格。縮小した版で段階1の試験が合格。Android 用のアイコンがある |
| A-28 | ストアの情報、申告、クローズドテスト | A-26a、A-27、AU-7 | 中 | データセーフティ、位置情報、対象年齢、レーティングの申告が終わる。12人×14日 |
| A-26b | 公開サイトの案内、バッジ、QR の着地を Android に対応させる | A-28 | 中 | 調査書 §10.1 の残りの「変更が必要」をすべて直す。#131 の決定と `docs/overview.md` の改訂を含む。**A-29 の公開と同時に本番へ反映** |
| A-29 | 統合試験と公開 | A-26b、A-28 | 中 | 調査書 §3 の表から作った試験が全項目合格。公開後に、Google Play の URL を国土地理院へ報告する（承認条件(2)。了解の返答に別の指示があれば従う） |

### 8.1 A-09 の試作の合否

使い捨てのコードで行い、`develop` には入れない。中価格帯の実機を2台使い、GPU の種類を変える。数値は仮の目安で、オーナーが見て最終判断する。

| 項目 | やり方 | 合格 | 不合格のとき |
|---|---|---|---|
| ピンの追従 | 建物14・地点15・教室80件相当の Compose のピンを重ね、移動・拡大・回転する | 止まったときのずれが1dp 以内。動かしている間のずれが4dp 以内で、遅れたフレームが5%未満 | 絵を地図の層で描き、止まったときだけ透明な操作の部品を重ねる。それも不合格なら自前描画 |
| 読み上げ | TalkBack で全部のピンと建物を順に選ぶ | 名前が iOS と同じ形で読まれ、全部を開ける | 地点の一覧で代えてよいか、オーナーが判断する |
| 安定性 | 背面へ移す→戻す→図形の更新を100回 | 異常終了0、描画の欠け0 | 版を変えてもう一度。直らなければ自前描画 |
| カメラ | 検索欄とカードの余白を変えながら、全体・地点へ動かす | 対象が見える範囲に収まる。指の操作とアプリの移動を取り違えない | 余白を含めた中心と拡大率を、自前で計算する |

### 8.2 A-04 以降の範囲

本文を作るときの下書き。共通の「しないこと」は、iOS の本体・API・契約の変更と、次の Issue の範囲。共通の検証は、`:core:test`、`:app:testDebugUnitTest`、`:app:lintDebug`。

| ID | 変える場所 | 移植元 | しないこと | 加える検証 |
|---|---|---|---|---|
| A-04 | `app/data` | `N/Shared/Data/PublishedBundle/PublishedBundleStore.swift` | 通信 | 書き込みの各段階での失敗の注入 |
| A-05 | `app/data`、`core/bundle`、マニフェスト（通信状態の権限） | 同 `PublishedBundleFetcher.swift`、`PublishedBundleUpdateScheduler.swift` | 定期的な確認 | MockWebServer、仮想の時計 |
| A-06 | `app/feature/map`、`core/map`、`core/text` | `N/Features/Map/Data/CampusMapContent+Bundle.swift`、`N/Shared/Models/GSIAttribution.swift` | ピン、操作の作り込み、背景 | エミュレーターの画面、マニフェストの権限の一覧 |
| A-07 | `app` の組み立て | `N/Application/PublishedBundleRuntime.swift` | 新しい画面 | 実機2台の手順書 |
| A-08 | `app/shell` | `N/Application/` | 各画面の中身 | 遷移の表の単体試験、戻る操作の UI テスト |
| A-09 | 捨てるブランチ | なし | `develop` への取り込み | §8.1 |
| A-10 | `core/map`、`app/feature/map` | `N/Features/Map/Models/CampusMapZoomPolicy.swift`、`N/Features/Map/Views/CampusMapMarkers.swift` | 選択 | 共有試験データ、明暗の画面 |
| A-11 | `core/map`、`app/feature/map` | `N/Features/Map/Models/CampusMapHitTest.swift`、`N/Features/Map/State/MapStore.swift` | 経路 | 共有試験データ、版の切替の試験 |
| A-12 | `core/search`、`app/feature/search` | `N/Features/Search/Data/SearchClient+Bundle.swift` | ホームの検索 | API 28 のエミュレーター |
| A-13 | `app/feature/map` | なし | 背景のデータの同梱 | 背景の取得を止めた状態の画面 |
| A-14 | `app/ui/common`、`app/feature/map` | `N/Shared/Views/` | ホームの画面 | 間隔の内側で通信しないこと |
| A-15 | `core/routing` | `N/Features/Route/Engine/` | 階段の遷移 | 共有試験データ |
| A-16 | `core/routing`、`core/text` | `N/Features/Route/Models/OutdoorRouteStepModels.swift`、`N/Features/Route/Models/RoutePresentationModels.swift` | 画面 | 共有試験データ |
| A-17 | `app/feature/route` | `N/Features/Route/State/`、`N/Features/Route/Data/` | 現在地 | 失敗の理由ごとの試験データ |
| A-18 | `app/feature/route`、`app/feature/map` | `N/Features/Route/Views/RouteSummaryPanel.swift` | 現在のステップの自動送り | 案内中の期限切れと版の更新 |
| A-19 | `core/event` | `N/Features/Home/Data/HomeClient+Bundle.swift`、`N/Features/Map/Data/SpotEventProjection.swift` | 画面 | 共有試験データ、実在しない日付と `24:00` |
| A-20a | `app/feature/home` | `N/Features/Home/` | 検索 | 状態ごとの画面 |
| A-20b | `app/feature/eventlist` | `N/Features/EventList/` | カレンダー表示 | 状態ごとの画面 |
| A-21 | `app/feature/search`、`app/feature/home` | `N/Features/Search/` | 履歴の保存 | 戻る操作 |
| A-22a〜c | `core/guidance`、`app/feature/guidance` | `N/Features/Guidance/` | 原稿の変更、原稿のコピー | 原稿を壊した試験、TalkBack |
| A-23 | `app/location` | `N/Features/Location/State/LocationPermissionStore.swift` | 背面の位置情報 | 5つの状態の実機 |
| A-24 | `app/location`、`app/feature/map`、`core/routing` | `N/Features/Location/State/CurrentLocationStore.swift` | 前面サービス、送信、保存 | 構内の実機、低電力モード |
| A-25 | 全画面 | `docs/verification/ios-a11y-check.md` | タブレット専用の配置 | 確認表を文書に残す |
| A-26a | `web/src/pages/privacy.tsx`、`web/privacy/index.html` | | バッジと案内 | `npm run build --workspace web` |
| A-26b | `web/`、`docs/overview.md`、`docs/design-rules.md` | | QR の値の利用 | 実機での QR の着地 |
| A-27 | `app` のビルド設定、アイコン | `docs/ios-release.md`（手順の型） | 鍵のコミット | 縮小した版の実機 |
| A-28 | ストアの文書 | `docs/app-store-submission.md`（書式の型） | 一般公開 | Play Console の状態 |
| A-29 | `docs/verification/` | `docs/verification/v1.0-integration-test.md` | 新しい機能 | 統合試験の記録 |

## 9. リスクと公開までの待ち時間

### 9.1 リスクと対策

| リスク | 起きたときの影響 | 対策 |
|---|---|---|
| 国土地理院の了解の範囲を超える | 配布のやり直し | 了解は、今の地図データを Android でも配ることについてのもの。屋内の形を足す、2027-12-08 の後に基盤地図情報から作り直すなど、**データの作り方を変えるときは**改めて確かめる。新しい申請は、休日を除いて到着から7〜14日程度（`docs/decisions/E1-4-r4-k3-gsi-procedure.md:73`） |
| 3月の iOS の作業を圧迫する | 来場者への影響が最も大きい | 3/28 まで、段階0だけにする。段階0の作業も、iOS の審査提出（3/5）の週には行わない |
| 両OSの判定が静かにずれる | 誤った経路や、片方だけの不具合 | 共有試験データを最初に作る（A-02） |
| MapLibre が通信断や読み上げで不合格 | 地図を作り直す | 段階1と A-09 で先に確かめ、境界の裏に置いて替えられるようにする |
| 背景の地図が止まる、形が変わる（試験公開のため） | 背景が消える | 背景が無くても使える表示にする。開催の前の点検に、背景の確認を加える |
| 正確な位置情報の申告が通らない | 公開が遅れる | ストアの説明に「現在地を追いながらの道順案内」を主な機能として書く。通らなければ現在地を外す（§1.5） |
| クローズドテストで12人が集まらない、使われない | 申請が差し戻される | 15人以上に頼む。毎日開いてもらう確認の手順を用意する |
| iOS の仕様が3月に変わる | 手戻り | 4月の着手時に、基準コミットからの差分を見て計画を直す（§12） |
| リポジトリが公開されている | 鍵の流出 | 署名の情報を置かない。`.gitignore` と、CI での検査を A-01 で入れる |
| 作業の場所が iCloud で同期されるデスクトップの下にある | ビルドの途中のファイルが退避や重複を起こす | 手元の NexusInfra では、Git の読み取りが失敗した。A-01 で問題が出たら、コードの作業は同期されない場所の worktree で行う |
| 4月から夏までの期間が短い | 夏に間に合わない | 段階ごとに動くものを残す。§9.3 の日に判断し、無理に縮めない。A-25（確認）と A-28（テスト）は省かない |

### 9.2 必要な手続きと待ち時間

| 手続き | 待ち時間 | 始める時期 |
|---|---|---|
| Google Play の個人アカウントの登録と本人確認 | 日数の公式な記載を確かめていない | 2月まで |
| クローズドテストの最初の版の審査 | 最大7日と見込む（調査書 §14.3） | 段階6 |
| クローズドテスト | 参加者がそろってから14日以上 | 審査の後 |
| 製品版の申請の審査 | 通常7日以内。長引くことがある | テストの後 |
| アプリの審査 | 最大7日。例外的にそれ以上 | 申請の承認の後 |

### 9.3 開催日からの逆算

待ち時間だけを足した日数である。作業の日数は含まない。

| 項目 | 日数 |
|---|---:|
| クローズドテストの最初の版の審査 | 7 |
| クローズドテスト | 14 |
| 製品版の申請の審査 | 7 |
| アプリの審査 | 7 |
| 変更の凍結（iOS は開催の14日前。NexusStudio#83） | 14 |
| **合計** | **49** |

差し戻し1回分の余裕として14日を足し、**開催の63日前までに、クローズドテストの最初の版を提出する**。例：開催が8月1日なら、5月30日まで。

提出できるのは、A-25（確認）・A-26a（プライバシーポリシー）・A-27（署名と内部テスト）が終わっているときである。63日前の時点で、次のように決める。

| その日の状態 | 判断 |
|---|---|
| 全部終わっている | 提出する |
| 現在地だけが残っている | 現在地を外して提出する（§1.5） |
| ほかに残っている | **夏の公開を見送り、次の開催に合わせる** |

## 10. オーナーにしかできない作業

### 10.1 手続きと判断

| 作業 | 時期 | 補足 |
|---|---|---|
| 国土地理院の了解の返答を控える | 4月まで | 日付と要旨だけを A-00 の決定記録に書く。原本はオーナーが保管する |
| 承認条件(2)の成果品の提出 | 早めに | iOS 版のための宿題。記録では未提出のまま。済んでいれば記録を直す |
| 提出した申請書と、調査書 §13.2 の照合 | 早めに | 「新しい7棟を測って追加」と、公開したデータの作り方が合っているかを見る。Android の着手は妨げない |
| 出典の「独自に測量」の文言の確認（AU-5） | 4月まで | iOS にも関わる。7棟の来歴は調査書 §7.3 |
| この計画書と調査書を `develop` に入れる指示 | 着手の前 | 今は `docs/android-migration-plan` ブランチにある |
| A-00 の承認とマージ | 3月28日の後、最初に | |
| Google Play の個人アカウントの作成 | 2月まで | 18歳以上。氏名が公開される。登録料 25 米ドル。複数人で管理できるようにし、引き継ぎを考える |
| アプリ ID の最終確認（AU-7） | 段階6の前 | 後から変えられない |
| CI の必須チェックに `android-check` を加える | A-01 の後 | ルールセットの変更 |
| アップロード鍵の作成と保管 | A-27 | リポジトリの外の2か所に置く。失っても作り直せる |
| ストアの申告 | A-28 | 下書きは Claude Code が作れる |
| Android 用のアイコンとストアの画像 | 段階5まで | iOS のアイコンの形式は使えない。Figma の担当に頼む |
| 本番の公開サイトへの反映（2回） | A-26a の後と、A-29 の公開のとき | 手順は [Infra] `docs/pg17-public-edge.md:262-270` |

### 10.2 実機

| 用途 | 条件 |
|---|---|
| 1台目 | 中価格帯。Android 15 以降。Google Play あり |
| 2台目 | 1台目と GPU の種類が違うもの。できれば Android 9〜12 |
| 大きな画面 | エミュレーターで代える |

2台で、GPU の違いと古い権限の画面を見られる。文字の拡大200%は、Android 14 以降の1台目で確かめる。個人アカウントでは、アプリを公開する前に、Android 10 以上の root 化していない実機での確認も要る（[公式](https://support.google.com/googleplay/android-developer/answer/14316361)）。

### 10.3 学校との調整

- 夏の開催の日程
- 構内での試験の許可（段階5）
- クローズドテストの参加者（12人以上。余裕をみて15人）。個人の連絡先はリポジトリに書かない
- アプリが学校の公認であることの書面。組織の名義へ変えるときは、学校の代表者の書類と D-U-N-S 番号も要る

### 10.4 検証できる場所

| 内容 | クラウドの CI | 手元のエミュレーター | 実機 |
|---|---|---|---|
| `core` の試験、ビルド、静的検査 | できる | できる | |
| 画面の状態、文字の拡大、大きな画面 | 時間を見て判断 | できる | 最終確認 |
| 通信断での地図 | | 参考だけ | **必須** |
| 現在地、電池、TalkBack | | 一部 | **必須** |

## 11. Issue の文案

ラベルは既存のものを使う。Android 用の `area::android` は今は無いので、A-00 で作る。

### 11.1 A-00：スコープの変更

> **題**：Android 版を後続版のスコープに加える
>
> **ラベル**：`type::decision`、`area::docs`
>
> ## 背景
> `docs/v1.0-scope.md` は、Android アプリ、Kotlin Multiplatform、Jetpack Compose を v1.0 の対象外にしている（90行目、98行目）。v1.0 は 2026-12-13 に公開した。次の版として Android 版を作る。
>
> ## 決定
> - Android 版を、v1.0 とは別の後続版として作る。v1.0 の対象外という記録は変えない
> - 範囲と技術方針は `docs/android/implementation-plan.md` の §1 と §2（AD-1〜AD-8）のとおり
> - 両OSの二重実装を受け入れる。見直す条件は同 §2.1
> - 国土地理院からは、Android 版も作る予定であることへの了解を得ている（〈返答の日付〉、〈要旨〉）
> - 参加者の氏名・年齢・高校名などは集めない。現在地は端末の外へ送らない
>
> ## 作業（1本の PR にまとめる）
> - [ ] `docs/android/migration-survey.md` と `docs/android/implementation-plan.md` が `develop` にある。無ければ `docs/android-migration-plan` ブランチから入れる
> - [ ] `docs/v1.0-scope.md`：「スコープ変更ルール」の節に、Android 版は後続版としてこの Issue で決めたことを1行足す。90行目と98行目は、v1.0 の記録として残す
> - [ ] `CLAUDE.md`：「参加者向けアプリ機能は iOS に限定し」（9行目）を、v1.0 の範囲だと分かる形に直す。リポジトリ構成、技術スタック、開発コマンド、デザインルールに Android を足す
> - [ ] `README.md`：同じ文（8行目）と、構成、対応する端末
> - [ ] `docs/overview.md`：iOS に限定する文（14行目）に、Android 版は後続版で作ることを足す。サイトの内容と QR の着地先は A-26b で変えるので、ここでは変えない
> - [ ] `docs/design-rules.md`：「Android アプリ」の節（計画 §4.6）
> - [ ] `docs/decisions/` に決定記録を1つ作る（実装方式と地図。却下案と見直す条件を含む）
> - [ ] `docs/decisions/E2-5-participant-data-delivery-v2.md` §6：同じ規則を Android にも当てはめることを追記する
> - [ ] `docs/android/parity.md`：差の一覧のひな形
> - [ ] ラベル `area::android` と `parity` を作る
>
> ## 受入条件
> - 文書の間で、Android 版の扱いが食い違っていない。`grep -rnE "iOS (アプリ)?に限定|iOS 限定|Android" CLAUDE.md README.md docs` の結果を1件ずつ見て、残すものは理由を PR に書く
> - iOS・API・Studio の挙動は変わらない
> - PR の本文に、計画の基準コミット `da309ef` から `develop` までの差分で、計画を直す必要があるかを書いた（計画 §12）
>
> ## 着手の条件
> オーナーの明示の指示。2027-03-28 より後。

### 11.2 A-01：骨組みと CI

> **題**：Android プロジェクトの骨組みと CI を作る
>
> **ラベル**：`type::feature`、`area::android`
>
> ## 目的
> 空のアプリが起動し、`core` と `app` の試験が CI で走る状態にする。機能は作らない。
>
> ## 前提
> - A-00 がマージされている
> - 読むもの：`docs/android/implementation-plan.md` の §4、§5.3、`docs/android/migration-survey.md` の §14.2、§14.4
>
> ## 作ってよいファイル
> - `apps/nexus-android/` の一式
> - `.gitignore`（追記）、`.dockerignore`（追記）、`.github/workflows/ci.yml`（ジョブを1つ追記）、`README.md`（手順を追記）
>
> ## 仕様
>
> | 項目 | 値 |
> |---|---|
> | モジュール | `:core`（`org.jetbrains.kotlin.jvm`）、`:app`（`com.android.application`） |
> | 名前空間とアプリ ID | `jp.nexusapp.mobile`。debug は `.debug` を付ける |
> | SDK | minSdk 28、targetSdk 36、compileSdk 37.1 |
> | 道具 | JDK 17、Kotlin 2.5.0、AGP 9.4.1、Gradle 9.8.1（Wrapper を同梱）。版は `gradle/libs.versions.toml` だけに書く。着手時に、計画 §12 の3のとおり確かめ直す |
> | Kotlin | `org.jetbrains.kotlin.android` は**適用しない**。AGP 9 に組み込まれている。AGP が選ぶ Kotlin は古いので、2.5.0 を指定する（[公式](https://developer.android.com/build/migrate-to-built-in-kotlin)） |
> | 接続先 | `BuildConfig.API_BASE_URL`。release は `https://api.nexus-app.jp`。debug は空で、`local.properties` の `nexus.apiBaseUrl` があれば使う。空なら通信しない |
> | マニフェスト | アプリが書く権限は `INTERNET` だけ。`android:allowBackup="false"`。平文の HTTP は許さない |
> | 画面 | `MainActivity` に「Nexus」の文字を1つ。edge-to-edge にする |
> | 依存 | Compose BOM、Material 3、`androidx.activity:activity-compose`、Lifecycle、JUnit 4 だけ。計画 §4.5 のほかのライブラリは、使う Issue で足す |
> | 署名 | release の署名は設定しない |
>
> ## CI
> `ci.yml` に `android-check` を足す。`ubuntu-latest` を使う。既定の Java は 25 なので、`JAVA_HOME` を `$JAVA_HOME_17_X64` にする。既存のジョブと同じく、外部の action はコミットの SHA で固定する。走らせるのは次の2つ。
>
> ```bash
> # 1. 鍵や生成物がコミットされていないか（リポジトリの直下で実行する）
> if git ls-files | grep -E '\.(jks|keystore|p12|aab|apk)$|(^|/)local\.properties$'; then exit 1; fi
> # 2. 試験とビルド
> cd apps/nexus-android && ./gradlew :core:test :app:testDebugUnitTest :app:lintDebug :app:assembleDebug
> ```
>
> ## 手順
> 1. 手元を整える。JDK 17 を入れて `JAVA_HOME` を向ける（Android Studio に付いている Java は 25）。`ANDROID_HOME` を SDK の場所に向けるか、`local.properties` に `sdk.dir` を書く。Android Studio の SDK Manager で、API 37.1 の SDK と、API 28 のエミュレーターの画像を入れる。済んだ手順は `README.md` に書く
> 2. 上の仕様で骨組みを作る。Android Studio のひな形を使ってもよいが、使わない依存とサンプルは消す
> 3. `:core` に、試験を1つだけ持つ関数を置く（版の文字列を返すなど。A-03 で消す）
> 4. `.gitignore` に、`apps/nexus-android/` の `.gradle/`、`build/`、`local.properties`、`.idea/` と、リポジトリ全体の `*.jks`、`*.keystore`、`*.aab`、`*.apk` を足す。`.dockerignore` に `**/.gradle` と `**/build` を足す前に、既存のイメージが `build` という名前のフォルダーを使っていないことを確かめる
>
> ## 受入条件
> - [ ] 手順1の環境で、clone した直後に `./gradlew :core:test :app:assembleDebug` が成功する
> - [ ] API 37 と API 28 のエミュレーターで起動する
> - [ ] `:core` に `import android.util.Log` を書くとコンパイルが失敗する（確かめたら消す）
> - [ ] `./gradlew :app:dependencies` に、計画 §4.5 に無い直接の依存が無い
> - [ ] CI の全ジョブが成功し、`android-check` の所要時間を PR に書いた
> - [ ] iOS・web・API のファイルを変えていない
>
> ## しないこと
> 通信、地図、画面の作り込み、依存の注入のライブラリ、Play の設定。
>
> ## 終わった後
> オーナーが、ルールセットの必須チェックに `android-check` を加える。

### 11.3 A-02：共有する試験データ

> **題**：bundle 検証の試験データを JSON に切り出し、iOS のテストで読む
>
> **ラベル**：`type::test`、`area::ios`、`area::data`
>
> ## 目的
> iOS と Android が、同じ入力で同じ検証の結果になることを確かめられるようにする。**iOS の本体のコードは変えない。**
>
> ## 前提
> - A-00 がマージされている。A-01 とは並行してよい
> - 読むもの：計画 §5.1、`apps/nexus-ios/NexusTests/PublishedBundle/ParticipantBundleValidatorTests.swift`（47件）、`apps/nexus-ios/NexusTests/PublishedBundle/BundleFixtures.swift`、`apps/nexus-ios/Nexus/Shared/Data/PublishedBundle/ParticipantBundleValidator.swift`
>
> ## 作ってよいファイル
> - `docs/schemas/fixtures/README.md`、`docs/schemas/fixtures/semver.json`
> - `docs/schemas/fixtures/bundle-validation/cases.json`、同 `bodies/*.json`
> - `apps/nexus-ios/NexusTests/PublishedBundle/SharedBundleValidationFixtureTests.swift`
> - `.gitattributes`（`docs/schemas/fixtures/** -text`）
>
> ## `cases.json` の形
>
> ```json
> {
>   "format_version": 1,
>   "cases": [
>     {
>       "id": "duplicate-spot-id",
>       "source_test": "testDuplicateSpotIDIsRejected",
>       "contract": "E2-5 §5.3-1",
>       "body_file": "bodies/duplicate-spot-id.json",
>       "headers": {
>         "sha256": "（本体のバイト列の SHA-256）",
>         "byte_length": 1234,
>         "bundle_version": 42,
>         "schema_version": "2.0.0"
>       },
>       "expected": { "result": "rejected", "code": "duplicate_spot_id", "detail": { "spot_id": "mb" } }
>     },
>     {
>       "id": "valid-minimal",
>       "source_test": "testValidBundleDecodesSpotsAndPlacements",
>       "contract": "E2-5 §5",
>       "body_file": "bodies/valid-minimal.json",
>       "headers": { "sha256": "…", "byte_length": 1234, "bundle_version": 42, "schema_version": "2.0.0" },
>       "expected": {
>         "result": "accepted",
>         "spot_ids": ["mb_2f_cl_001", "mb", "campus_lm_001"],
>         "has_map": true,
>         "category_count": 0,
>         "occurrence_count": 0,
>         "event_count": 0,
>         "fields": [
>           { "path": "spots[0].placement.access_node_id", "value": "mb_2f_n_012" },
>           { "path": "spots[1].placement.point", "value": null }
>         ]
>       }
>     }
>   ]
> }
> ```
>
> 受け入れるケースは、`expected` の全項目を比べる。`fields` には、元のテストが確かめている値を、JSON の位置と値の組で書く（カテゴリ名、公開時間、枠の時刻、会場、null の項目など）。読む側は、デコードした値から位置ごとに取り出す小さな関数を試験のコードに書く。
>
> ## 結果のコード
> `ParticipantBundleError` と `ParticipantBundleInvariant` の全種類に、1つずつ対応させる。`detail` は、iOS の値のうち下に書いたものだけを比べる。
>
> | コード | iOS の型 | `detail` |
> |---|---|---|
> | `exceeds_hard_limit` | `exceedsHardLimit` | なし |
> | `length_mismatch` | `lengthMismatch` | なし |
> | `checksum_mismatch` | `checksumMismatch` | なし |
> | `undecodable` | `undecodable` | なし |
> | `version_mismatch` | `versionMismatch` | `header`、`payload` |
> | `unsupported_schema` | `unsupportedSchema` | `version` |
> | `duplicate_spot_id` | `duplicateSpotID` | `spot_id` |
> | `duplicate_alias` | `duplicateAlias` | `alias` |
> | `alias_collides_with_id` | `aliasCollidesWithID` | `alias` |
> | `alias_target_missing` | `aliasTargetMissing` | `alias`、`canonical_id` |
> | `placement_without_map` | `placementWithoutMap` | `spot_id` |
> | `destination_feature_missing` | `destinationFeatureMissing` | `spot_id` |
> | `placement_mismatch` | `placementMismatch` | `spot_id` |
> | `unresolved_reference` | `unresolvedReference` | `spot_id`、`id` |
> | `floor_building_mismatch` | `floorBuildingMismatch` | `spot_id` |
> | `placement_missing` | `placementMissing` | `spot_id` |
> | `placement_shape_invalid` | `placementShapeInvalid` | `spot_id` |
> | `access_node_invalid` | `accessNodeInvalid` | `spot_id` |
> | `destination_geometry_invalid` | `destinationGeometryInvalid` | `spot_id` |
> | `venue_spot_missing` | `venueSpotMissing` | `event_id`、`spot_id` |
> | `event_reference_unresolved` | `eventReferenceUnresolved` | `event_id`、`id` |
> | `duplicate_event_data_id` | `duplicateEventDataID` | `id` |
> | `all_day_time_mismatch` | `allDayTimeMismatch` | `event_id`、`slot_id` |
>
> `olderThanStored` と `conflictingContentForVersion` は保存の段階のエラーなので、ここに入れない（A-04 で扱う）。
>
> ## 手順
> 1. 47件のうち、`semanticMajorVersion` を直接調べる2件（`testSemanticVersionParsing`、`testSemanticVersionPreReleaseLeadingZero`）は `semver.json` に移す。形は `{"input": "2.0.0", "major": 2}` と `{"input": "2", "major": null}`
> 2. 残りを `cases.json` にする。1つのテストが複数の入力を調べていれば、ケースを分ける
> 3. 本体は、手元だけの一時的なテストで `BundleFixtures.response(...)` の `body` をそのまま書き出して作る。書き出しのコードはコミットしない
> 4. 次のケースを足す。iOS のテストに例が無いか、Kotlin でずれやすいもの
>
>    | 入力 | 期待 |
>    |---|---|
>    | 建物の Feature が無い／`floors` に階が無い／到達ノードの Feature が無い（3ケース） | `unresolved_reference`。**47件に例が無いコード** |
>    | 穴（内側の環）のある建物 | 受け入れる。A-06 の描画の確認にも使う |
>    | `published_at` が小数7桁（`2026-12-11T17:51:18.3597711Z`）、末尾が `+00:00` | 受け入れる。検証は文字列のまま通すだけ。日時として読む試験は A-04 で作る |
>    | 未知の `feature_type`（geometry は Point）、未知の `kind`、未知の `status` | 受け入れ、`fields` で文字列がそのまま残ることを見る |
>    | `categories`・`occurrences`・`events` が `null` | 受け入れ、件数が0 |
>    | `nexus.floors[].name` のキーが無い | 受け入れる |
>    | 引用符の付いた `bundle_version`（`"42"`）、座標（`["141.0", "42.0"]`）、`distance_m`、`bidirectional`（`"true"`） | 4ケースとも `undecodable` |
>    | 2つの違反を同時に含む（spot ID の重複と、会場の欠落） | 先に調べる `duplicate_spot_id` |
>
> 5. iOS の試験で `cases.json` を読み、`ParticipantBundleValidator.validate` の結果と比べる。読み方は `ParticipantBundleSchemaExampleTests.swift:10-16` と同じ相対パス
> 6. 既存の47件は消さない。共有の試験が両OSで安定してから、別の PR で整理する
> 7. 足したケースで iOS が期待と違えば、**期待値を iOS に合わせて書き換えない**。Issue にして、オーナーの判断を待つ
>
> ## 受入条件
> - [ ] 47件すべてが、`source_test` か README の対応表のどこかに載っている
> - [ ] 上の表の23のコードすべてに、1件以上のケースがある
> - [ ] 全ケースで、`headers` の `sha256` と `byte_length` が本体と一致する。わざと違えるケース（大きさ・長さ・SHA-256）は除く
> - [ ] iOS の単体テストが全件合格し、件数と環境を PR に書いた（`docs/ios-ci.md`）
> - [ ] 試験データを1か所だけ壊すと、iOS の試験が失敗する（確かめたら戻す）
> - [ ] `apps/nexus-ios/Nexus/` に変更が無い
>
> ## しないこと
> 地図・経路・検索・イベントの試験データ（A-10〜A-12、A-15、A-16、A-19）。JSON Schema の変更。

### 11.4 A-03：デコードと検証

> **題**：`core`：bundle のデコードと検証を作る
>
> **ラベル**：`type::feature`、`area::android`
>
> ## 目的
> 受信したバイト列とヘッダーから、iOS と同じ規則で、bundle を受け入れるか拒否するかを決める。
>
> ## 前提
> - A-01 と A-02 がマージされている
> - 読むもの：`docs/decisions/E2-5-participant-data-delivery-v2.md` の §5 と §6、`docs/decisions/E2-5-r1-event-delivery.md` の §2、調査書 §6.2 と §9.3、iOS の `ParticipantBundle.swift` と `ParticipantBundleValidator.swift`
>
> ## 作ってよいファイル
> - `apps/nexus-android/core/src/main/kotlin/jp/nexusapp/core/bundle/` と、その試験
> - `apps/nexus-android/core/build.gradle.kts`、`apps/nexus-android/build.gradle.kts`、`apps/nexus-android/gradle/libs.versions.toml`（kotlinx.serialization の追加）
> - A-01 で置いた仮の関数とその試験の削除
>
> ## 公開する形
>
> ```kotlin
> data class BundleHeaders(
>     val sha256: String,
>     val byteLength: Long,
>     val bundleVersion: Long,
>     val schemaVersion: String,
>     val etag: String?,
> )
>
> sealed interface BundleValidation {
>     data class Accepted(val bundle: ParticipantBundle) : BundleValidation
>     data class Rejected(val reason: BundleRejection) : BundleValidation
> }
>
> object BundleValidator {
>     const val HARD_LIMIT_BYTES: Long = 10L * 1024 * 1024
>     const val SUPPORTED_MAJOR: Int = 2
>     fun validate(body: ByteArray, headers: BundleHeaders): BundleValidation
>     fun semanticMajorVersion(version: String): Int?
> }
> ```
>
> `BundleRejection` は A-02 の表の23種を、閉じた型で表す。例外で返さない。
>
> ## 試験データの読み方
> 試験データは Gradle のプロジェクトの外にある。相対パスで読むだけでは、JSON を変えても Gradle が「変わっていない」と見て試験を飛ばす（[公式](https://docs.gradle.org/current/userguide/incremental_build.html)）。`core/build.gradle.kts` の `test` タスクに、次の2つのフォルダーを入力（`inputs.dir`）として登録し、場所は `systemProperty` で渡す。
>
> - `docs/schemas/fixtures`
> - `docs/schemas/examples`
>
> ## 検査の順序
> iOS の `ParticipantBundleValidator.swift:69-100` と `:203-357` に合わせる。最初の違反だけを返す。
>
> 1. 本体かヘッダーの長さが上限を超える
> 2. 長さの一致
> 3. SHA-256（小文字16進の完全一致）
> 4. ヘッダーのメジャー版
> 5. デコード
> 6. `bundle_version` の一致
> 7. 本体のメジャー版、次に地図の GeoJSON のメジャー版
> 8. 不変条件：spot、alias、placement、イベントの順
>
> ## デコードの規則
>
> | 項目 | 規則 |
> |---|---|
> | 未知の項目 | 無視する（`ignoreUnknownKeys = true`） |
> | 必須だが null 可の項目（`kind`、`description`、`placement` と中の各項目、`map`、`cancel_note` など） | 既定値を付けない nullable にする。キーが無ければ拒否する |
> | `categories`・`occurrences`・`events` | キーが無い場合も null の場合も、空の一覧 |
> | 地図の `properties`、`nexus.floors[].name` | `properties` は `feature_type` だけ必須。ほかと階の `name` は、キーが無くても null でもよい |
> | `kind`・`status`・`time_mode`・`participation`・`feature_type` など | 文字列のまま持つ。enum で受けない |
> | geometry | `Point`・`LineString`・`Polygon` だけ。ほかの型や null があれば全体を拒否する |
> | 数値 | `bundle_version` は `Long`、座標は `Double`。引用符の付いた数値と真偽値は受けない |
> | 日時 | 文字列のまま持つ。読む処理は A-04 で `OffsetDateTime` から作る。`Instant.parse` は、古い Android で `+00:00` を読めないおそれがある |
> | ID | 大文字小文字を区別する完全一致。加工しない |
>
> **kotlinx.serialization 1.13.0 は、既定の設定でも引用符の付いた数値と真偽値を受け入れる**（ソースの `StreamingJsonDecoder` に「allowed to be quoted and unquoted」とある）。iOS は拒否するので、`Long`・`Double`・`Boolean` のすべてに、`JsonPrimitive.isString` なら拒否する読み取りを使う。
>
> ## 受入条件
> - [ ] `docs/schemas/fixtures/bundle-validation/cases.json` の全ケースで、拒否はコードと `detail`、受け入れは `expected` の全項目が一致する
> - [ ] `semver.json` の全ケースが一致する
> - [ ] `docs/schemas/examples/participant-bundle-v2.example.json` を受け入れ、spot の ID の並びが `campus_lm_001`、`mb`、`mb_1f_cl_001`、`mb_ent_001` になる
> - [ ] 本番から取得した bundle を手元で受け入れる。取得したファイルはコミットしない
> - [ ] 一度合格させた後に試験データを1か所だけ壊すと、`./gradlew :core:test` が失敗する（確かめたら戻す）
> - [ ] A-01 の仮の関数を消した
> - [ ] `core` の依存は、Kotlin の標準と kotlinx.serialization、kotlinx.coroutines だけ
>
> ## しないこと
> 通信、保存、版の大小の比較、画面のための変換、JSON Schema による検査（未知の項目を拒否してしまうため）。

### 11.5 iOS の修正の案（AD-5）

Android とは別に、オーナーが優先度を決める。作るときは1件ずつ Issue にする。

| 案 | 内容 | 調査書 |
|---|---|---|
| iOS-1 | 案内記事の「経路を確認」を経路プレビューに変える。**先に 1.0 の実機で、記事の画面に何も出ず、目次とマップにだけ通知が出るかを確かめる** | D5 |
| iOS-2 | ホームとイベント一覧で、未公開・更新が必要・通信の失敗を分けて示す | D1 |
| iOS-3 | 保存版があるときも、更新が必要なことを示す | D2 |
| iOS-4 | 手動の再読み込みを用意する | D3 |
| iOS-5 | 案内記事の関連地点を、解決器に通す | D4 |
| iOS-6 | 保存版で今後の枠が0件のとき、「すべて終了」と断定しない | D22 |
| iOS-7 | 検索中も国土地理院の出典を隠さない。**審査係に確かめて必要と分かった場合だけ** | D7 |

D6（受信をメモリに溜める）は、上限で止まり実害が見当たらないので、iOS は直さない。

## 12. 着手するセッションへの引き継ぎ

1. この文書と調査書が `develop` にあることを確かめる。無ければ `docs/android-migration-plan` ブランチにある。
2. `git fetch origin` の後、基準コミット `da309ef` から `origin/develop` までの差分を見る。特に `apps/nexus-ios/`、`docs/schemas/`、`docs/decisions/`、`openapi/`。3月の更新で変わっているはずである。
3. §4.5 の版を公式で確かめ直す。Kotlin の対応表の範囲に収まる組み合わせにする。
4. 調査書の行番号は基準コミットのもの。ずれていたら、`git show da309ef:<パス>` で読む。
5. 計画と実装が食い違ったら、黙って合わせずに、この文書を直す PR を先に出す。
6. iOS の変更が要ると分かったら、Android の PR に混ぜず、Issue にする。
7. 1つの Issue を1つの PR にする。題と説明は日本語で書く。
