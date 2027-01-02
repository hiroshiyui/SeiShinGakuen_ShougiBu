# Changelog

All notable changes to this project. Format follows
[Keep a Changelog](https://keepachangelog.com); per-release prose
(highlights in Japanese, full bullet list) lives under
[`docs/release-notes/`](./docs/release-notes/) and on
[GitHub Releases](https://github.com/hiroshiyui/SeiShinGakuen_ShougiBu/releases).

## [Unreleased]

## [1.5.0] — 2027-01-02

### Added
- タイトル画面にテーマ曲「Welcome to the Shogi Club」がついた。笛と琴と
  ギターの、のんびりした自作の曲。始まりと終わりは、ゆっくりフェードする。
  対局相手を選ぶ画面でも、そのまま流れ続ける。
- 設定画面にも自作の曲「Prepare Myself」がついた。カリンバと
  クラリネットの、ゆっくりした静かな曲。
- 対局画面にも自作の曲「Let's Play the Game」がついた。尺八と琴の、
  古風でとても静かな曲。考えるじゃまにならないよう、音を少なくした。
- 詰将棋の画面にも自作の曲「Searching for an Answer」がついた。琴が
  問いかけ、尺八が遠くから応える、静かな曲。
- 棋譜検討の画面にも自作の曲「Looking Back」がついた。タイトル曲の
  メロディーを逆さに演奏した、静かな曲。
- クレジット画面に、ピアノとバイオリンの明るい曲「Hello, and Thank
  You!」がついた。途中で、ほかの画面の曲が順番に顔を出す。
- 対局が終わると、曲が静かに消えて、短いジングル「The Game Is Over」が
  一度だけ鳴る。
- 設定に「音楽」のスイッチと音量のスライダーを追加。効果音とは別に、
  曲だけの音量を変えたり、消したりできる。はじめの音量は 50%。
- 通信対戦では、おたがいのじゃまにならないよう、待ち合わせの画面でも
  対局中も曲を流さない。効果音は鳴る。

### Changed
- クレジット画面の見出しの帯を、下の本文と同じ角丸にした。
- クレジットに、音楽・効果音と、楽器の音色に使ったサウンドフォント
  FluidR3 GM を載せた。
- クレジットの文字を大きくして、読みやすくした。薄かった著作権表示も
  はっきり見える色にした。

[Full release notes](./docs/release-notes/1.5.0.md) ·
[GitHub Release](https://github.com/hiroshiyui/SeiShinGakuen_ShougiBu/releases/tag/1.5.0)

## [1.4.0] — 2027-01-02

### Added
- 動かせる手のない自分の駒や、打てる場所のない持ち駒をタップすると、
  赤く光って短く振動する。これまでは何も起こらなかった。詰将棋も同じ。
- 王手がかかると、盤の赤いマスに加えて、状態表示にも「王手！」と出る。
- 対戦相手の選択、タイトル画面の「対戦相手」、持ち駒を、TalkBack などの
  読み上げに対応させた。

### Changed
- タイトル画面と棋譜検討の一覧の背景は、直前に出た 2 枚を避けて選ばれる。
  アプリを開いているあいだは、同じ絵が続けて出ない。
- 色だけに頼らない表示にした。最後の一手、選んだ持ち駒、詰将棋で選んだ
  手数に枠がつき、形勢グラフの印は疑問手が △、悪手が × になった。
- 文字を読みやすくした。写真に重なる文字に縁取りをつけ、持ち駒の枚数を
  大きくした。「棋譜閲覧中」と「閉じる」のボタンも大きくした。
- 「アニメーションを減らす」がオンのときは、ダイアログの背景のぼかしも
  すぐに切り替わる。
- 効果音をすべて自作のものに入れ替えた。駒を指す・取る音は、盤に打つ
  木の音になった。成りは琴、王手は拍子木と三味線、詰みは拍子木と琴と
  太鼓で鳴る。借りていた第三者の効果音は、もう同梱していない。

### Fixed
- 対局中に棋譜で前の局面を見ているとき、最後の一手の印が、その局面の
  一手ではなく、対局の最新の一手に付いていた問題を修正。
- 対局が終わったあと、状態表示に手番が残っていた問題を修正。結果
  （「詰み 先手の勝ち」など）を表示する。

[Full release notes](./docs/release-notes/1.4.0.md) ·
[GitHub Release](https://github.com/hiroshiyui/SeiShinGakuen_ShougiBu/releases/tag/1.4.0)

## [1.3.2] — 2027-01-01

### Fixed
- 棋譜検討の一覧が、スクロールバーでしか動かなかった問題を修正。
  一覧のどこをスワイプしてもスクロールする。対局中の棋譜の一覧、
  アバターの選択、クレジットの画面も同じように直した。

[Full release notes](./docs/release-notes/1.3.2.md) ·
[GitHub Release](https://github.com/hiroshiyui/SeiShinGakuen_ShougiBu/releases/tag/1.3.2)

## [1.3.1] — 2027-01-01

### Added
- AI が考えているあいだ、相手のアバターの枠が、潮の満ち引きのように
  ゆっくり明るくなったり暗くなったりし、まわりに波紋が広がる。
  「アニメーションを減らす」がオンのときは、動かない枠になる。
- 加藤先生が候補手を考えているあいだも、ボタンの上に考え中の先生の丸い
  顔が現れ、同じ枠と波紋がつく。これまでの雲形の吹き出しはなくなった。
  対局終了の画面でひと言を検討しているあいだも同じ。

### Changed
- アプリをさらに小さくした（APK は約 53 MB から約 43 MB に、Linux 版は
  約 48 MB から約 38 MB に）。見た目は変わらない。

[Full release notes](./docs/release-notes/1.3.1.md) ·
[GitHub Release](https://github.com/hiroshiyui/SeiShinGakuen_ShougiBu/releases/tag/1.3.1)

## [1.3.0] — 2027-01-01

### Changed
- AI を入れ替え。Bonanza v3 のネットワークと MCTS の代わりに、
  姉妹プロジェクト ShogiDojo の思考エンジン（やねうら王にならった
  αβ 探索）と K-P 型の NNUE 評価関数を使う。端末内だけで動くのは
  これまでと同じ。
- Lv 1〜7 の考える時間は短くなった。強さも調整し直し、Lv 7 の
  吉田先生はアマチュア六段くらい。となり合うレベルの差は、
  どこもほぼ同じ（上のレベルが約 83 % 勝つ）。
- Lv 8 の加藤先生は、考慮時間のかぎり読むので、これまでより
  ずっと強くなった。序盤は定跡の中から手をランダムに選ぶので、
  いつも同じ出だしになるとは限らない。
- 「加藤先生！教えてください！」の候補手は、対戦相手のレベルに
  関係なく、いつも同じ深さで読む。
- 形勢が悪くなった Lv 1〜7 の相手は、指す前に 3〜5 秒ほど考え込む。
  読む時間が短くなっても、苦しんでいることが分かる。
- 棋譜の解析は、最善手と実際の手を同じ深さで読み比べる。
- アプリが小さくなった（APK は約 88 MB から約 53 MB に）。初回起動時の
  モデルの展開もなくなった。

### Fixed
- 定跡に入っていた悪い手（☗7六歩 ☖3四歩 のあとの ☗6八銀 で角を
  取られるなど）を取り除いた。

[Full release notes](./docs/release-notes/1.3.0.md) ·
[GitHub Release](https://github.com/hiroshiyui/SeiShinGakuen_ShougiBu/releases/tag/1.3.0)

## [1.2.2] — 2026-12-30

### Changed
- 終局後の加藤先生のひと言を待つ間、先生の顔と動く「検討中」を表示する。
  2 つのコアで検討するので、ひと言も早く出る。
- 形勢が悪くなった（勝率 38 % 以下の）相手は、サイコロを振る代わりに、
  続く 5 手を必ず 3 倍の時間をかけて深く読む。5 手のあとも形勢が悪ければ、
  さらに続ける。「AI の深読み」がオフのときは変わらない。

[Full release notes](./docs/release-notes/1.2.2.md) ·
[GitHub Release](https://github.com/hiroshiyui/SeiShinGakuen_ShougiBu/releases/tag/1.2.2)

## [1.2.1] — 2026-12-30

### Changed
- AI の読みを改善。まだ読んでいない手を、今の局面より少し悪いと仮定する
  ようにした（FPU）。有力な手をより深く読むので、同じ読みの量でも
  どの相手も強くなる。モデルは Bonanza v3 のまま。

[Full release notes](./docs/release-notes/1.2.1.md) ·
[GitHub Release](https://github.com/hiroshiyui/SeiShinGakuen_ShougiBu/releases/tag/1.2.1)

## [1.2.0] — 2026-12-28

### Added
- 設定に「AI の考慮時間」を追加（はやい／標準／じっくり／長考）。
  「性能を測る」を押すと約 10 秒で端末の速さを調べ、合う時間をすすめる。
  Lv 8 は、長く考えるほど、また端末が速いほど深く読む。
  Lv 8 の相手を初めて選んだときにも計測をすすめる。
  Lv 1〜7 の読みの量の上限は、この設定では変わらない。
- 設定に「AI の深読み」を追加（初期値はオン）。オフにすると、どの相手も
  1 つのコアだけで、追加の読みなしで考える。少し弱くなるが電池を節約できる。
- 形勢が悪い（勝率 38 % 以下の）相手は、一手ごとにサイコロを振り、4 以上なら
  2 倍の時間をかけて深く読む。「AI の深読み」がオフのときは振らない。

### Changed
- すべての相手が、前の手で読んだ内容を次の手に引き継ぐようにした。
  さらに端末の高速コアの数に合わせて並列に読み、そのぶん Lv 1〜7 は
  約 1.4 倍、Lv 8 は時間いっぱいまで深く読む。待ち時間はほぼ変わらない。
- AI モデルを Bonanza v3（15 ブロック × 192 フィルタ、約 20 MB）に更新。
  1 手読むのにかかる時間が v2 の約 3.2 倍になるため、Lv 4〜7 の読みの量と、
  ときどき出る鋭い一手の読みの量を減らした。
- AI の考慮時間にレベルごとの上限（Lv 1 の 3 秒から Lv 8 の 10 秒まで）を
  設けた。先生のお薦めにも適用する。遅い端末でも待ち時間が延びすぎない。
- 先生のお薦めの読みの量は、Lv 8 との対局でも 128 回までにした。
- 棋譜の解析を Bonanza v3 に合わせて調整。1 手あたりの読みの量を減らし、
  時間の上限（3 秒）を設けた。評価の精度は以前と同じくらい。

### Fixed
- 相手や先生が考えている間に投了したりタイトルに戻ったりすると、考え終わる
  まで画面が固まる問題を修正。棋譜の解析や終局後の検討の途中で離れるときも
  すぐに止まる。
- 棋譜の一覧で、相手の名前が長いと右端の「削除」が画面からはみ出す問題を修正。
- 待ったをしたとき、相手の形勢判断も取り消した手の前に戻るように。
- 通信対戦：受信をやめた相手や不正なデータを送る相手のせいで、画面が
  固まったり対局の一覧が更新されなくなったりする問題を修正。
- 通信対戦：接続が切れて終わった対局で「再戦」が選べてしまう問題、
  終局後に「検討」を開くと相手が再戦の返事を待ち続ける問題、成りの確認中に
  相手が投了すると終局後に手が進む問題、対局画面へ移る間に届いた指し手が
  失われる問題を修正。
- 設定・中断中の対局・棋譜の保存を安全に。保存の途中でアプリが終了したり
  空き容量が足りなくなったりしても、元のファイルが壊れない。
- 詰将棋：判定とヒントの計算中に画面が止まらないように。

### Security
- 依存ライブラリ serde_json を 1.0.157 に更新（RUSTSEC-2026-0649 /
  0650 / 0659）。

### Tools
- 開発用の USI エンジン `seishin_usi`（`native/usi_engine`）を追加。
  PC の将棋ソフトからこのアプリの AI と対局できる。アプリには含まれない。
- PC から USI の指し手で実機と対局する評価用ツール `tools/usi_match.py` と、
  デバッグビルド専用の接続口を追加。リリースビルドでは動作しない。

### Docs
- AI の説明を「AlphaZero 系」から「Bonanza 方式」に改めた。同梱モデルは
  棋譜からの教師あり学習によるもの。

[Full release notes](./docs/release-notes/1.2.0.md) ·
[GitHub Release](https://github.com/hiroshiyui/SeiShinGakuen_ShougiBu/releases/tag/1.2.0)

## [1.1.4] — 2026-11-16

### Changed
- 先生モードで盤が縮む・戻るときのちらつきを解消。盤全体をひとつの絵として
  拡大縮小するので、駒の文字やマス目が小刻みに揺れない。
- 「閉じる」でお薦めの手を閉じると、表示が消えるのと同時に盤が元の大きさへ
  戻り、盤の下の段もなめらかに下がる（以前は段が一度に跳んでから盤が
  戻っていた）。
- 加藤先生が考えている間、先生のアイコンの上に雲形の吹き出し
  「先生が考え中...」を表示。点が 1 つ → 2 つ → 3 つと繰り返す。
  「動きを減らす」設定では点は動かない。

### Docs
- README に効果音の出典とライセンス（freedesktop.org sound theme、
  sound-icons）を明記。

[Full release notes](./docs/release-notes/1.1.4.md) ·
[GitHub Release](https://github.com/hiroshiyui/SeiShinGakuen_ShougiBu/releases/tag/1.1.4)

## [1.1.3] — 2026-11-14

### Changed
- 棋譜検討の解析中、「解析中… n / m」の文字がゆっくり明滅し、処理が
  進んでいることが分かるように。「動きを減らす」設定では明滅しない。
- 対局中の状態表示の先頭に、直前の手（例：「☖3四歩」）を表示。直前の
  手のマス目の色も濃くし、AI の指し手を見落としにくく。
- 確認ダイアログ（終了・投了・削除など）を見直し。題名を枠の中に収め、
  ボタンを押しやすい大きさに。取り消せない操作では「いいえ」を最初に
  選んだ状態で開く。
- 対局モードなどの選択リストをゲームの配色に合わせ、各項目を押しやすい
  高さに。
- 設定の効果音・アニメーションを減らすのスイッチを大きくし、「オン」
  「オフ」を文字でも表示。
- 持ち駒の枚数を、駒の右上の小さな丸い印で表示（駒の文字に重ならない）。

### Fixed
- 新しい対局で最初に「加藤先生！教えてください！」を押したとき、盤が
  縮まず、お薦めの手の表示で画面下のボタンが押し出されていた問題を修正
  （Pixel 8a など縦長の端末）。
- 詰将棋と棋譜検討でも、カメラの切り欠きやジェスチャーバーの分を
  差し引いて盤の大きさを決めるように。縦の短い端末で、画面下のボタンが
  はみ出さない。
- 棋譜検討の「解析中」の文字が、緑色ではなく白で表示されていた問題を
  修正。
- 「続きから」がある状態で「新規対局」を押すと、中断中の対局が確認なしに
  消えていた問題を修正。消える前に確認するように。
- 選択リストを開いたまま戻る操作をすると、リストが閉じるだけでなく
  終了の確認まで開いていた問題を修正。
- 棋譜の一覧で、いま表示している手の行が他の行と見分けにくかった問題を
  修正。

[Full release notes](./docs/release-notes/1.1.3.md) ·
[GitHub Release](https://github.com/hiroshiyui/SeiShinGakuen_ShougiBu/releases/tag/1.1.3)

## [1.1.2] — 2026-11-14

### Added
- あなたのアバター。16 人の生徒（女子 8 人・男子 8 人）から自分の姿を
  選べる。初回起動時に一度だけ選択画面が開き（「あとで」で後回しに
  できる）、設定からいつでも変更できる。
- 対局中は盤の下に自分の肖像と名前が並び、対戦相手と同じく 6 種類の
  表情で反応する。AI 戦では相手の表情と対になり、通信対戦では王手や
  飛車・角を取った瞬間に双方の表情が変わる。
- 自分のアバターも吹き出しでひと言を話す（男女それぞれの言葉づかい）。
  ひと言は自分の端末にだけ表示し、通信対戦の相手には送らない。
- 通信対戦の相手の画面にも、あなたのアバターが表示される。

### Changed
- 対戦相手の肖像と名前を、相手の持ち駒の下・盤の上に移動。
- 通信対戦のロビーの説明文を大きく（26 px）し、詰将棋の手数ボタンを
  押しやすい高さ（72 px）に。
- Linux 版のウィンドウ幅を 540 から 432 に。

[Full release notes](./docs/release-notes/1.1.2.md) ·
[GitHub Release](https://github.com/hiroshiyui/SeiShinGakuen_ShougiBu/releases/tag/1.1.2)

## [1.1.1] — 2026-11-13

### Added
- Linux デスクトップ版（x86_64 の AppImage）を GitHub Releases で配布
  開始。`chmod +x` して実行するだけで、インストール不要。glibc 2.31
  以降（Ubuntu 20.04 / Debian 11 以降）で動作する。

### Changed
- タイトル画面の吉田先生の背景を描き直し。部員たちと同じように机の
  一歩うしろに立ち、上半身がよく見えるように。真珠のネックレスや
  ブラウスのボタンなど、服装の細部も整えた。

[Full release notes](./docs/release-notes/1.1.1.md) ·
[GitHub Release](https://github.com/hiroshiyui/SeiShinGakuen_ShougiBu/releases/tag/1.1.1)

## [1.1.0] — 2026-11-11

### Added
- 通信対戦：同じ Wi-Fi につながった 2 台の端末で、人と人とが対局できるように。
  サーバーは使わず、端末どうしが直接つながる。対局モードの「通信対戦」から
  対局を作るか、見つかった対局に参加する。
- 相手の発見は UDP ブロードキャストと mDNS（Bonjour）の両方で行う。
- 後手の端末では盤を 180° 回して、自分の駒が手前に来るように表示。
- 通信対戦の再戦。先後を入れ替えて次の対局を始める。
- 通信が途切れても 60 秒以内なら自動で再接続し、対局を続けられる。
- 通信対戦のため、INTERNET と CHANGE_WIFI_MULTICAST_STATE の権限を使用。
  通信は同じ LAN の中だけで、インターネットには接続しない。

### Changed
- メインメニューのパネルを画面下部に移し、「新規対局」を先頭に。
- 対戦相手ボタンの名前の横に、相手の丸い肖像を表示。
- AI が千日手を読みに入れるように。連続王手の千日手で反則負けになる
  手順を繰り返さない。
- 棋譜検討で、千日手になる手を引き分け（連続王手なら負け）として評価。

### Fixed
- 改ざんされた保存データや棋譜から、不正な局面が作られないように。
- 通信対戦を終えると、中断していた AI との対局（続きから）が消えてしまう
  問題を修正。
- AI の思考中に画面を閉じたときの不具合と、タイトルへ戻る途中に AI の手が
  指されて保存される問題を修正。
- 画面上下の安全領域の余白が大きすぎた問題を修正。
- 読み込めない棋譜を開くと、棋譜検討の「戻る」が効かなくなる問題を修正。
- 「切れ負け」で終わる棋譜を読み込めるように。
- 一手戻しの直後などに、駒のアニメーションが盤面と食い違う問題を修正。

[Full release notes](./docs/release-notes/1.1.0.md) ·
[GitHub Release](https://github.com/hiroshiyui/SeiShinGakuen_ShougiBu/releases/tag/1.1.0)

## [1.0.15] — 2026-11-11

### Added
- 対局中、8 人の対戦相手が吹き出しでひと言話すように。対局開始・王手を
  かけたとき・飛車や角を取られたときに肖像の下に表示され、終局時の
  ひと言は対局終了ダイアログに表示。
- 対戦相手選択の画面に、その相手とのあなたの戦績（勝敗数）を表示。

### Changed
- 「王手！」の表示をやめ、王手をかけられた玉のマスを半透明の赤で示すように。
- 棋譜検討の解析をバックグラウンドで実行し、解析中も画面が固まらないように。
- AI の思考中は棋譜ボタンを無効に。
- 書き出す KIF に UTF-8 の宣言を追加。
- タイトル背景の高橋ゆり子のアイシャドウを薄く修正。

### Fixed
- AI が先手のとき、再戦で AI が指さず対局が止まる問題を修正。
- 弱いキャラクターが読んでいない手を指していた問題を修正。そのぶん
  Lv 1〜3 は以前より手ごわくなった。
- 棋譜検討で、AI が読まなかった手の評価が正しくなかった問題を修正。
- 続きからの対局で、開始局面の千日手を早く判定していた問題を修正。
- AI の入玉宣言を自分の手番のときだけに修正。
- 終局後に投了すると誤った棋譜や敗戦が記録されることがある問題を修正。
- 読み込めない棋譜や破損した設定・保存データの扱いを改善。

[Full release notes](./docs/release-notes/1.0.15.md) ·
[GitHub Release](https://github.com/hiroshiyui/SeiShinGakuen_ShougiBu/releases/tag/1.0.15)

## [1.0.14] — 2026-11-11

### Added
- タイトル画面の背景を毎回ランダムに。吉田先生と部員 5 人（明・アリス・
  すず・ゆり子・テリー）がそれぞれの性格に合ったポーズで登場し、まれに
  加藤先生と吉田先生が廊下で談笑する特別な一枚が現れる。棋譜検討の一覧も
  同じ背景から選ばれる。
- 棋譜検討の再生画面の背景を、ラーメン店と図書室の 2 枚からランダムに
  選ぶように。

### Changed
- タイトル・対局・棋譜検討・詰将棋の背景に描かれた将棋盤を、机に対して
  自然な大きさに縮小。
- ランダム背景は表示する 1 枚だけを読み込むようにし、タイトル画面の
  メモリ使用量を抑えた。

### Fixed
- 駒や盤の描画が乱数の種を毎回リセットしていたため、背景の抽選や AI の
  「気分」の抽選、思考時間のゆらぎが実質的に固定されていた問題を修正。

[Full release notes](./docs/release-notes/1.0.14.md) ·
[GitHub Release](https://github.com/hiroshiyui/SeiShinGakuen_ShougiBu/releases/tag/1.0.14)

## [1.0.13] — 2026-11-10

### Added
- 対戦相手の肖像が対局の流れで表情を変えるように。思考中・優勢・
  劣勢・勝ち・負けの 5 種類を 8 人全員に追加。王手をかけたり飛車・角を
  取ったりすると相手が一瞬たじろぎ、終局時の表情は対局終了
  ダイアログにも表示。
- 詰将棋。タイトル画面の「詰将棋」から 1手詰・3手詰・5手詰あわせて
  160 問に挑戦できる。「今日の一問」、ヒント、やり直しつき。指した
  手は詰み探索エンジンが判定し、手数内に詰む手順ならどれでも正解。
- 加藤先生の一言。対局が終わると、いちばん惜しかった一手と代わりの
  手を対局終了ダイアログで教えてくれる。「検討」ボタンでその手から
  棋譜検討を開ける。
- 棋譜検討に形勢グラフ。解析後、各手の先手勝率を棒グラフで表示し、
  疑問手・悪手に印をつける。タップでその手へ移動。

### Changed
- 盤面上部の対戦相手の肖像を 64px から 96px に拡大。
- 肖像・背景・木目テクスチャを非可逆 WebP で取り込むように変更。
  肖像を 40 枚追加したうえで、APK は前バージョンより小さくなった。

[Full release notes](./docs/release-notes/1.0.13.md) ·
[GitHub Release](https://github.com/hiroshiyui/SeiShinGakuen_ShougiBu/releases/tag/1.0.13)

## [1.0.12] — 2026-10-29

### Added
- 対局が終わると棋譜 (.kif) を自動保存。詰み・千日手・持将棋・入玉宣言・
  投了のいずれでも保存され、終了ダイアログにファイル名を表示。
- 「棋譜検討」の一覧に日時・先手と後手・結果と手数を表示
  (例: 詰み 先手の勝ち・79手)。
- 画面切り替えに短い暗転フェード。「アニメーションを減らす」で即時
  切り替え。

### Changed
- AI の強さをキャラクターごとの設定で制御し、弱いキャラクターほど
  一手ごとに「気分」を抽選。普段はゆるく指しつつ、たまに鋭い一手を
  返すように。Lv 1〜2 の最低探索量を引き上げ、ほぼランダムだった
  指し手を初心者らしい指し手に。
- 保存される棋譜の末尾が常に「中断」だった問題を修正し、終局理由
  (詰み / 投了 / 千日手 / 持将棋 / 入玉勝ち) と「結果：」行を記録。

[Full release notes](./docs/release-notes/1.0.12.md) ·
[GitHub Release](https://github.com/hiroshiyui/SeiShinGakuen_ShougiBu/releases/tag/1.0.12)

## [1.0.11] — 2026-10-26

### Fixed
- 対局中の「棋譜」ダイアログの「保存 / 閉じる」ボタンがジェスチャー
  領域に重なっていた問題。他の画面と同じ安全領域の余白を適用。

[Full release notes](./docs/release-notes/1.0.11.md) ·
[GitHub Release](https://github.com/hiroshiyui/SeiShinGakuen_ShougiBu/releases/tag/1.0.11)

## [1.0.10] — 2026-10-26

### Changed
- タイトル・各画面の見出し・対戦相手名・「王手！」を丸みのある
  ポップ体 Mochiy Pop One (SIL OFL 1.1) で表示。見出しには黒の
  縁取りを追加。本文やボタンの書体は従来どおり。

### Fixed
- 画面下端にナビゲーションバー相当の余白を確保。没入モードでは
  OS がジェスチャー領域を安全領域として報告しないため、ボタンや
  手番表示が下端に寄りすぎていた。

[Full release notes](./docs/release-notes/1.0.10.md) ·
[GitHub Release](https://github.com/hiroshiyui/SeiShinGakuen_ShougiBu/releases/tag/1.0.10)

## [1.0.9] — 2026-10-24

### Added
- 「アニメーションを減らす」設定。盤の拡大縮小・駒のスライド・
  候補手パネルのフェードを即時にする。
- 盤の各マスとボタンに読み上げ名を付与 (スクリーンリーダー対応の
  第一歩)。

### Changed
- 全画面のボタン・トグル・一覧行を 72 px 以上に、棋譜一覧や候補手の
  文字を 24 px に拡大。盤面の大きさは据え置き。
- 選択中の駒は金色の枠、移動可能なマスは緑の点で表示し、色だけに
  頼らない合図に。無効なタップには赤いフラッシュと短い振動。
- 「王手！」「思考中…」を盤の直上に配置し、太字 + 縁取りで表示。

### Fixed
- 着手時の振動が VIBRATE 権限不足で黙って失敗していた問題。
- 「王手！」がパンチホールカメラに隠れる問題 (Pixel 8a など)。

[Full release notes](./docs/release-notes/1.0.9.md) ·
[GitHub Release](https://github.com/hiroshiyui/SeiShinGakuen_ShougiBu/releases/tag/1.0.9)

## [1.0.8] — 2026-10-23

### Changed
- AI モデルを Bonanza v2 (10 ブロック × 128 フィルタ、約 12 MB) に
  刷新。旧モデルとの直接対局で 208 勝 0 敗。推論コスト増に合わせ
  各 Lv の探索回数 (playouts) を 8〜256 に調整し直した。

### Fixed
- 1.0.6 / 1.0.7 で AI の初手が「考え中」のまま進まなくなっていた
  不具合。godot-rust 0.5 が別スレッドからの呼び出しを致命的エラーに
  するようになったため、`experimental-threads` を有効化して解消。
- アプリ更新で新しいモデルが同梱されても、初回起動時に展開した古い
  コピーを使い続けてしまう問題。サイズ不一致なら再展開する。

[Full release notes](./docs/release-notes/1.0.8.md) ·
[GitHub Release](https://github.com/hiroshiyui/SeiShinGakuen_ShougiBu/releases/tag/1.0.8)

## [1.0.7] — 2026-10-19

### Added
- 確認ダイアログ (成り・投了・対局終了・入玉宣言・アプリ終了・
  棋譜削除) と棋譜一覧の表示中、背景をぼかして暗くするように。

### Fixed
- Android 12 以降の起動画面でアイコンの背景が抜け、アリスと
  テリーだけが浮いて見えていた問題。アダプティブアイコンの前景に
  背景を合成して解消。

[Full release notes](./docs/release-notes/1.0.7.md) ·
[GitHub Release](https://github.com/hiroshiyui/SeiShinGakuen_ShougiBu/releases/tag/1.0.7)

## [1.0.6] — 2026-10-19

### Changed
- アプリアイコンを刷新。将棋部の中村アリスとテリー・クラークを
  教室の将棋盤の前に配置したデザインに変更。Android アダプティブ
  アイコンを前景 (`icon_launcher_432.png`、透過) と背景
  (`icon_launcher_bg_432.png`) の 2 レイヤーに分離し、マスク形状に
  関わらず二人の顔がセーフゾーン内に収まるようにした。
- ビルドツールチェーンと依存関係を更新: Godot 4.7.2、Android NDK
  30.0、Rust 1.99.1、godot-rust 0.5.5、tract-onnx 0.23、rand 0.10。
  GDExtension の `compatibility_minimum` は 4.6 に引き上げ
  (godot-rust 0.5 が 4.6 の GDExtension API を対象とするため)。

[Full release notes](./docs/release-notes/1.0.6.md) ·
[GitHub Release](https://github.com/hiroshiyui/SeiShinGakuen_ShougiBu/releases/tag/1.0.6)

## [1.0.5] — 2026-05-12

### Fixed
- 対局画面で成り選択ダイアログや棋譜ダイアログを Android のバック
  ジェスチャで閉じた際、ダイアログを隠すだけでキャンセル側の後処理が
  走っていなかった問題。1.0.4 で `_handle_back()` がポップアップを
  明示的に閉じるようになったが、`hide()` だけでは `canceled` 相当の
  ハンドラが呼ばれず、成り選択の保留状態などが残っていた。成り選択は
  `_on_promo_canceled()`、棋譜ダイアログは `_on_history_closed()` を
  呼ぶようにし、バックで閉じた場合も OK ではなくキャンセルとして
  扱うよう統一。

### Added
- プライバシーポリシー (日英併記、
  [`docs/privacy-policy.md`](./docs/privacy-policy.md))。本作は
  ネットワーク権限を持たず、広告・トラッキング・アナリティクス・
  外部 SDK を一切含まないことを明記。

[GitHub Release](https://github.com/hiroshiyui/SeiShinGakuen_ShougiBu/releases/tag/1.0.5)

## [1.0.4] — 2026-04-29

### Fixed
- 対局画面・棋譜画面・設定画面などからの Android バックジェスチャ
  (ハードキー / スワイプ) が、リリース APK では稀にアプリを直接終了
  させていた問題。1.0.3 で `Settings.gd` が `WM_GO_BACK_REQUEST` を
  `InputEventKey(KEY_ESCAPE)` に合成して各画面の `_unhandled_input`
  に届けていたが、リリースビルドではこの合成イベント (押下/離上ペア)
  が稀に取りこぼされ、OS デフォルトの「アプリ終了」にフォールバック
  していた。各画面 (`MainMenu` / `GameController` / `KifuLibrary` /
  `KifuReviewer` / `SettingsScreen` / `CharacterPicker` / `Credits`)
  に直接 `_notification(NOTIFICATION_WM_GO_BACK_REQUEST)` を実装し、
  入力合成を介さない経路に切り替え。デバッグ・リリースともに同じ
  挙動になる。フレームガードでデスクトップ Esc との二重発火を防止。
  各ハンドラはトップにあるポップアップを先に閉じてから画面遷移
  に進むため、合成 Esc が暗黙に提供していたダイアログ自動クローズ
  を再現する。

### Changed
- 対局終了ダイアログ (`GameOverDialog`) に「閉じる」ボタンを追加。
  従来は「再戦」しか選択肢がなく、再戦せずに終局画面を眺めたい
  プレイヤーが詰まってしまっていた。タイトルバー右上の × アイコン
  はテーマで非表示化済みなので、明示的なボタンで離脱経路を確保。
- ダイアログの × クローズアイコンをテーマで非表示。Godot 4 の埋込み
  ウィンドウは `close_h_offset` / `close_v_offset` で見た目の位置は
  動かせるが当たり判定はデフォルト位置のまま残るため、大きいアイコン
  に差し替えても結局タップしづらい。1×1 透明テクスチャに置換し、
  オフセットも画面外に押し出す。代わりに各ダイアログは OK / キャンセル
  ボタンと Android バックで確実に閉じる。

[Full release notes](./docs/release-notes/1.0.4.md) ·
[GitHub Release](https://github.com/hiroshiyui/SeiShinGakuen_ShougiBu/releases/tag/1.0.4)

## [1.0.3] — 2026-04-29

### Fixed
- AI 側に合法手がなく王手もかかっていない局面 (例: 玉一枚で全逃げ場が
  攻撃されている) で、AI が思考スレッドから `null` を返したまま画面が
  固まり、対局終了ダイアログが出ない問題。`手詰まり` を検出して相手の
  勝ちで終局するようにした。Rust 側に `has_any_legal_move()` を公開し、
  `_check_end_state` と AI 思考結果ハンドラの両方から保険として参照。
- Android のバックジェスチャ (ハードキー / スワイプ) が対局画面など
  からアプリを直接終了させていた問題。`Settings._notification` で
  `WM_GO_BACK_REQUEST` を受けて合成していたイベントを
  `InputEventAction("ui_cancel")` から `InputEventKey(KEY_ESCAPE)`
  に変更。Godot 4 ではアクションイベントを `parse_input_event` に渡しても
  ポーリング状態は更新されるが `_unhandled_input` には届かないため、
  各シーンの戻る/タイトル復帰ハンドラが起動しなかった。デスクトップの
  Esc と同じ経路でルーティングされるようになり、各画面の既存ハンドラが
  そのまま反応する。

[Full release notes](./docs/release-notes/1.0.3.md) ·
[GitHub Release](https://github.com/hiroshiyui/SeiShinGakuen_ShougiBu/releases/tag/1.0.3)

## [1.0.2] — 2026-04-29

### Changed
- 小さなレイアウト調整。

[Full release notes](./docs/release-notes/1.0.2.md) ·
[GitHub Release](https://github.com/hiroshiyui/SeiShinGakuen_ShougiBu/releases/tag/1.0.2)

## [1.0.1] — 2026-04-29

### Added
- メインメニュー右下にバージョン表示 (`v1.0.1`)。`application/config/version`
  を `project.godot` に追加し、画面表示・ビルドメタの単一の出典に。

### Changed
- 安全領域 (status bar / gesture nav) の処理を共通スクリプト
  `scripts/SafeAreaLayout.gd` に集約。設定画面・棋譜検討・棋譜一覧・
  クレジット画面・タイトル画面のインセット計算が同じコードパスを共有
  する。新しいフルスクリーン画面はこのスクリプトをアタッチするだけで
  ボイラープレート不要。

### Fixed
- クレジット画面が viewport リサイズ (回転 / 折りたたみ) に追従して
  いなかった問題 — `SafeAreaLayout` への移行で解消。

### Internal
- 未使用の `OpeningBook::is_empty` を削除し、Rust 側のコンパイル警告を
  解消。

[Full release notes](./docs/release-notes/1.0.1.md) ·
[GitHub Release](https://github.com/hiroshiyui/SeiShinGakuen_ShougiBu/releases/tag/1.0.1)

## [1.0.0] — 2026-04-28

First stable release. Phase 1〜7 ロードマップを完走 — 完全な本将棋ルール、
オフライン AI 対局、棋譜保存と MCTS 解析、先生モード、Android arm64-v8a
向け署名付き APK のサイドロード配布まで揃った。

### Added
- 隠しクレジット画面。タイトル「清正学園将棋部」を 3 秒以内に 10 回
  タップすると `scenes/Credits.tscn` が開く。作者より、AI モデル
  (Bonanza / ShogiDojo / tract)、エンジン (Godot, godot-rust)、フォント
  謝辞 (SIL OFL 1.1) を収録。
- クレジット画面の 隠す ボタン — ヘッダーと本文パネルを畳み、背景
  アートのみを表示する。画面タップで復帰、Android バックジェスチャは
  「畳んでいたら戻す → そうでなければタイトルへ」の二段挙動。

### Fixed
- Android タイトルタップの二重カウント。`InputEventScreenTouch` と
  合成された `InputEventMouseButton` の両方を購読していたため、5 回で
  クレジット画面が開いてしまっていた。`Square.gd` と同じ
  `OS.has_feature("mobile")` 分岐に統一。

[Full release notes](./docs/release-notes/1.0.0.md) ·
[GitHub Release](https://github.com/hiroshiyui/SeiShinGakuen_ShougiBu/releases/tag/1.0.0)

## [0.5.0] — 2026-04-28

### Added
- 定跡データベースを 12 → 75 ポジションに拡充。矢倉・角換わり・横歩取り・
  中飛車・四間飛車・三間飛車・早石田・雁木の 8 戦型を 6〜14 手分まで
  整備し、序盤の脇道（端歩 / 4g4f / 3g3f）に対する短い応手を 6 系統追加。
  低段キャラクター (Lv 1〜3) で「定跡が切れた途端に弱い手を指す」傾向が
  改善。
- M PLUS 2 Regular を `assets/fonts/m-plus-2/` に同梱、フォントサブセット
  パイプラインに追加。設定・対局中・棋譜一覧・棋譜検討の主要ラベルを
  Noto Serif JP から M PLUS 2 へ移行 (駒は引き続き 筆ごしらえ)。

### Fixed
- 待った 押下後に `Settings.save_game(...)` を呼び、続きから が巻き戻し
  後の局面で再開するように。AI 先手モードでも 待った 単独で挙動が止まら
  ないよう `_maybe_start_ai_turn()` を呼び戻す。
- 状態ラベルにアウトラインを追加、対戦相手名の行を右寄せ。
- 四間飛車ラインの不正な代替手 (直前で指された 3c3d を再候補にしていた)
  を削除し定跡を再生成。

### Tests
- `scripts/tests/opening_book_tests.gd` — 初期局面が辞書にあること、各
  エントリのスキーマ、SFEN の妥当性、USI が合法手であること、重みが正の
  整数であること、候補手の USI 重複なし、を headless で検証。

[Full release notes](./docs/release-notes/0.5.0.md) ·
[GitHub Release](https://github.com/hiroshiyui/SeiShinGakuen_ShougiBu/releases/tag/0.5.0)

## [0.4.0] — 2026-04-28

### Added
- Opening book — ~12 mainline positions covering the first 4–5 plies
  of 相居飛車 / 矢倉 entry / 中飛車 / 四間飛車. The AI consults the book
  before MCTS each turn and only falls through to search when the
  position isn't recognised. Adds opening variety at the same character
  level and skips the ~150 ms search on book hits.
- 棋譜検討 reviewer now highlights the last-moved squares with the
  same blue overlay the in-game scene uses.

### Changed
- `RANK_KANJI` (漢数字 0..9 lookup) and the safe-area inset boilerplate
  consolidated onto the `Settings` autoload — removes verbatim
  duplicates from `GameController`, `KifuLibrary`, and `KifuReviewer`.

### Internal
- `tools/*.gd` excluded from the shipped APK — dev-only generators
  (`gen_opening_book`, `gen_sample_kif`, `setup_jishogi_test`) had been
  silently bundled. ~7 KB saved.

[Full release notes](./docs/release-notes/0.4.0.md) ·
[GitHub Release](https://github.com/hiroshiyui/SeiShinGakuen_ShougiBu/releases/tag/0.4.0)

## [0.3.0] — 2026-04-28

### Added
- License: project is now released under **GPL-3.0-or-later**. See
  [`LICENSE`](./LICENSE) and [ADR-0010](./docs/adr/0010-gpl-3-or-later.md).
  Prior releases (0.1.x, 0.2.0) shipped without a declared license;
  0.3.0 is the first GPL release.
- 棋譜検討 — saved-game library + KIF reviewer with first/prev/next/last
  navigation. 「解析」runs MCTS on every ply, classifies each played move
  as 好手 / 疑問手 / 悪手 by the win-rate delta against the engine's pick,
  and surfaces 推奨手 when a played move was at least 疑問手.
- KIF export — in-game 棋譜 dialog grows a 保存 button that writes the
  current game to the app-private external Documents directory
  (`Android/data/<pkg>/files/Documents/` on Android, `~/Documents`
  on Linux). See [ADR-0009](./docs/adr/0009-kif-library-app-private-storage.md).
- Move history panel + tap-to-rewind review mode in the in-game scene.
  Banner button "棋譜閲覧中 — タップで現在に戻る" returns to the live game.
  See [ADR-0008](./docs/adr/0008-review-mode-scratch-core.md).
- 入玉宣言 declaration — official 28/27-point asymmetric thresholds
  with 10-piece minimum (excluding the king). In-game button surfaces
  on the side-to-move's turn when their king has entered the
  opponent's camp; AI auto-declares; mutual qualification fires 持将棋
  (引き分け).
- Settings screen with sound-enabled toggle and 先生ボタンの位置 (moved
  off MainMenu). 加藤先生 circular avatar on the in-game teacher button.

### Changed
- Project-wide dark/gold button + dialog theme via `assets/themes/ui.tres`.
- MainMenu button order: 設定 → 続きから → 棋譜検討 → 新規対局.
- README screenshots refreshed to 2×3 grid covering the new flows.

### Fixed
- Android hardware/gesture back is routed to the existing `ui_cancel`
  handlers via `Settings._notification`; `quit_on_go_back=false` in
  `project.godot` stops the engine from short-circuiting to
  `get_tree().quit()` mid-game.
- KifuReviewer crashed loading a file because `clamp` / `PackedInt32Array.slice`
  return `Variant` under inference and the project treats untyped
  declarations as errors. Locals are now explicitly typed.

[Full release notes](./docs/release-notes/0.3.0.md) ·
[GitHub Release](https://github.com/hiroshiyui/SeiShinGakuen_ShougiBu/releases/tag/0.3.0)

## [0.2.0] — 2026-04-26

### Added
- Character picker scene (`scenes/CharacterPicker.tscn`) replacing the
  Lv 1〜8 dropdown. 8 部員 + 先生 with 肖像画 + 紹介, gold-bordered
  selection cue, tap-to-confirm.
- In-game opponent strip — character avatar + name above the board.
- Atomic copy of the model resource into `user://` on Android (avoids
  partial-extract corruption).

### Changed
- AI strength is chosen by selecting a character (`CharacterProfile`),
  not a level number. See ADR-0006.
- Font subsetter scans `assets/**/*.tres` so character bio glyphs reach
  the Noto subset. See ADR-0007.

### Fixed
- Saved-game `character_id` round-trip; opponent label uses the
  character's display name; deferred shader sync for the avatar mask;
  default character pick on first launch.

[Full release notes](./docs/release-notes/0.2.0.md) ·
[GitHub Release](https://github.com/hiroshiyui/SeiShinGakuen_ShougiBu/releases/tag/0.2.0)

## [0.1.2] — 2026-04-25

### Changed
- Background image fixed to the intended classroom scene (0.1.1
  shipped the wrong image by accident). App icon and README
  screenshots refreshed to match.

### Fixed
- `docs/screenshots/` gets a `.gdignore` so Godot doesn't generate
  `.import` sidecars for repo-only screenshot PNGs.

[Full release notes](./docs/release-notes/0.1.2.md) ·
[GitHub Release](https://github.com/hiroshiyui/SeiShinGakuen_ShougiBu/releases/tag/0.1.2)

## [0.1.1] — 2026-04-25

First public release.

### Added
- AlphaZero-style AI opponent running on-device via `tract` against
  the Bonanza-trained `models/bonanza.onnx`.
- Lv 1〜Lv 8 strength presets driven by MCTS playouts and temperature.
- 先生モード — top-3 candidate moves with 勝率 % from a single search.
- Full 本将棋 rule enforcement: check, 二歩, 打ち歩詰め, 千日手 (incl.
  perpetual-check variant), 入玉 detection.
- Piece slide animations and shogi-ban zoom transitions.

### Distribution
- Signed release APK published as a sideload-only artifact on GitHub
  Releases. Android arm64-v8a, Vulkan via the Mobile renderer,
  network permission absent.

[Full release notes](./docs/release-notes/0.1.1.md) ·
[GitHub Release](https://github.com/hiroshiyui/SeiShinGakuen_ShougiBu/releases/tag/0.1.1)

[Unreleased]: https://github.com/hiroshiyui/SeiShinGakuen_ShougiBu/compare/1.5.0...HEAD
[1.5.0]: https://github.com/hiroshiyui/SeiShinGakuen_ShougiBu/compare/1.4.0...1.5.0
[1.4.0]: https://github.com/hiroshiyui/SeiShinGakuen_ShougiBu/compare/1.3.2...1.4.0
[1.3.2]: https://github.com/hiroshiyui/SeiShinGakuen_ShougiBu/compare/1.3.1...1.3.2
[1.3.1]: https://github.com/hiroshiyui/SeiShinGakuen_ShougiBu/compare/1.3.0...1.3.1
[1.3.0]: https://github.com/hiroshiyui/SeiShinGakuen_ShougiBu/compare/1.2.2...1.3.0
[1.2.2]: https://github.com/hiroshiyui/SeiShinGakuen_ShougiBu/compare/1.2.1...1.2.2
[1.2.1]: https://github.com/hiroshiyui/SeiShinGakuen_ShougiBu/compare/1.2.0...1.2.1
[1.2.0]: https://github.com/hiroshiyui/SeiShinGakuen_ShougiBu/compare/1.1.4...1.2.0
[1.1.4]: https://github.com/hiroshiyui/SeiShinGakuen_ShougiBu/compare/1.1.3...1.1.4
[1.1.3]: https://github.com/hiroshiyui/SeiShinGakuen_ShougiBu/compare/1.1.2...1.1.3
[1.1.2]: https://github.com/hiroshiyui/SeiShinGakuen_ShougiBu/compare/1.1.1...1.1.2
[1.1.1]: https://github.com/hiroshiyui/SeiShinGakuen_ShougiBu/compare/1.1.0...1.1.1
[1.1.0]: https://github.com/hiroshiyui/SeiShinGakuen_ShougiBu/compare/1.0.15...1.1.0
[1.0.15]: https://github.com/hiroshiyui/SeiShinGakuen_ShougiBu/compare/1.0.14...1.0.15
[1.0.14]: https://github.com/hiroshiyui/SeiShinGakuen_ShougiBu/compare/1.0.13...1.0.14
[1.0.13]: https://github.com/hiroshiyui/SeiShinGakuen_ShougiBu/compare/1.0.12...1.0.13
[1.0.12]: https://github.com/hiroshiyui/SeiShinGakuen_ShougiBu/compare/1.0.11...1.0.12
[1.0.11]: https://github.com/hiroshiyui/SeiShinGakuen_ShougiBu/compare/1.0.10...1.0.11
[1.0.10]: https://github.com/hiroshiyui/SeiShinGakuen_ShougiBu/compare/1.0.9...1.0.10
[1.0.9]: https://github.com/hiroshiyui/SeiShinGakuen_ShougiBu/compare/1.0.8...1.0.9
[1.0.8]: https://github.com/hiroshiyui/SeiShinGakuen_ShougiBu/compare/1.0.7...1.0.8
[1.0.7]: https://github.com/hiroshiyui/SeiShinGakuen_ShougiBu/compare/1.0.6...1.0.7
[1.0.6]: https://github.com/hiroshiyui/SeiShinGakuen_ShougiBu/compare/1.0.5...1.0.6
[1.0.5]: https://github.com/hiroshiyui/SeiShinGakuen_ShougiBu/compare/1.0.4...1.0.5
[1.0.4]: https://github.com/hiroshiyui/SeiShinGakuen_ShougiBu/compare/1.0.3...1.0.4
[1.0.3]: https://github.com/hiroshiyui/SeiShinGakuen_ShougiBu/compare/1.0.2...1.0.3
[1.0.2]: https://github.com/hiroshiyui/SeiShinGakuen_ShougiBu/compare/1.0.1...1.0.2
[1.0.1]: https://github.com/hiroshiyui/SeiShinGakuen_ShougiBu/compare/1.0.0...1.0.1
[1.0.0]: https://github.com/hiroshiyui/SeiShinGakuen_ShougiBu/compare/0.5.0...1.0.0
[0.5.0]: https://github.com/hiroshiyui/SeiShinGakuen_ShougiBu/compare/0.4.0...0.5.0
[0.4.0]: https://github.com/hiroshiyui/SeiShinGakuen_ShougiBu/compare/0.3.0...0.4.0
[0.3.0]: https://github.com/hiroshiyui/SeiShinGakuen_ShougiBu/compare/0.2.0...0.3.0
[0.2.0]: https://github.com/hiroshiyui/SeiShinGakuen_ShougiBu/compare/0.1.2...0.2.0
[0.1.2]: https://github.com/hiroshiyui/SeiShinGakuen_ShougiBu/compare/0.1.1...0.1.2
[0.1.1]: https://github.com/hiroshiyui/SeiShinGakuen_ShougiBu/releases/tag/0.1.1
