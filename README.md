# texlive-pandoc-ja

日本語向け TeX Live + Pandoc Docker イメージ

[pandoc/core](https://hub.docker.com/r/pandoc/core) をベースに
[paperist/texlive-ja](https://hub.docker.com/r/paperist/texlive-ja) から
TeX Live 環境をコピーし、日本語ドキュメント作成に必要なフィルターやツールを追加したイメージ。
Markdown から PDF への変換パイプライン（Markdown → LaTeX → PDF）を
単一のコンテナで実行できる。

## 対応アーキテクチャ

- AMD64
- ARM64

GitHub Actions で両アーキテクチャのイメージをビルドし、マルチアーキテクチャマニフェストとして Docker Hub に公開している。

## 含まれるツール

### TeX / Pandoc

- [Pandoc](https://pandoc.org/) — 汎用ドキュメント変換ツール（pandoc/core ベース）
- [TeX Live](https://www.tug.org/texlive/) — TeX ディストリビューション（paperist/texlive-ja ベース、uplatex 対応）
- [latexmk](https://www.ctan.org/pkg/latexmk/) — LaTeX ビルド自動化

### Pandoc フィルター

- [pandoc-embedz](https://github.com/tecolicom/pandoc-embedz) — Jinja2 テンプレートによるデータ駆動コンテンツ生成（CSV, Excel, JSON, SQLite 対応）
- [pandoc-plot](https://github.com/LaurentRDC/pandoc-plot) — コードブロックからプロット画像を生成（Haskell 製）
- [pantable](https://github.com/ickc/pantable) — CSV データからテーブルを生成
- [pandocfilters](https://github.com/jgm/pandocfilters) — Pandoc フィルター作成ライブラリ

### データ可視化

- [matplotlib](https://matplotlib.org/) / [japanize-matplotlib](https://github.com/uehara1414/japanize-matplotlib) — グラフ描画（日本語フォント対応）
- [plotly](https://plotly.com/python/) / [kaleido](https://github.com/plotly/Kaleido) — インタラクティブ / 静的グラフ
- [numpy](https://numpy.org/) / [scipy](https://scipy.org/) / [statsmodels](https://www.statsmodels.org/) — 数値計算・統計

### データソース

pandoc-embedz の extras (`pandoc-embedz[all]`) として導入される。

- [openpyxl](https://openpyxl.readthedocs.io/) — Excel ファイル（.xlsx）の読み書き
- [sqlite-utils](https://sqlite-utils.datasette.io/) — SQLite の拡張サポート（未導入時は標準ライブラリの `sqlite3` にフォールバック）

### 図表生成

- [mermaid-cli (mmdc)](https://github.com/mermaid-js/mermaid-cli) — Mermaid 図の PNG/SVG 変換（chromium 同梱）
  - 詳細は [MERMAID.md](MERMAID.md) を参照

### 翻訳ツール

- [App::Greple::xlate](https://metacpan.org/pod/App::Greple::xlate) — Greple 翻訳モジュール (Perl)
- [deepl](https://pypi.org/project/deepl/) — DeepL API クライアント (Python)
- [llm](https://llm.datasette.io/) — 各種 LLM の CLI/Python クライアント（gemini / anthropic / perplexity / openrouter プラグイン同梱）

### フォント

- Noto CJK — CJK（中日韓）フォント（fonts-noto-cjk）

## インストール

Docker Hub から pull できる。

```bash
docker pull tecolicom/texlive-pandoc-ja:latest
```

特定バージョンを指定する場合:

```bash
docker pull tecolicom/texlive-pandoc-ja:v1.35
```

## タグ

| タグ | 内容 |
|------|------|
| `latest` | 最新版（マルチアーキテクチャ） |
| `v1.N` | 各バージョン（マルチアーキテクチャ） |
| `v1.N-amd64` / `v1.N-arm64` | マニフェスト作成用の中間タグ。通常は使わない |

`v1.N` はビルドごとに採番される（`v1.${{ github.run_number }}`）ため、
連番に欠けがあることがある（ビルド失敗時に番号が消費される）。
各バージョンの変更内容は
[Releases](https://github.com/tecolicom/texlive-pandoc-ja/releases) を参照。

再現性が必要な用途では `latest` ではなくバージョンタグを固定すること。

App::Greple::xlate は Dockerfile の `XLATE_MIN_VERSION` 以上の最新版を収録する。

## 使い方

### 基本的な使い方

```bash
docker run --rm -v $PWD:/app tecolicom/texlive-pandoc-ja:latest \
    sh -c 'latexmk main.tex && latexmk -c main.tex'
```

### Pandoc + LaTeX でPDF生成

```bash
docker run --rm -v $PWD:/app tecolicom/texlive-pandoc-ja:latest \
    sh -c 'pandoc input.md --filter pandoc-embedz -o output.tex && latexmk output.tex'
```

### 対話的に使う

```bash
docker run --rm -it -v $PWD:/app tecolicom/texlive-pandoc-ja:latest bash
```

### CI での利用例（GitLab CI）

```yaml
pdf:
  image: tecolicom/texlive-pandoc-ja:v1.35
  script:
    - make
  artifacts:
    paths:
      - "*.pdf"
```

pandoc-embedz や pantable はイメージに同梱されているので、
CI 側で改めて `pip install` する必要はない。
版を上げるときは `image:` のタグを更新する。

## ビルド

ローカルでビルドする場合:

```bash
make                  # docker build -t tecolicom/texlive-pandoc-ja:dev .
make NOCACHE=1        # キャッシュなしで再ビルド
make run              # ビルドしたイメージで対話シェルを起動
```

## イメージ構成

マルチステージビルドを採用している。

1. **builder** — Haskell 環境で pandoc-plot をビルド
2. **texlive** — paperist/texlive-ja から TeX Live をコピー
3. **main** — pandoc/core ベースに全ツールを統合

pandoc-embedz は独立したレイヤーとして最後にインストールされるため、
バージョン更新時は最終レイヤーのみの再ビルドで済む。

ビルド時間の大半は builder ステージの `cabal install pandoc-plot` が占める
（キャッシュが効かない場合で 15 分前後）。Dockerfile の上の方を変更するほど
再構築されるレイヤーが増えるので、変更箇所によって所要時間が大きく変わる。
GitHub Actions のキャッシュは 7 日間未アクセスで消えるため、
間隔が空いた後の最初のビルドはフルビルドになる。

## リリース

`main` への push で GitHub Actions が動き、ビルド成功時に以下を自動で行う。

1. amd64 / arm64 を並列ビルドして Docker Hub に push
2. マルチアーキテクチャマニフェストを作成（`v1.N` と `latest`）
3. git タグ `v1.N` を作成
4. GitHub Release を作成（変更内容は前タグからのコミットから生成）
5. [www.tecoli.com](https://www.tecoli.com/updates/) の「新着・更新」へ掲載を通知

## SEE ALSO

- [Docker Hub](https://hub.docker.com/r/tecolicom/texlive-pandoc-ja)
- [GitHub](https://github.com/tecolicom/texlive-pandoc-ja)
- [Releases](https://github.com/tecolicom/texlive-pandoc-ja/releases) — 各バージョンの変更内容
- [paperist/texlive-ja](https://hub.docker.com/r/paperist/texlive-ja) — TeX Live ベースイメージ
- [pandoc/core](https://hub.docker.com/r/pandoc/core) — Pandoc ベースイメージ

## License

MIT (c) 2024-2026 Kaz Utashiro, tecolicom
