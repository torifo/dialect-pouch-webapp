# 方言ポーチ(dialect-pouch)

<!-- tech-stack:start (auto-generated) -->
<p align="center">
  <img src="https://img.shields.io/badge/Elixir-4B275F?style=for-the-badge&logo=elixir&logoColor=white" alt="Elixir">
  <img src="https://img.shields.io/badge/Phoenix-FD4F00?style=for-the-badge&logo=phoenixframework&logoColor=white" alt="Phoenix">
  <img src="https://img.shields.io/badge/PostgreSQL-4169E1?style=for-the-badge&logo=postgresql&logoColor=white" alt="PostgreSQL">
  <img src="https://img.shields.io/badge/Docker-2496ED?style=for-the-badge&logo=docker&logoColor=white" alt="Docker">
  <img src="https://img.shields.io/badge/Tailwind_CSS-06B6D4?style=for-the-badge&logo=tailwindcss&logoColor=white" alt="Tailwind CSS">
</p>
<!-- tech-stack:end -->

日本各地の方言・言い回しを「気になったら気軽に調べ、眺め、変換して遊べる」consumer 向け Web アプリ。
「調べ物」っぽい堅さを避け、検索流入(SEO)と地図ブラウズを入口に「へぇ、面白い」と楽しめる体験を提供する。

**開く**: https://dialect-pouch.riumu.net

各データは**出典・素性(provenance)を一級市民**として保持し、「それっぽい嘘」を出さないことを最優先とする。

## コア体験
- **検索**: 見出し語・読み・意味・用例・地域名を対象に日本語 N-gram 部分一致で引く。空白で区切ると絞り込み(「沖縄 ありがとう」)。「こわい/怖い」「ダメ/駄目」のような表記の違いは同じ語として引く。
- **地図ブラウズ**: 国 > 都道府県 > 地域 の階層をたどって「うちの言葉」を発見する。
- **変換**: 標準語の語/文章を方言へ。DB ルックアップ限定で、推測生成はしない。文章は地域ごとに 1 行ずつ出し、別の地域のことばを 1 つの文に混ぜない。
- **教える(投稿)**: 検索で見つからなかったとき・地域のページ・ことばのページの、その場で方言を教えられる。地域のページでは「『くすぐったい』を、岐阜県では何と言いますか？」のように、その地域にまだ無いことばを 1 つずつ聞く。ニックネームを書いた投稿はすぐ公開し、書かない投稿はキュレーターの承認後に公開。公開中の投稿と声は通報でき、3 か所から通報されると自動で公開を止める。
- **provenance 表示**: 各エントリの由来(open_data / manual / user / llm_assisted / community)・出典・検証状態を明示。未検証は「真偽未確認」表示。

## スタック
- **言語/フレームワーク**: Elixir 1.19.5 / OTP 27.3.4 / Phoenix 1.8 (LiveView)
- **DB**: PostgreSQL 16 + PostGIS / pg_bigm(日本語 N-gram 全文検索)/ ltree(地域ツリー)
- **UI**: Tailwind CSS + daisyUI
- **Web サーバ**: Bandit

## 開発セットアップ

### 1. ツールチェーン(asdf)
Erlang / Elixir は asdf で管理し、使う版は `.tool-versions` に書いてある。macOS 向けの一括セットアップは、その時点で最新の OTP 27 系と、それに合う Elixir を入れて、`.tool-versions` を書き換える:

```bash
./scripts/dev-setup.sh
```

(Erlang はソースビルドのため初回は 10〜20 分かかる)

### 2. DB(Docker)
DB だけ Docker で動かす。イメージは `docker/postgres` から pg_bigm をビルドする:

```bash
docker compose up -d db
```

### 3. アプリのセットアップと起動
```bash
mix deps.get
mix ecto.setup     # ecto.create + ecto.migrate + seeds(priv/repo/seeds.exs)
mix phx.server     # http://localhost:4000
```

`mix ecto.setup` のシード投入で **105 地域・9,935 エントリ**(地域ノード 116。47 都道府県すべてにことばがある)が入る。
DB をやり直したいときは `mix ecto.reset`。

- macOS で CSS の組み立てが `exited with 137` で止まるときは、配布元の Tailwind の署名が壊れている。署名し直すと動く: `codesign --force --sign - _build/tailwind-macos-arm64`
- 運営(キュレーター)のアカウントは、公開の登録画面を持たない。手元では `mix run -e 'DialectPouch.Release.admin_login_link("you@example.com")'` でログイン用のリンクを出す(本番は [docs/deployment.md](docs/deployment.md))。

## 主要ルート
| パス | 内容 |
|---|---|
| `/` | ホーム(使い方の見本つき) |
| `/search` | 検索(LiveView) |
| `/e/:slug` | エントリ個別ページ(SSR・JSON-LD) |
| `/regions` | 地域一覧 |
| `/r/:region_path` | 地域別ページ |
| `/convert` | 変換 |
| `/contribute` | 方言を教える(`?region=jp.tokyo` で地域を選んだ状態) |
| `/admin/moderation` | モデレーション(管理者認証) |
| `/sitemap.xml` | サイトマップ |

## テスト
```bash
mix test          # テスト実行(ecto.create/migrate を含む)
mix precommit     # compile --warnings-as-errors + deps.unlock --unused + format + test
```

コミット前は `mix format` と `mix precommit` を通すこと。

## デプロイ

本番デプロイ（VPS / オンプレ / バックアップ運用）の手順は [docs/deployment.md](docs/deployment.md) を参照。

## データ / provenance / ライセンス方針
- **provenance を一級市民**として保持し、「それっぽい嘘」を構造的に避ける。変換は DB ルックアップ限定で推測生成しない。
- 現行シードの背骨は **Wikipedia 各方言記事(CC BY-SA 4.0)**。出典リンク(`source.url`)を必ず保持し、本文の丸ごと転載はしない(語・意味・例の事実 + 出典リンクのみ)。
- 未確認情報は `reliability: unverified`(真偽未確認)として UI で「出典:○○(真偽未確認)」相当のバッジを付け、確定情報と区別する。
- **NINJAL(GAJ/LAJ/COJADS 等)は再配布制限**のため、再公開せず**出典・検証参照に限定**する。詳細は `docs/research/open-data-sources.md`。
- 規約が明確でないコミュニティ由来(SNS/まとめ)は `kind: community` + 出典ポインタで扱う(複製でなく「ポインタ + 事実」)。

## プロジェクト構成
- `lib/dialect_pouch/` … ドメインコンテキスト
  - `accounts` … 管理者アカウント / 認証
  - `dictionary` … エントリ・provenance・検索
  - `regions` … 地域階層(ltree / PostGIS)
  - `contributions` … ユーザー投稿・モデレーション
  - `conversion` … 変換(DB ルックアップ)
- `lib/dialect_pouch_web/` … LiveView / controllers / router / admin_auth
- `priv/seed_data/` … 初期シード(`regions_seed.json`, `dialect/*.json`)
- `priv/repo/seeds.exs` … シード投入
- `docker/postgres/` … PostGIS + pg_bigm の DB イメージ
- `deploy/` … nginx.conf / backup.sh
- `.kiro/specs/dialect-pouch-mvp/` … 要件・設計(requirements.md / design.md)
- `docs/research/` … データ調達・ライセンス調査

## ライセンス
**コードのライセンス**と**方言データのライセンスは別物**である。

- コード: © 2026 torifo. All rights reserved. 無断での利用・改変・再配布はできません。
- 方言データ: シードの大半は Wikipedia 由来(**CC BY-SA 4.0**・継承/出典表示が必要)。一部はほかのサイトから語と意味だけを出典付きで引いたもので、オープンライセンスとは限らない。利用条件は、エントリごとの provenance に保持した出典・ライセンスに従う。NINJAL 等の参照専用ソースは再配布対象に含めない。
