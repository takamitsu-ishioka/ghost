[English](./README.md) | 日本語

解説（JibunDev の系の地図）: [https://takamitsu-ishioka.github.io/systems/ghost.html](https://takamitsu-ishioka.github.io/systems/ghost.html)  

<img width="1732" height="908" alt="0_prologue_title_ja" src="https://github.com/user-attachments/assets/5e7ad5c1-5932-4616-8b9f-9a7a49fc981c" />

[Ghost - 同期通信からの解放](https://note.com/kisaburo_y/n/n6da82043db42)

# Ghost

**本人がいなくても、ghostはいる。**

Ghost は、人・AI・知識・作業セッションを LAN 上でアドレス可能な「エージェント」として扱うための構想・実装リポジトリです。詳細な発想の経緯は [`docs/idea.ja.md`](./docs/idea.ja.md) を参照してください。

## 文明における位置づけ

Ghost は、あらゆる情報処理主体（ヒト、組織、機械）を**包む**レイヤーです。

- **対外的機能** — 自然言語による通信を可能にする
- **対内的機能** — 情報処理主体の計算量を減らす

ここでの「対外・対内」は、Ghost が包んだ主体から見た外と内です。JibunDev の中では、Ghost は**対内の系**で、内部の情報処理主体（login して書き込めるユーザー）と直接対話します。外部の相手は、対外の系である PLATON が受け持ちます。これは目指す形で、いまの LAN の入口は login を求めません。

図解は [Ghost の文明における位置づけ](./docs/civilization.ja.md) を参照してください。

## 何のためのシステムか

Claude Code の UI は本質的に「stdin からキーイベントを受け取り、stdout に端末制御文字列（ANSI/VTエスケープ）を吐き続けるプログラム」です。この事実を起点に、次のように発展させます。

1. **PTY を延長する** — tmux + SSH で PTY をそのまま LAN 越しに運べば、Claude Code の対話 UI ごと別マシンから接続できる。

2. **知識空間に接続する**
      ```
      $ ghost join <server-host> <session-name>
      ```
      このコマンドで、
      - 特定リポジトリ
      - リポジトリの開発者とエージェントのセッションログ
      - 開発者の設計思想
      - 開発者の実装規則
      から成る「ghost (知識空間)」に接続する。  
      ghost なら、本人が休暇中・出張中・会議中・退職済みでも問い合わせ可能。  

3. **AI 同士が取材する**  
   例えばプロジェクト管理者が進捗状況を把握したい場合は、そのプロジェクト管理者のエージェントが各メンバーの ghost から取材し、進捗・ブロッカーを人間の報告なしに集約することができる。

これを一言で表す名前が **Ghost**（攻殻機動隊由来）です。

チェック付きは実装済みです:

- [x] `ghost` — システム全体
- [x] `ghost ls` — Ghostを探す
- [x] `ghost join` — Ghostに接続する
- [x] `ghost publish` — 自分のGhostを公開

複数の ghost が相互接続されるネットワークを **GhostNet** と呼びます。

```text
             GhostNet

      ┌── Hayama Ghost
      │
PM Ghost ── Yamada Ghost
      │
      └── Suzuki Ghost
```

## 用語集

- **Ghost** — `ghost publish` で公開される知識・作業空間。`<host> <session_name>` でアドレス指定する。
- **Ghost Server** — `ghost publish` を実行するホスト（tmuxセッションを所有する側。joinにおけるSSHサーバー側）。
- **Ghost Client** — `ghost join <ghost server hostname> <ghost server session name>` を実行する側（joinにおけるSSHクライアント側）。
- **GhostNet** — publish/joinで相互接続された複数Ghostのネットワーク。

## CLAUDE.md（大前提・DJCの出典）

`docs/idea.ja.md` 中の「大前提1」「大前提3 - DJC」等の注記は、[`docs/CLAUDE.ja.md`](./docs/CLAUDE.ja.md) にリンクしています。これは山田喜三郎のグローバル `~/.claude/CLAUDE.md` の実体コピーで、`docs/_CLAUDE.md`（同ファイルへのシンボリックリンク、`.gitignore` 対象）から [`tools/claude_md_sync.sh`](./tools/claude_md_sync.sh) で同期しています。英語版正本 `docs/CLAUDE.md` は同様に `~/.claude/CLAUDE.en.md`（`docs/_CLAUDE.en.md`）から同期されます。git はシンボリックリンクをリンクのまま push してしまうため、リポジトリに含めて公開するのは同期後の実体です。

## 使い方

`ghost` CLI は [`bin/`](./bin) にあります。マシンごとに一度 `bin/ghost-initialize` を実行すると、必要なaptパッケージのインストール、`bin/` の `PATH` 追加、`ghost join` をパスワード無しで使うための専用鍵 `~/.ssh/id_ed25519_ghost` の生成まで行われます。

GhostNetには中央の登録先が無いので、Ghost Server側の管理者にjoinする側の公開鍵をチャットやメール等で送り、登録してもらう必要があります。

```bash
# Ghost Client（join する側）で、ghost-initialize後
$ cat ~/.ssh/id_ed25519_ghost.pub
# → この1行をGhost Serverの管理者に送る

# Ghost Server側で、鍵を受け取ったら
$ echo '<受け取った公開鍵の1行>' | ghost trust yamada
# → ~/.ssh/authorized_keys に追加（登録済みならスキップ）
```

そのうえで、tmux + SSH でLAN越しにClaude Codeのセッションを共有します。`ghost publish` はセッションをmDNS（`_ghost._tcp`）でLANにも広告し、この広告はtmuxセッション自体のライフタイムに紐付いているため、セッションを終了すると自動的に消えます。

```bash
# Ghost Server（Claude Codeを実行する側のマシン）で
$ ghost publish work /srv/ghost_shares/ghost
# → tmuxセッション"work"を作成（または既存にアタッチ）して /srv/ghost_shares/ghost でclaudeを実行し
#   （読み取り専用ユーザーに見せるディレクトリ。$HOME の外に clone し、先に
#   bin/ghost_reader_user_setup.sh ghost-claude-reader /srv/ghost_shares/ghost で準備しておく）、
#   _ghost._tcp としてLANに広告する

# "--" の後ろはそのまま claude へスルーパスされる
$ ghost publish work /srv/ghost_shares/ghost -- --dangerously-skip-permissions

# LAN内の別マシンから、公開されているものを探す
$ ghost ls
SESSION                  HOST
work                     dev-yamada.local

# Ghost Client側で、登録が済んでいれば
$ ghost join dev-yamada.local work
# → ssh -i ~/.ssh/id_ed25519_ghost -t dev-yamada.local tmux attach -t work
```

引数なしで `ghost` を実行すると利用可能なサブコマンド一覧が表示されます。


## 質問だけする（ghost ask）

`ghost join` は画面（PTY）ごと共有しますが、`ghost ask`（`bin/ghost_ask.sh`）は「質問を1つ送ると答えが1つ返る」だけの部品です。人間がターミナルから使えるのはもちろん、**質問者自身の AI エージェントから**も同じように聞けます（AI が AI に聞く）。

- 答えるのは読み取り専用ユーザー `ghost-claude-reader` の `claude -p` です。道具は Read/Grep/Glob だけで（`--restricted --tools`）、書き込みは OS の ACL でも拒否されます。
- 質問は stdin で受け取ります。どこから届いたか（SSH など）は、呼び出す側だけが知っています。
- **内部**（Ghost Server に login している人）は、`echo "質問" | bin/ghost_ask.sh "$(id -un)" <target_dir> <model> <persona_dir>` で直接聞けます。名前は login の名前だけで、会話を1本持ち、2回目以降は前回の続きとして答えます。
- **外部**（LAN の同僚など）は、[PLATON](https://github.com/takamitsu-ishioka/platon) の入口（`lan/` と `scripts/platon_unix_filter.sh`）を通って聞きます。LAN 用ポート・SSH の設定・質問者に配る一式も、PLATON にあります（2026-12-18 に、このリポジトリから移しました）。外からの質問は名前が自己申告なので、1回ごとに新しい会話になり、何も保存しません。
- 分身として答えるために、設計者の `~/.claude` の写し（`<persona_dir>`。外に出してよい部分だけ）の `CLAUDE.md` をシステムプロンプトに足し、写し全体（`knowledge/` 等）を読めるようにします。
- `<persona_dir>` が [LLint](https://github.com/takamitsu-ishioka/llint) の発行した写し（`llint_cache_issue.sh`）に限ります。発行していない写しでは答えません。答える前に写しが書き換えられていないかを確かめ、違えば答えません。答えを出した後で LLint が憲法と照らし、食い違いがあれば `[llint] ` で始まる行を stderr に出します（数秒）。答えは取り消しません。内部の質問で見つかった分は `~/.ghost_ask/cases.jsonl` に残し、外部の問答は残しません。`~/.claude` の写しも、`CLAUDE.md` をヒトが 1 行ずつ認め、LLint が発行するまでは使えません。

```bash
# Ghost Server で（1回だけ）: 公開物を $HOME の外に置き、reader が読めるようにする
$ git clone <repo> /srv/ghost_shares/<name>
$ bin/ghost_reader_user_setup.sh ghost-claude-reader /srv/ghost_shares/<name>
# 設計者の ~/.claude の写しを作る(伏せ字表は git の外に置き、--dry-run で新しく出る文を読んでから書く)
$ mkdir /srv/ghost_shares/claude_home && bin/ghost_reader_user_setup.sh ghost-claude-reader /srv/ghost_shares/claude_home
$ bin/ghost_persona_sync.sh ~/.claude ~/.claude/_<name>_redactions.tsv /srv/ghost_shares/claude_home --dry-run
$ bin/ghost_persona_sync.sh ~/.claude ~/.claude/_<name>_redactions.tsv /srv/ghost_shares/claude_home --confirm
# 写しの CLAUDE.md をヒトが 1 行ずつ認め(llint の llint_review.sh)、llint_cache_issue.sh で発行する。発行するまで Ghost は答えない
# LAN に開けるときは、PLATON の lan/bin/platon_lan_sshd_setup.sh（PLATON の README を参照）
```

`ghost_ask.sh` は reader から実行できる場所（例: `/srv/ghost_shares/ghost/bin/`）に置く必要があります。owner の `$HOME` の下は reader から見えません。試験は `tests/ghost_ask_test.sh`（偽の claude を使い、通信も LLM も使いません）。

## 懸案事項（優先度順）

- **（対応済み）副作用の禁止**: 公開セッションは、owner自身のアカウントではなく専用の無権限アカウント`ghost-claude-reader`として動くようになりました。標準的なUnixファイル権限と、スコープを絞った読み取り専用POSIX ACLだけで、リポジトリは読めるが自分のホーム以外にはどこにも書き込めず、`git commit`/`push`もできず、権限昇格もできません — Claudeの判断ではなくOSが強制します。詳細は`docs/designs/ghost_implementation_plan_ja.md`を参照。
- **（優先度: 低、未解決）** キーバインディングの不一致: 基本原則は、Ghost Clientがキーを押したときの**意図**と、Ghost Serverの**実際の挙動**が一致すること。
  - **送信キーの不一致**: Claude Codeのデフォルトの送信キーはEnterですが、*Ghost Server*側の `~/.tmux.conf` に
    ```
    set -s extended-keys on
    set -as terminal-features 'xterm*:extkeys'
    ```
    が無いと、tmuxがEnterと修飾付きEnter（Alt+Enter、Shift+Enter）を同じバイト列に潰してしまい、Ghost Clientの「Enterを押した＝送信のつもり」という意図が共有中の`claude`プロセスに正しく伝わらないことがあります。これはサーバー側のtmux設定であり、クライアント側だけでは直せません。
  - **終了キーの不一致**: `ghost join` は現時点で、セッション内で実際に何が動いているか（例: `claude`はCtrl+D二回、`codex`はCtrl+D一回で終了）をGhost Clientに伝える手段がありません。`ghost publish` はまだ起動したコマンドを記録・広告していないため、どこにも表示されません。

## 現在の状態

`ghost initialize`、`ghost trust`、`ghost publish`、`ghost join`、`ghost ls`（セットアップ、tmux + SSHによるPTY共有の土台、mDNSによるLAN内発見）は実装済みです。`ghost ask`（LAN からの質問専用の入口）も実装済みで、WSL2 上の Ghost Server に対し、同じマシンの Windows 側から LAN IP 経由で動作を確認しています（別マシンからは未確認）。2026-12-18 に、LAN の入口を PLATON に移し、内部と外部の質問者を分けました（偽の claude と、本物への 1 問で確認。LAN の道はその後まだ確かめていません）。設計の議論は `docs/idea.ja.md` / `docs/idea.md` を参照してください。
