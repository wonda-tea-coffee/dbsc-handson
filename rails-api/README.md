# DBSC 用 Rails API

[証明書の準備・起動・動作確認](../README.md) ｜ [実験ノート](DBSC-notes.md)

Rails 8.1 の API モードで動作します。Puma が親ディレクトリの `localhost.pem` と `localhost-key.pem` を読み取り専用で使います。DB は使わず、セッションはプロセス内の MemoryStore に保存します。

## 実装を読む

- [ルーティング](config/routes.rb) で各リクエストの処理先を確認できます。
- [通常ログイン](app/controllers/sessions_controller.rb) は `__Host-normal-session` を発行し、`GET /me` でユーザーを確認します。
- [DBSC ログイン](app/controllers/dbsc/sessions_controller.rb) は登録用のチャレンジを発行します。
- [DBSC 登録・更新](app/controllers/dbsc/registration_controller.rb) は ES256 の署名とチャレンジを検証し、`__Host-dbsc-session` を発行します。

## 開発用コマンド

起動中に別のターミナルで `rails-api` ディレクトリから実行します。

```bash
docker compose exec api bin/rails routes
docker compose exec api bin/rails console
docker compose logs -f api
```

依存関係を変更したら `docker compose up --build` で再ビルドします。

## Request spec

証明書の準備後、`rails-api` で実行します。起動中の開発サーバーとは別のコンテナで、通常のログイン・ログアウトと DBSC の登録・更新を検証します。ブラウザの代わりにテスト内で ES256 の鍵を生成して JWT に署名します。

```bash
docker compose run --build --rm --no-deps api bundle exec rspec
```
