# Android 自動リリース

`Auto Release` は、`main` にプルリクエストがマージされた後に Android の成果物をビルドして公開します。バージョンタグを作成し、AAB と ABI 別 APK を GitHub Release に添付します。`no-release` ラベル付きのプルリクエストはスキップされます。

## 必要なリポジトリ Secrets

初回リリースの前に、リポジトリの **Settings > Secrets and variables > Actions** で次の Secrets を登録してください。

| Secret 名 | 値 |
| --- | --- |
| `KEYSTORE_BASE64` | アップロード用 keystore ファイルを1行の Base64 にしたもの |
| `KEY_STORE_PASSWORD` | keystore のパスワード |
| `KEY_PASSWORD` | 署名鍵のパスワード |
| `KEY_ALIAS` | 署名鍵の alias |

既存の Android リリースや Google Play のアップロードに使っているものと同じ署名鍵を継続して使用してください。鍵は安全な場所にバックアップし、keystore、パスワード、`key.properties` をリポジトリにコミットしないでください。

Windows PowerShell で keystore を改行なしの Base64 に変換するには、次を実行します。

```powershell
[Convert]::ToBase64String([IO.File]::ReadAllBytes(".\upload-keystore.jks"))
```

出力を `KEYSTORE_BASE64` Secret に登録してください。Workflow はアプリのバージョン変更やビルドの前に、4つの Secrets の登録と keystore のデコードを検証します。パスワードや alias が誤っている場合は、Android の署名ビルドが失敗します。

## 起動条件と成果物

Workflow は `main` へのプルリクエストがマージされた後に実行されます。ただし、`no-release` ラベル付きのものと、スタックされたプルリクエストの最終以外は対象外です。既定ではバージョンの中央の数値を増やし、`proud` または `shame` ラベルがあれば対応する数値を増やします。成功すると Release に次を添付します。

- Google Play 用 Android App Bundle (`.aab`)
- `armeabi-v7a`、`arm64-v8a`、`x86_64` 向け APK

公開リポジトリで標準の GitHub-hosted Linux runner を使う場合、ビルド実行は無料です。対象のプルリクエストがマージされ、署名 Secrets が登録されるまで Release は作成されません。
