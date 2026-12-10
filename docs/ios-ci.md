# iOS の試験の運用

**GitHub Actions では iOS アプリ（`apps/nexus-ios/`）のビルドとテストを行わない**（2026-12-11 オーナー決定）。以前の `ios-xcode-test`（単体テスト）と `ios-release-config`（Release の Info.plist 検査）は `macos-latest` で毎回数十分かかっていた。変更のたびに作業者が手元で試験しているため、[`ci.yml`](../.github/workflows/ci.yml) から外し、develop のルールセット「NexusMobile develop required GitHub CI」の必須チェックからも `ios-xcode-test` を外した。削除前の定義は git 履歴（`.github/workflows/ci.yml`）にある。

## 手元で行うこと

iOS を変える PR では、作業者（開発用 Mac・エージェント）が次を走らせ、結果（件数・通過/失敗、走らせた端末と OS）を PR の本文に書く。

| 試験 | いつ | コマンド |
|---|---|---|
| 単体テスト（Scheme `Nexus`） | iOS を変える PR すべて | `xcodebuild -project apps/nexus-ios/Nexus.xcodeproj -scheme Nexus -destination 'platform=iOS Simulator,id=<SIMULATOR_UDID>' test` |
| 画面監査の UI テスト（Scheme `Nexus Accessibility`） | 画面・読み上げ・地図の表示を変えるとき（関係するテストだけでもよい） | 上の `-scheme "Nexus Accessibility"`。`-only-testing:NexusUITests/<クラス>/<テスト>` で絞れる |
| Release の生成物の検査 | 接続先・Bundle ID・Info.plist・`PrivacyInfo.xcprivacy` を変えるとき、Archive の前 | 下の「Release の検査」 |

### Release の検査

以前の `ios-release-config` と同じ内容。Release を署名なしでビルドし、生成された Info.plist を確かめる（M1-3）。

```bash
xcodebuild -project apps/nexus-ios/Nexus.xcodeproj -scheme Nexus -configuration Release -sdk iphonesimulator \
  -destination 'generic/platform=iOS Simulator' -derivedDataPath /tmp/NexusRelease \
  CODE_SIGNING_ALLOWED=NO CODE_SIGNING_REQUIRED=NO -quiet build
plist=/tmp/NexusRelease/Build/Products/Release-iphonesimulator/Nexus.app/Info.plist
plutil -extract NexusAPIBaseURL raw "$plist"               # https://api.nexus-app.jp
plutil -extract CFBundleIdentifier raw "$plist"            # jp.nexus-app.mobile
plutil -extract ITSAppUsesNonExemptEncryption raw "$plist" # false
plutil -lint /tmp/NexusRelease/Build/Products/Release-iphonesimulator/Nexus.app/PrivacyInfo.xcprivacy
```

## 注意

- GitHub の CI が iOS を検査しないため、PR の「チェックが通った」は iOS の試験が通ったことを意味しない。iOS の試験結果は PR の本文で確かめる。
- 公開リポジトリにはセルフホストランナーを登録しない（PR からワークフローの実行先を変えられるため）。
- GitLab の `.gitlab-ci.yml` にある iOS のジョブ（セルフホストの macOS ランナー向け）は、この決定の対象外で、変えていない。
