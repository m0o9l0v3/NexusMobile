# 構内屋外歩行ネットワーク台帳（座標なし）

構内の屋外歩行ネットワークのトポロジー・通行属性・区間距離の台帳（`#32`）。2026-12-10 のオーナー判断により、QGIS 作業ファイル（`構内歩行ネットワーク.gpkg`）の最新 40 ノード・47 辺構成を正のデータとして確定した（来場者駐車場は対象外）。座標を含む配布用 GeoJSON はリポジトリ外に生成し、本ディレクトリには座標やローカルパスを含めない。

| ファイル | 内容 | 状態 |
|---|---|---|
| `campus_nodes_draft.csv` | 屋外経路ノード 40 行（`campus_n_001`〜`campus_n_040`。有効 35 点 `confirmed`・不使用 `retired` 5 点：`campus_n_011`・`campus_n_016`・`campus_n_018`・`campus_n_019`・`campus_n_025`） | 確定済み（座標は配布 GeoJSON 側で管理） |
| `campus_edges_draft.csv` | 屋外経路の辺 47 行（`campus_e_001`〜`campus_e_047`。有効 39 本 `confirmed`・不使用 `retired` 8 本：`campus_e_007`・`campus_e_014`・`campus_e_016`・`campus_e_019`・`campus_e_021`・`campus_e_022`・`campus_e_026`・`campus_e_031`） | 確定済み（有効 39 本すべて `distance_m` 記入済み） |

- ID は E1-2（`campus_n_{seq:03}`）と E1-4（屋外辺 `campus_e_{seq:03}`）に従う。採番した ID は変えず、使わなくなっても再利用しない。
- 確定済みの通行属性（2026-12-10 オーナー承認）：有効 39 本はすべて `bidirectional=true`。`campus_e_025` のみ `path_kind=stairs` / `accessibility=not_accessible`、他の有効 38 本（入口枝線 `campus_e_041`〜`044`・`046`・`047` を含む）は `path_kind=walkway` / `accessibility=accessible`。通常歩行（有効 39 本）・車いす（`accessibility=accessible` の 38 本）とも、正門（`campus_n_001`）から全有効 35 点へ到達可能。
- 屋外直結 13 棟（`ab`・`amh`・`aptr`・`ar`・`ctc_main`・`ctc2`・`dh`・`dvh`・`hgr_a`・`hgr_b`・`lbh`・`mb`・`sab`）は、それぞれ専用の `entrance_approach` ノードへ 1 対 1 で対応付けている（`ptb` のみ屋内連絡）。
- 従来の `road_arena_ctc_pk`（148 m 記録）は旧資料の区間ずれとして不採用を確定済み。
- `distance_m` は、EPSG:6680 の確定経路形状を WGS 84（小数 6 桁）へ変換したうえで局所 ENU（E1-5）により算出した 0.1 m 単位の確定長である。
- 配布 GeoJSON の `estimated_seconds` は、本台帳の `distance_m` と `path_kind` から次の規則で求める（2026-12-10 の生成時の規則。同日の NexusStudio 取り込みで根拠 `expectedPathSeconds` として使い、有効 39 本すべてが台帳からの再計算と一致することを確かめた）。
  - 通路（`walkway`）は 80 m/分（`80 / 60` m/s）、階段（`stairs`）は 0.8 m/s。
  - `max(1, round(distance_m / 速度))`。丸めは四捨五入（0.5 は切り上げ。JavaScript の `Math.round` と同じ。Python の `round()` は偶数丸めのため使わない。例：`campus_e_025` は 34.0 / 0.8 = 42.5 → 43 秒）。
