# Cookieをコピーできるのに、なぜDBSCが効くのか

2026年12月20日 ｜ Chrome × Rails 8.1 ｜ ローカル実験の記録

普通のログインで発行されたCookieをシークレットウィンドウにコピーした。そちらでは一度もログインしていないのに、`/me` は `alice` を返した。サーバーが確認したのは、受け取った値に対応するセッションがあること。送ってきたブラウザが最初と同じかどうかは、Cookieだけでは分からない。

**DBSC（Device Bound Session Credentials）では、短命Cookieを更新するたびに、登録した鍵で新しいお題に署名できるかを確かめる。** 普段のアクセスにはCookieを使える。たとえ有効なCookieがコピーされても、それだけで次のCookieを取得し続けることはできない。

今日動かしたのは、Chromeが自動で鍵を登録し、Cookieの期限切れをきっかけに署名を返し、Railsが検証してCookieを再発行するところまで。DBSC側で「このCookieの持ち主はalice」と判定する部分はまだ作っていない。

## まず、今日いちばん面白かったログを読む

ログインして7秒待ち、JavaScriptから `fetch("/up")` を呼んだ。Railsのログを時刻順に要約したものがこれ。時刻は日本時間で、更新の2行はログ上のID先頭8文字が同じだった。

| 時刻 | Railsに届いたリクエスト | 結果 | 何が起きたか |
|---|---|---|---|
| 22:19:43 | POST /dbsc/login | 200 | RailsがChromeに鍵の登録を依頼 |
| 22:19:43 | POST /dbsc/register | 200 | Chromeが公開鍵と署名を送り、Railsが5秒のCookieを発行 |
| 22:19:50 | POST /dbsc/refresh | 403・JWTなし | Railsが今回のお題を返す |
| 22:19:50 | POST /dbsc/refresh | 200・JWTあり | Railsが署名とお題を検証し、5分のCookieを再発行 |
| 22:19:50 | GET /up | 200 | 保留されていたリクエストがRailsに到着 |

**自分で呼んだのは先頭と末尾だけ。** 真ん中の3つのPOSTを送ったのはChromeだった。

`/up` はRailsのヘルスチェックで、認証処理はない。登録時に指定した対象範囲に入っていたので、Chromeが送信前にCookieの不足に気づいた。今回の見どころは緑の画面よりも、**GETがRailsに届く前に2回のPOSTが並んだこと**。GETの200だけでは認証の成功を判定できない。

## 混乱したら、値を4つに分ける

以下のA〜Eは説明用の記号。実際はそれぞれ別の乱数を使う。

| 値 | どこを通るか | 何に使うか |
|---|---|---|
| 登録用の `session_id`（A） | loginで発行したCookie → register | 登録を開始したときのお題を探す |
| `challenge`（B、更新時はE） | Railsのレスポンスヘッダー → 署名されたJWTの `jti` | 今回発行したお題への返答か確かめる |
| `session_identifier`（C） | 登録成功のJSON → 更新時の `Sec-Secure-Session-Id` | 期限切れ後も登録済みの公開鍵を探せるようにする |
| 短命Cookieの値（D） | 登録・更新時の `Set-Cookie` → 普段のリクエスト | 認証に使う短期の値。サーバー側の認証処理は未実装 |

AとDは同じ名前のCookieを使う。登録が終わると `__Host-dbsc-session` の中身がAからDに置き換わる。Cは別の文字列で、公開鍵を探すためのキー。**Cookieが消えた後も更新できるのは、ChromeがCを覚えているから。**

### Railsのメモリに残るもの

```text
ログイン直後       A → { challenge: B }
登録成功後         C → { jwk: 公開鍵 }
更新の403を返す時  C → { jwk: 公開鍵, challenge: E }
更新の200を返す時  C → { jwk: 公開鍵 }
```

ここでCそのものは文字列。Cをキーにして取り出すデータがHash。更新では `merge` でお題を追加し、`except` で取り除く。どちらも新しいHashを返すので、結果を `write` する。

表は更新に必要な状態だけを抜き出した。現行コードでは登録成功後もAの下に公開鍵のコピーが残る。Aの役目は終わっているので削除できる。Dとユーザーの対応表はまだない。

## 登録と更新で、何を信用するかが変わる

### 登録時にJWTを2回デコードした理由

[ログイン処理](app/controllers/dbsc/sessions_controller.rb) が `Secure-Session-Registration` に登録先とchallengeを載せる。Chromeは鍵ペアを作り、秘密鍵を手元に保持したまま、登録先へ `Secure-Session-Response` ヘッダーで署名付きJWTを送る。

| 実際に見えた項目 | 読み方 |
|---|---|
| Header の `typ: dbsc+jwt` | DBSC用の証明 |
| Header の `alg: ES256` | 今回使われた署名方式。検証側でも許可する方式を固定する |
| Header の `jwk` | 公開鍵をJSONで表現したもの。今回はP-256の座標 `x` と `y` があり、秘密鍵の `d` はない |
| Payload の `jti` | 今回サーバーが渡したchallenge |
| Signature | HeaderとPayloadを対象にした署名 |

1. **読む。** 最初の `JWT.decode` は検証を無効にし、公開鍵の候補を取り出す。この段階では内容を信用しない。
2. **鍵を復元する。** `JWT::JWK.import` でHashをJWKに変換し、`verify_key` でOpenSSLの検証用鍵を得る。
3. **確かめる。** 2回目の `JWT.decode` で署名を検証する。成功したら、検証済みの `jti` とAから取り出したBを照合する。

2回のデコード結果を比較する必要はない。署名が正しいかはgemが検証し、今回のお題への返答かはアプリが確認する。

**ここで分かるのは、提示された公開鍵に対応する秘密鍵で署名されたこと。** 誰でも自分の鍵ペアは作れる。誰の鍵として登録してよいかを決めるには、本人確認済みのログインと登録処理を結び付ける必要がある。署名だけで本人の身元や鍵のハードウェア保管までは分からない。

### 更新時はなぜ1回で済むのか

[登録・更新処理](app/controllers/dbsc/registration_controller.rb) の `refresh` では、Cで保存済みの公開鍵を取り出せる。ここで相手が新たに持ち込んだ鍵を採用すると、別の人が自分の鍵で署名したものまで通してしまう。

今回の1回目の更新にはJWTがなかった。RailsはEを保存し、403と一緒に次のヘッダーを返した。

```http
Secure-Session-Challenge: "E";id="C"
```

ChromeがEに対する証明を送り直す。Railsは保存済みの鍵で署名を検証し、保存したEが存在して `jti` と一致する場合だけ更新する。成功後はEを削除する。**過去の署名が数学的には正しくても、使用済みのお題では更新できない。** Rubyでは `nil == nil` が真なので、お題の存在確認も必要だった。

## Chromeに渡した設定を読み直す

| 登録レスポンスの項目 | Chromeに伝えたこと |
|---|---|
| `session_identifier` | 更新するときはこのIDを送ってほしい |
| `refresh_url` | 更新先は `/dbsc/refresh` |
| `scope` | 今回は `https://localhost:9443` 全体。`include_site: false` なので別ポートは対象外 |
| `credentials` | どのCookieが必要か。今回は名前と `Secure; HttpOnly; Path=/; SameSite=Lax` を指定 |

`credentials` は照合条件。実際の値と期限をブラウザに渡すのは `Set-Cookie`。JSON上で `attributes` は任意でも、Cookieの照合には属性が使われるため、今回は明示した。

`__Host-` で始まるCookieにはHTTPS、Secure、明示的な `Path=/`、Domain属性の省略が必要。Railsの `cookies` は今回の設定では既定でルートパスを出力する。Cookieの送信範囲とDBSCの適用範囲は別々に考える。特にCookieはポートで分離されない。

## 詰まった順に振り返る

| 観察 | 切り分けと学び |
|---|---|
| 登録へのPOSTは来たのにJWTがnil | 最初は署名するお題を渡していなかった。今回の登録ではchallengeを付けるとJWTを観察できた |
| 登録へのPOST自体が消えた | ヘッダー末尾の余分なセミコロンを含む部分を取り除くと復旧。Structured Fieldsでは区切りの後にパラメーターが必要 |
| 403を返しても署名付きの再送が来ない | challengeにセッションIDを付けた後、同じIDで `JWT: false → true` を確認 |
| JWTありが何回も来た | 署名が届いた後も毎回新しいchallengeと403を返していた。JWTの有無で処理を分けた |
| 更新成功後にもう一度POSTが来た | 更新後のCookie寿命だけを変えて比較した。下記参照 |

### なぜ5秒から5分に変えたのか

| 登録時 | 更新時 | ログで観察した順序 |
|---|---|---|
| 5秒 | 5秒 | 403 → 200 → 400 → GET /up |
| 5秒 | 5分 | 403 → 200 → GET /up |

調べたChromiumのソースには、有効なCookieでも残り寿命が120秒以下なら、ほかの条件次第で先回りして更新を試みる処理がある。5秒のCookieは発行直後からこの範囲に入る。**先回り更新は有力な仮説。** RailsログだけではChrome内部の判断も、3回目が400になった正確な理由も確定できない。120秒は参照した実装の値で、DBSC共通の規則ではない。

## もう一度動かして理解を確かめる

[起動手順](README.md) に従い、Chromeで https://localhost:9443/up を開く。DevToolsのConsoleで次を実行する。

```js
await fetch("/dbsc/login", { method: "POST" })
await new Promise(resolve => setTimeout(resolve, 7000))
await fetch("/up")
```

1. Application → Cookies で登録後の短い有効期限と更新後の長い有効期限を見る。
2. `rails-api` で `tail -f log/development.log` を開き、同じIDの先頭部分で `JWT: false → true`、ステータスが403 → 200になるかを見る。Railsの `JWT: true` はヘッダーが存在したという意味で、検証結果はその後の処理で決まる。
3. 更新直後にもう一度 `await fetch("/up")` を実行する。まだ十分な寿命があれば、今度は更新なしでGETが届くと予想できる。

## 明日の自分への3問

**有効な短命Cookieをコピーされたら？**
一般にそのCookieだけで認証する構成では、サーバーが受け付ける間は利用され得る。ブラウザ上の期限だけに頼らず、サーバーでも期限を確認する必要がある。今日コピーして確認したのは通常ログイン側だけ。

**公開鍵とセッションIDまで知られたら？**
新しいchallengeを受け取れても、対応する秘密鍵がなければ新しい署名を作れない。公開鍵とIDを持っていることだけで更新を許さないのが肝心。

**HTTPSと使い捨てのchallengeは何を守る？**
HTTPSは通信相手を確認し、経路上の盗聴や改ざんを防ぐ。challengeは過去の署名の再利用を防ぐ。未使用の証明を先に使われる場合や同時送信まで考えると、期限に加えて、照合と消費を一度だけ成功させる仕組みが要る。

## 続きはここから

**次の実験は、短命Cookieで保護した `/dbsc/me` を作ること。** 今の [通常版 /me](app/controllers/sessions_controller.rb) は別のCookieを読む。DBSC側では次を揃えると、冒頭の実験と比較できる。

- 登録・更新時に短命Cookieの値とユーザーを紐付け、サーバーでも有効期限を管理する。
- 期限内は本人の情報を返し、期限切れなら401を返す。通常ログインのCookieで代替しない。
- 更新時に秘密鍵を使える元のブラウザと、短命Cookieだけを持つ別ブラウザの違いを観察する。

実験用実装の宿題も残っている。登録時の広告はES256とRS256だが検証はES256のみ。登録待ちと登録済みの状態を分け、欠落・不正なJWTやJWKを安全に拒否し、challengeに短い期限を設けたい。現在のMemoryStoreはプロセス内限定で、読み込みと書き込みの間の同時実行も防いでいない。

## 読み返す資料

- [W3C編集草案](https://w3c.github.io/webappsec-dbsc/) の §8.6、§8.8、§9.6〜9.10 にCookie照合、更新、設定JSON、署名形式の説明がある。
- [Chromeの実装ガイド](https://developer.chrome.com/docs/web-platform/device-bound-session-credentials) で登録・更新のHTTP例を追える。
- [Chromiumの先回り更新の判定](https://chromium.googlesource.com/chromium/src/%2B/refs/heads/main/net/device_bound_sessions/session_service_impl.cc#1418) と [呼び出し元](https://chromium.googlesource.com/chromium/src/%2B/refs/heads/main/net/device_bound_sessions/session_service_impl.cc#508) が5秒と5分の実験の手がかり。
- [ruby-jwt](https://ruby-jwt.org/) のJWKとECDSA、[MDNのSet-Cookie](https://developer.mozilla.org/en-US/docs/Web/HTTP/Reference/Headers/Set-Cookie)、[RFC 9651 §3.1.2](https://www.rfc-editor.org/rfc/rfc9651.html#section-3.1.2) で各形式を確認できる。
