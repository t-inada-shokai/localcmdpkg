# localcmdpkg

自作コマンドをインストール・更新・削除する、apt 風の管理ツールです。
**あちこちのリポジトリに手でコピーしたスクリプトを探し出し、古い版だけをまとめて更新できます。**

- bash で書いた 1 ファイルのツールです。必要なのは bash 4 以上と git だけです。
- 配布元は、自分のスクリプトを入れた git リポジトリです。GitHub でも、自宅や社内の git サーバでも、手元のフォルダでも構いません。
- Linux と Windows（Git Bash）で動作を確認しています。macOS では確認していません（標準の bash は古いため、そのままでは動きません）。

作った経緯と仕組みは、Qiita の記事「[あちこちにコピーした自作スクリプトを、あとから探し出してまとめて更新するツールを作った](https://qiita.com/Inada_Shokai/items/187db061072a211e1d2f)」で紹介しています。

## 仕組み

```text
配布元の git リポジトリ             自分の PC
  localcmdpkg.catalog（一覧）  →   リポジトリA/mytool.sh
  mytool.sh                         リポジトリB/mytool.sh
  localcmdpkg                       ~/bin/localcmdpkg
```

配布元の履歴とファイルの内容を比べて、次のように見分けます。版の番号は付けません。

| 表示 | 意味 | `upgrade` での扱い |
|---|---|---|
| 最新 | 配布元の最新版と同じ | 何もしない |
| 古い版 | 配布元の過去の版と同じ。手を加えていないコピー | 更新する |
| 変更あり・内容不明 | どの版とも一致しない。手直しした可能性がある | 見送る（`--force` で上書き。元のファイルは控えを残す） |

## 準備

### 1. 配布元のリポジトリを作る

自分のスクリプトを入れる git リポジトリを用意します。すでにスクリプトをまとめているリポジトリがあれば、それを使えます。
そのリポジトリのルートで、`localcmdpkg` を取り出して置きます。

```bash
t=$(mktemp -d)
git clone --depth 1 https://github.com/t-inada-shokai/localcmdpkg.git "$t/src"
cp "$t/src/localcmdpkg" "$t/src/localcmdpkg.catalog" .
rm -rf "$t"
```

`localcmdpkg.catalog` に、配布するコマンドを 1 行ずつ書きます。

```text
localcmdpkg | global | localcmdpkg | このツール自身
mytool      | repo   | mytool.sh   | 使うリポジトリに置くコマンド
```

コミットして、git サーバに push します。

```bash
git add localcmdpkg localcmdpkg.catalog mytool.sh
git commit -m "localcmdpkg で配布する"
git push
```

古い版かどうかは履歴で判定するので、これまでスクリプトを直してきたリポジトリを使うと、過去のコピーも見分けられます。

### 2. PC に入れる

配布元のリポジトリのルートで実行します。

```bash
bash localcmdpkg init                  # 配布元の URL が表示されるので、よければ y
bash localcmdpkg install localcmdpkg   # ~/bin に入れる
```

`~/bin` が PATH に入っていないときは、入れておきます。

ほかの PC には、配布元の URL だけで入れられます。

```bash
URL=<配布元の URL>
t=$(mktemp -d)
git clone --depth 1 "$URL" "$t/src"
bash "$t/src/localcmdpkg" init "$URL"
bash "$t/src/localcmdpkg" install localcmdpkg
rm -rf "$t"
```

## すでにコピーして使っているものを管理対象にする

```bash
localcmdpkg scan ~/repos           # 探して表示するだけ
localcmdpkg scan ~/repos --adopt   # 記録する（ファイルは書き換えない）
localcmdpkg upgrade -n             # 何が更新されるかを確認
localcmdpkg upgrade                # まとめて更新
```

## ふだんの使い方

| したいこと | コマンド |
|---|---|
| 一覧と導入先の状態を見る | `localcmdpkg list` |
| 今いるリポジトリに入れる | `localcmdpkg install mytool` |
| 指定したフォルダに入れる | `localcmdpkg install mytool --dir <フォルダ>` |
| 直したスクリプトを、すべての導入先に反映する | 配布元に push し、`localcmdpkg update` のあと `localcmdpkg upgrade` |
| 最新版との違いを見る | `localcmdpkg diff mytool` |
| 今いるリポジトリから削除する | `localcmdpkg remove mytool` |
| すべての導入先から削除する | `localcmdpkg remove --all -n mytool` で確認し、`-n` を外して実行 |
| 特定のフォルダを管理の対象から外す | `localcmdpkg exclude <フォルダ>` |
| 今いるリポジトリの README に、使うコマンドの一覧を書く | `localcmdpkg readme add mytool` |
| README の一覧と、この PC の導入状況を照合する | `localcmdpkg readme` |
| README の一覧にあって、入っていないものを入れる | `localcmdpkg readme install` |

`-n` を付けると確認だけになり、何も変更しません（`install`、`upgrade`、`remove`）。全オプションは `localcmdpkg help` で表示します。

`readme add` で作る欄には、配布元の URL も書かれます。公開するリポジトリでは、必要に応じて消してください。

## 知っておくこと

- **信頼できる配布元だけを登録してください。** 配布元のスクリプトが、そのまま自分の PC に入ります。
- 登録できる配布元は、PC ごとに 1 つです。
- 配布されるのは、push 済みのコミットだけです。
- 更新したファイルは、導入先のリポジトリでは未コミットの変更になります。コミットと push は各リポジトリで行ってください。
- `scan` が探すのは、一覧にあるファイルと同じ名前のファイルです。名前を変えたコピーは見つかりません。
- 改行が CRLF になっているだけのファイルは、変更とみなしません。
- 導入先の記録は `~/.local/share/localcmdpkg` に、PC ごとに保存します。

## テスト

```bash
bash tests/test_localcmdpkg.sh
```

一時フォルダの中だけで動き、実際の導入先や記録には触りません。

## ライセンス

MIT License
