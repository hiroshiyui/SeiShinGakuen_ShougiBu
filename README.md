# 清正学園将棋部

端末内の AI と、または同じ LAN の相手と指す本将棋ゲーム（Android、
Linux デスクトップ）。タップ（デスクトップではクリック）で 9×9 将棋盤を
動かし、合法手判定（王手・二歩・打ち歩詰め・千日手）を完全に行い、
NNUE 評価関数と αβ 探索の AI 対局相手は端末内（オフライン）で動作する。

## ダウンロード

<a href="https://f-droid.org/ja/packages/org.seishingakuen.shougibu/"><img alt="F-Droid で入手" src="./docs/badges/get-it-on-fdroid-ja.png" height="80"/></a>
<a href="https://hiroshiyui.itch.io/seishingakuen-shougibu"><img alt="itch.io で入手" src="./docs/badges/available-on-itchio.svg" height="80"/></a>

- **[F-Droid](https://f-droid.org/ja/packages/org.seishingakuen.shougibu/)**
  — F-Droid クライアントから入手すると自動で更新通知が届く。
- **[itch.io](https://hiroshiyui.itch.io/seishingakuen-shougibu)**
  — 日本語ストアページから APK や Linux 版を直接ダウンロード。フォロー登録で
  更新通知が受け取れる。
- **[GitHub Releases](https://github.com/hiroshiyui/SeiShinGakuen_ShougiBu/releases)**
  — リリースノート全文と SHA-256 ハッシュ付きの一次配布窓口。

itch.io と GitHub Releases は同じ署名鍵で署名された同じ APK を配信して
いるので、あとから別の窓口の最新版に再インストール無しで更新できる。
F-Droid 版は F-Droid 側がソースからビルドして独自の鍵で署名するため、
他の窓口の APK とは相互に上書き更新できない（アンインストールが必要）。動作環境は
Android 7.0（API 24）以降 / arm64-v8a。Google Play ストアは方針として
対象外。

**Linux デスクトップ版**は GitHub Releases と itch.io で AppImage として配布
（`seishingakuen-v<X.Y.Z>-x86_64.AppImage`）。`chmod +x`
して実行するだけで、インストール不要。glibc 2.31 以降（Ubuntu 20.04 /
Debian 11 以降）の x86_64 環境で動作する。GitHub Releases の
`.sha256` ファイルで整合性を確認できる。

1.3.2 より後のリリースでは、GitHub Releases の APK と AppImage に、作者の
GPG 鍵による署名ファイル（`.asc`）も付く。次のように確認できる:

```bash
curl -sL https://github.com/hiroshiyui.gpg | gpg --import
gpg --verify <ファイル名>.asc <ファイル名>
```

鍵の指紋は `37A4 5B21 B45E A42E BE6C  E74C 9F35 3471 AF05 D276`。

## スクリーンショット

| タイトル画面 | 対戦相手選択 | 対局画面 |
|:---:|:---:|:---:|
| <img src="docs/screenshots/01_main_menu.png" width="220" alt="タイトル画面 — 対局モードと対戦相手（丸い肖像付き）を選び、新規対局 / 棋譜検討 / 詰将棋 / 設定へ進む。「通信対戦」からは LAN での人対人の対局へ（中断した対局があれば「続きから」も表示）。背景は部員・先生の絵から毎回ランダムに選ばれる。"> | <img src="docs/screenshots/02_character_picker.png" width="220" alt="対戦相手選択画面 — 8 人の部員・先生から指す相手を選ぶ。上半分に選択中キャラの肖像と紹介、その相手とのあなたの戦績、下半分に Lv 1〜8 のグリッド。"> | <img src="docs/screenshots/03_in_game_start.png" width="220" alt="Lv 4（伊藤明）との対局開始。盤の上に対戦相手、盤の下にあなたのアバターが肖像と名前付きで並び、あなたの吹き出しに対局前のあいさつ。下部に「加藤先生！教えてください！」ボタン。肖像はどちらも対局の流れで表情が変わる。"> |

| 先生モード | 棋譜検討（一覧） | 棋譜検討（解析） |
|:---:|:---:|:---:|
| <img src="docs/screenshots/04_teacher_mode.png" width="220" alt="先生モード — 探索による上位 3 手の候補を勝率 % 付きで表示。候補表示中は盤が少し縮み、盤の下にあなたのアバターが残る。"> | <img src="docs/screenshots/05_kifu_library.png" width="220" alt="棋譜検討の一覧画面 — 保存した .kif が新しい順に並び、各行に日時・対局者・結果と手数、削除ボタン。"> | <img src="docs/screenshots/06_kifu_reviewer.png" width="220" alt="棋譜検討の盤面再生 — 各手の先手勝率と分類バッジ（◎好手 / △疑問手 / ×悪手）、悪手 / 疑問手なら推奨手を表示。その下の形勢グラフは各手の先手勝率を棒で示し、タップでその手へ移動できる。"> |

| 詰将棋（出題） | 詰将棋（正解） | 表情の変化（思考中） |
|:---:|:---:|:---:|
| <img src="docs/screenshots/07_tsume_problem.png" width="220" alt="詰将棋の出題画面 — 1手詰・3手詰・5手詰のタブに解いた数、今日の一問、盤面の下にヒント / やり直し / 前後の問題ボタン。"> | <img src="docs/screenshots/08_tsume_solved.png" width="220" alt="詰将棋を解いたところ — 「正解！ 詰みです」と表示され、問題名に【済】、タブの解いた数が 1/40 に増える。"> | <img src="docs/screenshots/09_thinking_face.png" width="220" alt="AI の思考中 — 盤の右上に「思考中…」、盤の上の対戦相手が考える表情に変わっている。"> |

| 通信対戦（対局を探す） | 通信対戦（後手の盤面） | 通信対戦（再戦） |
|:---:|:---:|:---:|
| <img src="docs/screenshots/10_lan_lobby.png" width="220" alt="通信対戦のロビー — 同じ Wi-Fi で見つかった対局が端末名と IP アドレス付きで並び、タップで参加する。"> | <img src="docs/screenshots/11_lan_gote_board.png" width="220" alt="通信対戦で後手を持った側の画面 — 盤が 180° 回り、自分の駒が手前に来る。盤の上に相手のアバターと端末名・手番（先手）、盤の下に自分のアバターと端末名（後手）。"> | <img src="docs/screenshots/12_lan_rematch.png" width="220" alt="通信対戦の終局ダイアログ — 投了の結果とあなたのひと言、棋譜の保存先、相手が再戦を希望していることを表示。「再戦」で先後を入れ替えて次の対局を始める。"> |

| アバター選択 |
|:---:|
| <img src="docs/screenshots/13_avatar_picker.png" width="220" alt="アバター選択画面 — 女子 8 人・男子 8 人の生徒から自分の姿を選ぶ。選択中のアバターは金の枠で囲まれ、「なし」「戻る」「決定」ボタンが並ぶ。初回起動時と設定から開く。"> |

## 主な機能

- **完全な本将棋ルール** — 王手、二歩、打ち歩詰め、千日手（連続王手の千日手は反則負け）、入玉判定（27 点法）まで native ルール層で処理。
- **オフライン AI 対局** — 姉妹プロジェクト [ShogiDojo](https://github.com/hiroshiyui/ShogiDojo/) の思考エンジン（Rust 製、やねうら王にならった αβ 探索）と、K-P 型の NNUE 評価関数（`models/nnue_kp256.nnue`、0.9 MB）を端末内で動かす。探索には端末の高速コアを 2 つまで使い、強さは各キャラクターの読む局面数（nodes）と temperature の組で 8 段階に調整。Lv 8 は時間の許すかぎり深く読むので、とても強い。弱いキャラクターほど一手ごとに「気分」を抽選し、普段はゆるく指しつつ、たまに鋭い一手を返す。
- **8 人の対戦相手** — 対戦相手選択画面で部員と先生から選んで対局。Lv 1 佐藤竜太郎 / Lv 2 鈴木すず / Lv 3 高橋ゆり子 / Lv 4 伊藤明 / Lv 5 中村アリス（部長）/ Lv 6 テリー・クラーク（主将）/ Lv 7 吉田なな（顧問）/ Lv 8 加藤よしこ（師範）。各キャラクターは肖像画 + 紹介付きで、選択した相手は対局中も上部に表示される。
- **表情が変わる対戦相手** — 盤面上部の肖像は対局の流れに合わせて表情が変わる。AI の思考中は考える顔、形勢が良ければ嬉しい顔、苦しければ困った顔になり、王手をかけられたり飛車・角を取られたりすると一瞬たじろぐ。終局時は勝ち / 負けの表情を対局終了ダイアログにも表示する。8 人それぞれに 6 種類の肖像を用意。
- **あなたのアバター** — 16 人の生徒（女子 8 人・男子 8 人）から自分の姿を選べる。初回起動時に一度だけ選択画面が開き（「あとで」で後回しにできる）、設定からいつでも変更できる。対局中は盤の下に自分の肖像と名前が並び、対戦相手と同じく 6 種類の表情で反応する。AI 戦では相手の表情と対になり（相手が嬉しそうならあなたは困った顔、相手が負ければあなたは勝ちの顔）、加藤先生が候補手を考えている間は考える顔になる。通信対戦では相手の画面にもあなたのアバターが表示され、王手や飛車・角を取った瞬間には双方の表情が変わる。ひと言は男女それぞれの言葉づかいで吹き出しに出るが、自分の端末にだけ表示し、相手には送らない。
- **先生モード** — 対局中に「加藤先生！教えてください！」ボタンを押すと、現局面を加藤先生の強さで読んで上位 3 候補手を勝率付きで提示。実際に指す手はプレイヤー自身が選ぶ。
- **対局体験** — 待った（多段階 undo）、投了、最終手ハイライト（直前の手は状態表示にも「☖3四歩」のように表示）、王手の表示（玉のマスが赤くなり、状態表示にも「王手！」と出る）、指せない駒やマスをタップしたときの赤い点滅と短い振動、駒音／効果音（駒打ち・捕獲・成り・王手・詰み）、ハプティック振動、対局の中断 / 続きから（中断中の対局があるときに「新規対局」を押すと、消す前に確認する）。
- **通信対戦** — タイトル画面の「通信対戦」から、同じ Wi-Fi につないだ 2 台で人対人の対局ができる。片方が「対局を作る」、もう片方が見つかった対局をタップして参加。相手の発見には UDP ブロードキャストと mDNS（Bonjour）を併用する。サーバーは使わず端末どうしが直接つながり、受け取った指し手はすべてルール層で合法性を確認する。通信が切れても 60 秒以内なら自動で再接続して続きから指せる。後手の側は盤面が反転し、自分の駒が手前に来る（「先手(AI) 対 後手(人)」でも同様）。終局後は双方が「再戦」を押すと、先後を入れ替えて次の対局が始まる。
- **画面切り替えのフェード** — 各画面の切り替えは短い暗転フェードでつなぐ。設定の「アニメーションを減らす」をオンにすると即時切り替えになる。
- **棋譜の保存と検討** — 対局が終わる（詰み・千日手・持将棋・入玉宣言・投了）と .kif を自動保存（Android では `Android/data/<pkg>/files/Documents/`、Linux 版ではドキュメントフォルダー、例：`~/ドキュメント`）。対局中でも「棋譜」パネルから途中保存できる。タイトル画面の「棋譜検討」の一覧には各棋譜の日時・先手と後手・結果と手数（例：詰み 先手の勝ち・42手）を表示。棋譜を開くと再生画面では `<<` `<` `>` `>>` の操作で局面を再現。「解析」ボタンで全手を AI が読み、各手の先手勝率と分類バッジ（◎好手 / △疑問手 / ×悪手）、疑問手以下なら推奨手まで表示。解析後は形勢グラフ（各手の先手勝率を棒で表示、疑問手に △、悪手に × の印）が現れ、タップでその手へ移動できる。
- **加藤先生の一言** — 対局が終わると、加藤先生がその対局でいちばん惜しかった一手と代わりの手を教えてくれる（例：「23手目の ☗４八銀 が惜しかったですね。☗３六歩 が良かったと思います。」）。「検討」ボタンでその手から棋譜検討を開ける。
- **詰将棋** — タイトル画面の「詰将棋」から、1手詰・3手詰・5手詰あわせて 160 問に挑戦できる。「今日の一問」、ヒント、やり直しつき。問題は AI 同士の対局から詰みのある局面を抽出した実戦詰めで、指した手は詰み探索エンジンが判定するため、手数内に詰ませる手順ならどれでも正解になる。
- **ランダムな背景** — タイトル画面は吉田先生と部員 5 人の絵から毎回ランダムに選ばれ、まれに加藤先生と吉田先生が廊下で談笑する特別な一枚が現れる。棋譜検討の一覧も同じ絵から選ばれ、どちらも直前に出た 2 枚は避けるので、アプリを開いているあいだは同じ絵が続かない。棋譜の再生画面の背景は、ラーメン店と図書室の 2 枚から選ばれる。
- **将棋盤の見た目** — 本榧風の木目テクスチャ、4% の伝統的な盤縁、五角形駒（駒木材ランダムサンプリング + ベベル + 影）、駒文字は「Fude Goshirae」筆書体。

## ステータス

1.0 リリース済み。Android arm64-v8a 向け APK に加え、1.1.1 からは
Linux デスクトップ（x86_64）向け AppImage も配布している。合法手判定
（王手・二歩・打ち歩詰め・千日手）と AI 対局は動作中。配布チャネル
一覧と各窓口の商品説明原稿は
[`docs/distribution.md`](./docs/distribution.md) に集約。ロードマップ
の詳細は [`ROADMAP.md`](./ROADMAP.md) を参照（フェーズ 9 の Linux 版まで完了）。

## クイックスタート

リポジトリをクローンしたうえで、Godot で開くか APK をビルドする。

### デスクトップ開発（Linux）

前提:

- **Godot 4.7.2（Linux x86_64, Standard 版）** —
  [godotengine.org/download/archive/4.7.2-stable](https://godotengine.org/download/archive/4.7.2-stable/)
  から zip を取得し、実体を `~/.local/bin/` に展開する。

  ```bash
  curl -L -o /tmp/godot.zip \
    https://github.com/godotengine/godot/releases/download/4.7.2-stable/Godot_v4.7.2-stable_linux.x86_64.zip
  unzip /tmp/godot.zip -d ~/.local/bin/
  chmod +x ~/.local/bin/Godot_v4.7.2-stable_linux.x86_64
  ```

  短い名前で呼び出したい場合はシンボリックリンクを張っておくと便利:

  ```bash
  ln -s ~/.local/bin/Godot_v4.7.2-stable_linux.x86_64 ~/.local/bin/godot
  ```

  これで `godot --editor --path .` のように起動できる
  （`~/.local/bin` が PATH に通っていることが前提）。
  [`tools/build_all.sh`](./tools/build_all.sh) には
  `GODOT=~/.local/bin/godot` のように環境変数で実体パスを渡せる。
  別の場所に置きたい場合（例: `~/bin/Godot_v4.7.2-stable_linux.x86_64`
  → `~/bin/godot`）も同じ要領。

- **Rust 1.99.1** — [rustup](https://rustup.rs/) で導入する。バージョンは
  `native/shogi_core/rust-toolchain.toml` で固定しているので、初回
  `cargo` 実行時に rustup が自動で取得する。

  ```bash
  curl --proto '=https' --tlsv1.2 -sSf https://sh.rustup.rs | sh
  source "$HOME/.cargo/env"
  ```

  Android クロスコンパイルには `cargo-ndk` も必要:

  ```bash
  cargo install cargo-ndk
  ```

```bash
# 1. ネイティブ GDExtension をビルド
cargo build --release --manifest-path native/shogi_core/Cargo.toml
# エディタを開いたまま上書きするとクラッシュするため、コピーしてから rename する
cp native/shogi_core/target/release/libshogi_core.so \
   native/bin/linux/x86_64/libshogi_core.so.tmp
mv -f native/bin/linux/x86_64/libshogi_core.so.tmp \
      native/bin/linux/x86_64/libshogi_core.so

# 2. プロジェクトを開く
~/.local/bin/Godot_v4.7.2-stable_linux.x86_64 --editor --path .
```

### テスト

```bash
# Rust: 単体テスト + エンコード一致 + perft
cargo test --manifest-path native/shogi_core/Cargo.toml

# GDScript: FFI 経由のルール検証フィクスチャ
~/.local/bin/Godot_v4.7.2-stable_linux.x86_64 \
  --headless -s res://scripts/tests/rules_tests.gd

# GDScript: 詰将棋の全問題を詰み探索エンジンで再検証
~/.local/bin/Godot_v4.7.2-stable_linux.x86_64 \
  --headless -s res://scripts/tests/tsume_tests.gd --path .

# GDScript: 通信対戦（ループバックでのホスト／ゲスト、再接続、発見）
~/.local/bin/Godot_v4.7.2-stable_linux.x86_64 \
  --headless -s res://scripts/tests/net_tests.gd --path .
```

ほかのテスト（キャラクター、保存と設定、定跡、スクロール、背景、対局画面）も
`scripts/tests/*_tests.gd` にあり、同じように実行する。一覧は
[`CLAUDE.md`](./CLAUDE.md) の「Commands」にある。

実機での通信対戦の確認には、ランダムに指すヘッドレスの対戦相手
`tools/lan_peer_bot.gd` を使う（`-- host` で対局を作り、`-- join` で
参加する）。PC のファイアウォールが有効な場合は、mDNS（UDP 5353）、UDP 47123、
TCP 47124〜47133 を開けておく。

思考エンジンと評価関数は ShogiDojo の写しなので、ここでは編集しない。
ShogiDojo 側で変更してコミットし、`./tools/sync_dojo_engine.sh` で取り込む。

### Android APK

初期セットアップは [`docs/android-build.md`](./docs/android-build.md) を
参照。設定済みであれば以下のコマンドで完結する。

```bash
~/.local/bin/Godot_v4.7.2-stable_linux.x86_64 \
  --headless --path . \
  --export-debug "Android arm64" build/seishingakuen-debug.apk
~/Android/Sdk/platform-tools/adb install -r build/seishingakuen-debug.apk
```

ローカルではビルドパイプライン全体（Rust デスクトップ + Android クロス
コンパイル + フォントサブセット + Godot エクスポート）をまとめて回す
[`tools/build_all.sh`](./tools/build_all.sh) も用意している。GitHub
Releases に上げる署名付きリリース APK は `--release` で生成できる。

## ビルド

通常はトップレベルのスクリプト一本でフルパイプラインが回る:

```bash
# デバッグ APK（既定）
./tools/build_all.sh

# 署名付きリリース APK（GitHub Releases 用）
./tools/build_all.sh --release

# Godot の実体パスが既定（~/.local/bin/...）と違う場合
GODOT=~/bin/godot ./tools/build_all.sh
```

スクリプトの内訳は次の 4 工程:

1. **Rust デスクトップ** — `cargo build --release` で
   `libshogi_core.so` を作り `native/bin/linux/x86_64/` に配置。
2. **Rust Android** — `cargo ndk` で `arm64-v8a` 向けにクロス
   コンパイルし `native/bin/android/` に出力。`cargo-ndk` と
   Android NDK 30.0（既定 `~/Android/Sdk/ndk/30.0.16248370`、
   `ANDROID_NDK_HOME` で上書き可）が必要。
3. **フォントサブセット** — `tools/build_font_subsets.py` で
   `scripts/`・`scenes/`・`.tres` 内の日本語文字を走査し、APK に同梱
   する subset OTF を再生成。UI 文字列を追加したら必ず通すこと
   （`--skip-fonts` で省略可だが、未収録文字は端末で豆腐になる）。
4. **Godot エクスポート** — `Android arm64` プリセットで APK
   （または `--aab` で AAB）を `build/seishingakuen-{debug,release}-v<version>.apk`
   として出力。
5. **Linux AppImage（`--linux` 指定時）** — glibc 2.31 の podman
   コンテナで可搬な x86_64 向け `.so` をビルドし、`Linux x86_64`
   プリセットでエクスポート、ヘッドレス起動確認のうえ
   `build/seishingakuen-v<version>-x86_64.AppImage` に梱包。詳細は [`docs/linux-build.md`](./docs/linux-build.md)。

主なフラグ:

| フラグ | 効果 |
|---|---|
| `--release` | 署名付きリリース APK を出力（`.android-release-pass` とキーストアが必要） |
| `--aab` | Play Store 用 AAB（実質未使用、配布は GitHub Releases サイドロードのみ） |
| `--test` | Rust ビルド後に `cargo test`（単体 + perft）を実行 |
| `--linux` | Linux デスクトップ版パイプライン（可搬 `.so` → エクスポート → AppImage）。Android の各フラグとは独立 |
| `--skip-desktop` / `--skip-android` / `--skip-fonts` / `--skip-apk` | 該当工程を飛ばす |

リリース署名は `export_presets.cfg` に書かず、以下の経路で渡している:

- キーストア本体: 既定 `~/.local/share/godot/keystores/seishingakuen-release.keystore`
  （`GODOT_ANDROID_KEYSTORE_RELEASE_PATH` で上書き）
- パスワード: リポジトリ直下の `.android-release-pass`（1 行、gitignore 済み）
- エイリアス: 既定 `seishingakuen`（`GODOT_ANDROID_KEYSTORE_RELEASE_USER` で上書き）

Android 初期セットアップ（NDK の入手、キーストア生成、`export_presets.cfg`
の編集）は [`docs/android-build.md`](./docs/android-build.md) を参照。

## ドキュメント

- [`CHANGELOG.md`](./CHANGELOG.md) — リリース毎の変更要約 (Keep a Changelog 形式)。各バージョンの全文は [`docs/release-notes/`](./docs/release-notes/) と [GitHub Releases](https://github.com/hiroshiyui/SeiShinGakuen_ShougiBu/releases) にある。
- [`ROADMAP.md`](./ROADMAP.md) — フェーズ別の開発計画、完了内容、残課題。
- [`docs/architecture.md`](./docs/architecture.md) — レイヤー構成と各部品の役割。
- [`docs/android-build.md`](./docs/android-build.md) — Android ビルド手順。
- [`docs/linux-build.md`](./docs/linux-build.md) — Linux AppImage のビルド手順と落とし穴。
- [`docs/usi-engine.md`](./docs/usi-engine.md) — PC の将棋ソフトからこの AI と対局するための USI エンジン（開発用、アプリには含まれない）。
- [`docs/distribution.md`](./docs/distribution.md) — 配布チャネル一覧と itch.io 用商品説明原稿。
- [`docs/android-gotchas.md`](./docs/android-gotchas.md) — Android 固有の落とし穴。症状 → 原因 → 対処。
- [`docs/adr/`](./docs/adr/) — アーキテクチャ意思決定記録（ADR）。
- [`CLAUDE.md`](./CLAUDE.md) — AI ペアプログラマと新規コントリビューター向けのオリエンテーション。

## ライセンスとクレジット

本プロジェクトのコードは **GNU General Public License v3.0 以降 (GPL-3.0-or-later)** で配布する。詳細は同梱の [`LICENSE`](./LICENSE) を参照。選択の経緯は [`docs/adr/0010-gpl-3-or-later.md`](./docs/adr/0010-gpl-3-or-later.md) にまとめてある。

同梱の第三者リソースはそれぞれ独自のライセンスに従う:

- [`assets/fonts/fude-goshirae/`](./assets/fonts/fude-goshirae/) — 筆ごしらえ、駒文字専用。SIL OFL 1.1。
- [`assets/fonts/noto-serif-jp/`](./assets/fonts/noto-serif-jp/) — Noto Serif JP、UI 本文。SIL OFL 1.1。
- [`assets/fonts/m-plus-2/`](./assets/fonts/m-plus-2/) — M PLUS 2 Regular、UI ラベル / バージョン表示。SIL OFL 1.1。
- [`assets/fonts/mochiy-pop-one/`](./assets/fonts/mochiy-pop-one/) — Mochiy Pop One、タイトル / 見出し / 対戦相手名の表示用。SIL OFL 1.1。

効果音（[`assets/sounds/`](./assets/sounds/)）は、すべて本プロジェクトで作ったもの（GPL-3.0-or-later）:

- ボタン・駒を指す・駒を取る音は、[`tools/gen_sounds.py`](./tools/gen_sounds.py) で計算して合成した。録音は使っていない。
- 成り・王手・詰みの音は、自作の MIDI（[`tools/gen_midi_sounds.py`](./tools/gen_midi_sounds.py)）を TiMidity++ で演奏した。
  楽器の音色には、サウンドフォント FluidR3 GM（Frank Wen 氏、[MIT License](./assets/sounds/LICENSE-FluidR3.txt)）を使っている。

音楽（[`assets/music/`](./assets/music/)）も自作（GPL-3.0-or-later）。楽譜は [`tools/gen_music.py`](./tools/gen_music.py) にあり、
成り・王手・詰みの音と同じ TiMidity++ と FluidR3 GM で演奏した。ゲームで流れる Ogg Vorbis（`.ogg`）のほかに、
楽譜として MIDI（`.mid`、APK には含まれない）も置いてある。

AI の評価関数 `models/nnue_kp256.nnue`（K-P 型 NNUE、約 0.9 MB）と思考エンジン `native/dojo_engine/` は、姉妹プロジェクト
[ShogiDojo](https://github.com/hiroshiyui/ShogiDojo/)（GPL-3.0-or-later）から写したもので、本リポジトリと同じ
GPL-3.0-or-later で配布する。探索は [やねうら王](https://github.com/yaneurao/YaneuraOu)（やねうらお 氏ほか、GPLv3）に、
やねうら王の探索は [Stockfish](https://github.com/official-stockfish/Stockfish)（GPLv3）にならっている。学習データは nodchip 氏の
[shogi_suisho5_depth9](https://huggingface.co/datasets/nodchip/shogi_suisho5_depth9)（MIT）で、局面の評価値は 水匠5（たややん 氏）による。
出典の詳細は [NOTICE.md](./native/dojo_engine/NOTICE.md) と [`models/README.md`](./models/README.md) を参照。
エンジンの改良と再学習は ShogiDojo で行い、`./tools/sync_dojo_engine.sh` で取り込む。
