# Chrome と Rails で試す DBSC

Device Bound Session Credentials（DBSC）の鍵登録と短命 Cookie の更新を、Chrome と Rails 8.1 のログで追うハンズオンです。通常の Cookie 認証との違いは[実験ノート](rails-api/DBSC-notes.md)で解説しています。

ローカル実験専用です。通常ログインは固定ユーザー `alice` を使います。DBSC 側は署名を検証して Cookie を再発行するところまで実装しています。DBSC の Cookie でユーザーを認証する API は未実装です。

## 起動

Windows の Chrome（DBSC が有効な通常プロファイル）と、WSL から使える Docker Compose、mkcert を用意します。WSL の Bash でリポジトリのルートから始めます。

### 初回のみ　Chrome に HTTPS 証明書を信頼させる

既にこのフォルダの localhost.pem と localhost-key.pem で Chrome に証明書警告が出ない場合は起動に進めます。新規に作る場合は実験専用の CA を使います。既存の同名ファイルがある場合は上書き前に退避してください。

```bash
export CAROOT="$HOME/.local/share/dbsc-handson-ca"
mkdir -p -m 700 "$CAROOT"
mkcert -cert-file localhost.pem -key-file localhost-key.pem localhost
certutil.exe -user -addstore Root "$(wslpath -w "$CAROOT/rootCA.pem")"
```

最後の行は Windows の現在のユーザーに、この CA が発行する証明書を信頼させます。確認画面で自分が作成した CA を確認してください。秘密鍵 rootCA-key.pem は共有しないでください。Windows との連携が使えない場合は、エクスプローラーで WSL の上記フォルダを開き、rootCA.pem のコピーを rootCA.cer に改名し、ダブルクリックして「証明書のインストール」→「現在のユーザー」→「信頼されたルート証明機関」を選びます。

### Rails を起動する

```bash
cd rails-api
docker compose up --build
```

Chrome で [https://localhost:9443/up](https://localhost:9443/up) を開き、証明書の警告なしで緑の画面が表示されることを確認します。以下のコードはこのページの DevTools の Console で実行します。

## 通常の Cookie 認証を試す

```js
await fetch("/login", { method: "POST" })
await (await fetch("/me")).json() // { user: "alice" }
await fetch("/logout", { method: "POST" })
(await fetch("/me")).status // 401
```

## DBSC の登録と更新を観察する

```js
await fetch("/dbsc/login", { method: "POST" })
await new Promise(resolve => setTimeout(resolve, 7000))
await fetch("/up")
```

起動したターミナルで、Chrome が自動送信する POST を確認します。

1. `/dbsc/register` が 200 を返すと、登録が完了し、有効期間 5 秒の Cookie が発行されます。
2. `/dbsc/refresh` で 403 の後に 200 が返れば、チャレンジの取得と署名の検証が成功し、Cookie が 5 分間更新されます。

`/up` は認証不要のヘルスチェックです。登録のログがない場合は Chrome の DBSC 設定と接続先のホスト名・ポートを確認してください。

終了は Ctrl+C です。Rails を再起動するとメモリ上のセッションは消えます。開発用コマンドは [Rails API の README](rails-api/README.md) にあります。
