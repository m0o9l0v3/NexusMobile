# Map data source layers

MapDataset の座標データは、原本、正規化ソース、配布生成物を分離して管理する。

| 層 | パス | 役割 |
|---|---|---|
| 原本記録 | `raw/<date>/` | 実測・撮影時点の値、証拠ファイルのハッシュ、抽出条件を保存する |
| 正規化ソース | `normalized/` | canonical ID と座標・出典を対応付け、生成処理へ渡せる形に整理する |
| 現地測量 | `survey/` | 建物の現地測量の野帳・測量設定のひな形（[計画](../docs/map-data/campus-survey-plan.md)） |
| 建物の出典 | `normalized/building-provenance.csv` | 14棟の形の資料・取得日・方法・利用条件（承認番号 `R 8JHs 652`）・精度 |
| メタデータ | `metadata/` | 国土地理院使用承認（`R 8JHs 652`）条件(4)の JIS X 7115（JMP 2.0）準拠メタデータ（履歴情報を含む） |
| 配布生成物 | リポジトリ外で生成し NexusStudio へ投入 | JSON Schema v2.0.0 に適合し、参照整合と公開条件を満たした GeoJSON だけを扱う |

## 本番への公開

- **2026-12-11（JST）**: 正式構内地図 v2.0.0（115 Features：建物 14・正式入口 13・屋内ノード 13・屋外ノード 35・歩行辺 39・正門 `campus_lm_002`。sha256 `f3e9de0d1d6d04fa3972b2597c92ecd50eecdbad0164520c1c4e45763978b147`）と、Spot 15 件（14 棟と正門。種別はすべて `facility`、U-2 の説明文は 10 棟、`ab`・`aptr`・`hgr_a`・`hgr_b` と正門は `null`）を NexusStudio から1つの Release で公開した。参加者 bundle は版 3（schema 2.1.0、61,718 バイト）。公開判定の阻止は 0 件、警告は `bundle_grew` と説明文の `spot_description_pending_supply`（#49 はクローズ済み）だけ。公開後のスモーク確認（Feature 数、`campus_e_025` の階段・`not_accessible`、正門の到達ノード、U-2 の一致）はすべて合格。
- 公開判定に使った承認済み設定（キャンパスの範囲・出発ノード `campus_n_001`）は m0o9l0v3/NexusStudio#60、座標変換なしのフロアの規則は m0o9l0v3/NexusStudio#61、本番 Studio への設定の受け渡しは m0o9l0v3/NexusInfra#33。
- 現地での受入（#33・#79）と、国土地理院への成果品の提出（承認番号 `R 8JHs 652` の条件(2)）は未了。条件(2) の提出物とメールの下書きは 2026-12-11 に用意した（手順と判断は [K-3](../docs/decisions/E1-4-r4-k3-gsi-procedure.md) §0.2）。

## 入口座標

`normalized/entrances.csv` は、屋外直結 13 棟（`ab`・`amh`・`aptr`・`ar`・`ctc_main`・`ctc2`・`dh`・`dvh`・`hgr_a`・`hgr_b`・`lbh`・`mb`・`sab`）の入口座標および `outside_node_id`・`floor_id`・`inside_node_id`・`is_primary`・`accessibility` を正規化したもの。

- 2026-12-10 のオーナー判断により、構内作業データ（`構内歩行ネットワーク.gpkg`）の最新 35 有効ノード・39 有効辺を正のデータとして採用し、屋外直結 13 棟（`aptr` を含む）の入口座標・接続情報を確定した（`ptb` のみ屋内連絡）。
- 旧 `mb_ent_001` の Google マップ由来ピンは撤去し、`campus_n_008` の確定座標へ置き換えた（`IMG_2922.HEIC` の EXIF GPS は原本記録 `raw/2026-09-19/entrance-photo-metadata.csv` に保持）。
- `hgr_a` と `hgr_b` は別の建物・別の入口IDを維持し、屋外ノードおよび座標も `campus_n_020` と `campus_n_021` へ個別に分離した。
- 既存 12 棟の証拠写真リンク（`source_photo` / `source_photo_sha256`）は引き続き保持する。

## 航空神社

**2026-11-12 に地図から外した**（[E1-4 改訂3](../docs/decisions/E1-4-r3-apple-map-alignment.md) H-5。Apple の地図に無く、オープンキャンパスとの関わりも薄いため）。以下と `normalized/landmark-coordinate-review.csv` は、座標を決めたときの記録として残す。対応設定はこの CSV を読まず、原本 GeoJSON の `lm_koku_shrine` も除外する。`campus_lm_001` は廃止 ID として再利用しない。

`normalized/landmark-coordinate-review.csv` は `IMG_2673.HEIC` の撮影位置と既存実測Excelの座標差（約117 m）を記録する。2026-11-02 に利用者が**写真の撮影位置を正式座標に採用**した（m0o9l0v3。撮影位置の水平精度は約18 m）。ID は E1-4 改訂1 R-4 の形式で `campus_lm_001` とし、旧 ID `lm_koku_shrine` は同じ CSV の `legacy_id` 列に移行の対応として残す（参加者向けの alias にはしない。E2-5 O-3a）。

## 写真原本

HEIC原本は容量と位置情報の機微性を考慮してリポジトリへ複製しない。`raw/2026-09-19/entrance-photo-metadata.csv` にファイル名、SHA-256、ファイルサイズ、EXIF値を保存し、手元の原本との同一性を確認できるようにする。
