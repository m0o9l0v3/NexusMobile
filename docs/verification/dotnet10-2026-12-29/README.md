# .NET 10 移行の検証記録（2026-12-29、#285）

.NET 8.0・EF Core 8.0.6 から .NET 10.0.16・EF Core 10.0.16・Npgsql（EF）10.0.4 へ移したときの確認。**使い捨て環境だけで行い、本番には接続していない。** 本番への適用と iOS 実機の確認は含まない。

| 項目 | 値 |
|---|---|
| 環境 | クラウドのコンテナ（Linux、amd64） |
| 移行前 | `develop` `37ff8c7`（.NET 8） |
| 移行後 | `c3bfb9e`（PR のブランチ） |
| イメージ | どちらもローカルでビルドした public-api。Dockerfile は変えず、土台のイメージにこの環境のプロキシの証明書だけを足した。GHCR の本番イメージではない |
| PostgreSQL | 17.11（本番と同じ digest `b0f9560a…`）と 18.6 |

## 移行 SQL の固定値

| | SHA-256 |
|---|---|
| EF Core 8.0.6（本番に適用済み） | `7cf58c307611ebec07e617add3f18d7fa65eee30c6de16dc2d989d5e4a9da763` |
| EF Core 10.0.16 | `51171581bab40c12101b4814519ed070770a451852fac93c74702dd1d63a3a18` |

- 差は、移行履歴に書く EF の版（2か所の `'8.0.6'` が `'10.0.16'`）と、空行3行だけ。表・制約・索引・権限の SQL は同じ
- EF は自分の版をここに書くため、**EF Core の修正版に上げるたびに SHA-256 が変わる**。版を上げる PR では、差がこの2か所だけであることを確かめて新しい値を記録する
- 本番の DB には流し直さなくてよい。EF 8 の SQL で作った DB に EF 10 の SQL を流しても、履歴（`8.0.6` のまま）と `public` スキーマの `pg_dump` は変わらなかった
- PostgreSQL では、モデルとスナップショットの差は EF 8・10 とも0件

## 結果

| 確認 | 結果 |
|---|---|
| `PublicApi.Tests` | 89件すべて成功（移行前は86件。追加は、信頼した network の `X-Forwarded-For` 2件と、モデルの差が無いこと1件） |
| `MapValidationLegacy.Tests` | 62件すべて成功 |
| 切り替えと復帰（`rehearse-deploy.sh`、NEW＝.NET 10、PREV＝.NET 8） | D1〜D7 すべて合格。同じ DB のまま .NET 8 へ戻し、また .NET 10 へ進められた（[rehearsal.log](rehearsal.log)、[inputs.txt](inputs.txt)） |
| `verify.py`（PostgreSQL 18.6） | 全工程が合格（権限・RLS・監査ログ・バックアップと復元） |
| 新旧の応答の比較 | 下の節 |
| 監査ログのチェーン | .NET 8 と 10 が交互に書いたログを、両方の版の `audit-verify` が合格とした |
| OpenAPI | `/swagger/v1/swagger.json` は移行前とバイト単位で同じ |

### 新旧の応答の比較

本番と同じ順序で作った PG17（`nexus_public` ロール、Studio の移行と `delivery` の権限を含む）に両方のイメージをつなぎ、同じ要求40件の応答（`Date` を除くヘッダーと本文）を比べた。

- 21件は同じ。`/api/v2/bundle` の 200・ETag・304、`/health` と CORS、公開スポット・イベント・近傍検索、ログの受付を含む
- 19件は、エラー（400・404）の本文に `traceId` が増えた。状態コードと、ほかの項目は同じ。.NET 10 の `Results.Problem` の動き。iOS が使う `/api/v2/bundle` の応答は変わらない
- ログ送信の上限は、どちらも転送元の IP ごとに 60 件/分（125件ずつ送り、60件を処理、65件が 429）

## 確認した破壊的変更

| 変更 | この製品への影響 |
|---|---|
| EF Core 9：`Migrate` が、モデルとスナップショットの差を例外にする | PostgreSQL は差が無く影響なし。SQLite で移行を流すテストは型の差が常にあるため、そのテストだけ検査を外した |
| ASP.NET Core 10：`KnownNetworks` が廃止予定 | `KnownIPNetworks` に替えた。設定の名前（`RateLimiting:KnownNetworks`）は変えていない |
| .NET 10：公式イメージの土台が Debian から Ubuntu 24.04 に変わった | `curl` の導入、非 root での起動、ヘルスチェックを確認した |
| Npgsql 10：Kerberos のライブラリが無いと警告を出すことがある | 起動のログには出なかった |
| Npgsql 9：接続の寿命の既定が1時間になった | 影響なし（古い接続が自動で作り直される） |
| Microsoft.Data.Sqlite 10：時差の無い日時を UTC として読む | SQLite は開発とテストだけ。テストは成功 |

出典：[EF Core 9](https://learn.microsoft.com/en-us/ef/core/what-is-new/ef-core-9.0/breaking-changes)、[EF Core 10](https://learn.microsoft.com/en-us/ef/core/what-is-new/ef-core-10.0/breaking-changes)、[ASP.NET Core 10](https://learn.microsoft.com/en-us/aspnet/core/breaking-changes/10/overview?view=aspnetcore-10.0)、[.NET 10](https://learn.microsoft.com/en-us/dotnet/core/compatibility/10)、[Npgsql 9](https://www.npgsql.org/doc/release-notes/9.0.html)、[Npgsql 10](https://www.npgsql.org/doc/release-notes/10.0.html)

## 本番への適用とロールバック

移行の一覧は同じなので、[デプロイの手順](../../deploy-rollback.md) 4.1節の「イメージだけの変更」に当たる。DB の操作は無く、戻すときは前の digest に差し替える。適用はオーナーの承認後に行う。

## 移行前からある不具合（この変更では直していない）

ログ送信の `occurredAt` に `+09:00` のような UTC 以外の時差が付くと、202 を返した後の保存に失敗し、ログが失われる。.NET 8 と 10 で同じ。今の iOS アプリと公開サイトはログを送っていないため、実害は確認していない。
