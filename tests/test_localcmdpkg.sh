#!/usr/bin/env bash
# localcmdpkg のテスト。一時フォルダの中だけで動く。  使い方: bash test_localcmdpkg.sh
set -uo pipefail
HERE=$(cd "$(dirname "$0")/.." && pwd)
T=$(mktemp -d); T=$(cd "$T" && pwd -P); trap 'cd /; rm -rf "$T"' EXIT
export HOME=$T/home LOCALCMDPKG_HOME=$T/data LOCALCMDPKG_BIN=$T/home/bin
export GIT_CONFIG_NOSYSTEM=1 GIT_AUTHOR_NAME=t GIT_AUTHOR_EMAIL=t@example.com GIT_COMMITTER_NAME=t GIT_COMMITTER_EMAIL=t@example.com
mkdir -p "$HOME"
cd "$T" || exit 1   # 実行した場所のリポジトリを、init の候補として拾わないため
mkdir -p "$T/tool"; cp "$HERE/localcmdpkg" "$T/tool/testee"
P=$T/tool/testee P0=$T/tool/testee OK=0 NG=0
ok() { if eval "$2"; then OK=$((OK + 1)); else NG=$((NG + 1)); echo "NG: $1"; echo "$OUT" | sed 's/^/    /'; fi; }
run() { OUT=$(bash "$P" "$@" 2>&1); RC=$?; }
has() { [[ $OUT == *"$1"* ]]; }

SRC="$T/配布元 リポジトリ"; A="$T/repos/案件A_日本語 空白"; B="$T/repos/案件B[1]"; C="$T/repos/c"
git init -q "$SRC"; mkdir -p "$SRC/20261130_文字列QR"
printf '#!/bin/bash\necho v1\n' >"$SRC/tool.sh"
printf "#!/bin/bash\necho qr\n" >"$SRC/20261130_文字列QR/qr.sh"
printf 'x1\n' >"$SRC/m1"; printf 'y1\n' >"$SRC/m2"
cp "$P" "$SRC/localcmdpkg"
cat >"$SRC/localcmdpkg.catalog" <<'E'
# コメント
tool  | repo   | tool.sh                     | ツール
qr    | global | 20261130_文字列QR/qr.sh:qr  | 日本語パス
multi | repo   | m1, m2                      | 複数
localcmdpkg | global | localcmdpkg | 自身
E
git -C "$SRC" add -A; git -C "$SRC" commit -qm 1
# Windows の bash は [ ] を含むパスを変換せずに git へ渡すので、中に移動してから作る
for d in "$A" "$B" "$C"; do mkdir -p "$d" && (cd "$d" && git init -q); done

run list; ok "init 前はエラー" '[[ $RC -eq 1 ]] && has "init"'
run init "$SRC"; ok "init" '[[ $RC -eq 0 ]] && has "4 個"'
run init "$T/none"; ok "失敗した init は配布元を壊さない" '[[ $RC -eq 1 ]] && bash "$P" list >/dev/null'
cp -R "$SRC" "$T/配布元[2]"
OUT=$(LOCALCMDPKG_HOME=$T/data2 bash "$P" init "$T/配布元[2]" 2>&1 && LOCALCMDPKG_HOME=$T/data2 bash "$P" update 2>&1); RC=$?
ok "[ ] を含む配布元" '[[ $RC -eq 0 ]] && has "取り込みました"'
run init </dev/null; ok "候補がある init は入力なしなら登録しない" '[[ $RC -eq 1 ]] && has "配布元のリポジトリ: $SRC" && ! has "$SRC/" && has "登録しませんでした"'
cd "$SRC/20261130_文字列QR" || exit 1
OUT=$(echo n | LOCALCMDPKG_HOME=$T/data3 bash "$P" init 2>&1); RC=$?; ok "init 省略で n" '[[ $RC -eq 1 && ! -e $T/data3/source.git ]] && has "配布元のリポジトリ: $SRC"'
OUT=$(printf 'x\ny\n' | LOCALCMDPKG_HOME=$T/data3 bash "$P" init 2>&1); RC=$?; ok "init 省略で y（ほかの入力は聞き直す）" '[[ $RC -eq 0 && -d $T/data3/source.git ]]'
cd "$T" || exit 1
OUT=$(echo y | LOCALCMDPKG_HOME=$T/data4 bash "$SRC/localcmdpkg" init 2>&1); RC=$?; ok "init 省略: スクリプトのある場所から探す" '[[ $RC -eq 0 ]] && has "配布元のリポジトリ: $SRC"'
OUT=$(LOCALCMDPKG_HOME=$T/data5 bash "$P0" init </dev/null 2>&1); RC=$?; ok "init 省略で候補なし" '[[ $RC -eq 1 ]] && has "候補が見つかりません"'
run init "$C"; ok "一覧のないリポジトリは登録せず、今の配布元を残す" '[[ $RC -eq 1 ]] && bash "$P" list >/dev/null'
# リモートのあるリポジトリ
W="$T/手元"; git clone -q --bare "$SRC" "$T/サーバ.git"; git clone -q "$T/サーバ.git" "$W"
r() { OUT=$(cd "$W" && LOCALCMDPKG_HOME=$T/data6 bash "$P" "$@" 2>&1); RC=$?; }
r init <<<y; ok "init 省略: リモートを候補にする" '[[ $RC -eq 0 ]] && has "配布元のリポジトリ: $T/サーバ.git" && has "登録しました: $T/サーバ.git" && ! has "注意"'
(cd "$W" && echo '# w' >>tool.sh && git commit -qam w)
r init <<<y; ok "init: push していないコミットを知らせる" '[[ $RC -eq 0 ]] && has "注意: $W"'
r update; ok "update: push していないコミットを知らせる" '[[ $RC -eq 0 ]] && has "注意: $W"'
(cd "$W" && git push -q origin HEAD 2>/dev/null); r update; ok "push 後の update" '[[ $RC -eq 0 ]] && ! has "注意" && has " w"'
(cd "$W" && git config remote.origin.url ssh://git@example.invalid:2222/x/y.git)
r init <<<n; ok "init 省略: URL の表示" '[[ $RC -eq 1 ]] && has "配布元のリポジトリ: ssh://git@example.invalid:2222/x/y.git"'
mkdir -p "$A/下位"; cd "$A/下位" || exit 1
run install -n tool; ok "dry-run では作らない" '[[ $RC -eq 0 && ! -e $A/tool.sh ]]'
run install tool multi qr; ok "日本語・空白のパスに install" '[[ $RC -eq 0 && -x $A/tool.sh && -f $A/m2 && -x $HOME/bin/qr ]]'
ok "内容が一致" 'cmp -s "$A/tool.sh" "$SRC/tool.sh"'
run install tool; ok "再 install" 'has "すでに最新"'
run install nope; ok "ない名前" '[[ $RC -eq 1 ]] && has "見つかりません"'
cd "$T" || exit 1; run install tool; ok "リポジトリ外はエラー" '[[ $RC -eq 1 ]]'
run install --dir "$SRC" tool; ok "配布元には入れない" '[[ $RC -eq 1 ]] && has "配布元のリポジトリ自身"'
cd "$B" || exit 1; run install -n tool; ok "[ ] を含むリポジトリの中" '[[ $RC -eq 0 ]] && has "$B"'; cd "$T" || exit 1
run install --dir "$B" tool; ok "--dir" '[[ $RC -eq 0 && -f $B/tool.sh ]]'

# 手作業のコピー: 古い版 / 内容不明 / CRLF
cp "$SRC/tool.sh" "$C/tool.sh"; mkdir -p "$C/sub"; echo local >"$C/sub/tool.sh"
printf '#!/bin/bash\necho v2\n' >"$SRC/tool.sh"
run update; ok "未コミットは配布しない" 'has "更新できる導入先: 0 件"'
git -C "$SRC" commit -qam 2
printf '#!/bin/bash\r\necho v1\r\n' >"$B/tool.sh"
run update; ok "update は件数だけ" 'has "更新できる導入先: 2 件" && grep -q v1 "$A/tool.sh"'
run list; ok "list" 'has "更新あり  $A" && has "最新      $HOME/bin"'
run scan "$T"; ok "scan は登録しない" 'has "古い版    未登録  tool  $C" && has "内容不明  未登録  tool  $C/sub" && ! has "tool  $SRC"'
run scan "$T" --adopt; ok "adopt" '[[ $RC -eq 0 ]] && has "新しく登録したもの: 2 件" && grep -q local "$C/sub/tool.sh"'
run upgrade -n; ok "upgrade dry-run" 'grep -q v1 "$A/tool.sh"'
run upgrade; ok "一括 upgrade（内容不明は見送り）" '[[ $RC -eq 1 ]] && has "更新しました: 3 件" && grep -q v2 "$A/tool.sh" && cmp -s "$B/tool.sh" "$SRC/tool.sh" && grep -q v2 "$C/tool.sh" && grep -q local "$C/sub/tool.sh"'
run diff --dir "$C/sub" tool; ok "diff" 'has "-local" && has "+echo v2"'
run upgrade --force; ok "--force は控えを残す" '[[ $RC -eq 0 ]] && grep -q v2 "$C/sub/tool.sh" && grep -rq local "$LOCALCMDPKG_HOME/backup"'

# 構成の変更と一部の変更
sed -i 's/m1, m2 /m1, m3 /' "$SRC/localcmdpkg.catalog"; echo z >"$SRC/m3"; echo x2 >"$SRC/m1"; git -C "$SRC" add -A; git -C "$SRC" commit -qm 3
run update; echo edit >>"$A/m1"; run upgrade
ok "変更があればパッケージ全体を見送る" '[[ $RC -eq 1 && ! -e $A/m3 && -e $A/m2 ]]'
printf 'x1\n' >"$A/m1"; cd "$A" || exit 1; run upgrade --here multi
ok "ファイル構成の変更" '[[ $RC -eq 0 && -e $A/m3 && ! -e $A/m2 ]] && grep -q x2 "$A/m1"'

# --here の範囲
mkdir -p "$A/下位/深い" "$A/別リポ" && (cd "$A/別リポ" && git init -q)
run install --dir "$A/下位/深い" multi; run install --dir "$A/別リポ" multi; run install --dir "$B" multi
echo x3 >"$SRC/m1"; git -C "$SRC" commit -qam here; run update; cd "$A/下位" || exit 1; run upgrade --here multi
ok "--here はサブフォルダを含む" '[[ $RC -eq 0 ]] && has "更新しました: 2 件" && grep -q x3 "$A/m1" && grep -q x3 "$A/下位/深い/m1"'
ok "--here は別のリポジトリを含まない" 'grep -q x2 "$A/別リポ/m1" && grep -q x2 "$B/m1"'
cd "$T" || exit 1; run upgrade

# 自分自身の更新
cd "$T" || exit 1; run install localcmdpkg; echo '# new' >>"$SRC/localcmdpkg"; git -C "$SRC" commit -qam 4; P=$HOME/bin/localcmdpkg
run update; run upgrade; ok "自分自身を更新" '[[ $RC -eq 0 ]] && has "更新しました: 1 件" && tail -1 "$HOME/bin/localcmdpkg" | grep -q new'
run list; ok "更新後も動く" '[[ $RC -eq 0 ]]'

# 削除
echo mine >>"$B/tool.sh"; run remove --dir "$B" tool; ok "変更ありは削除しない" '[[ $RC -eq 1 && -f $B/tool.sh ]]'
run remove --dir "$C" tool; ok "remove" '[[ $RC -eq 0 && ! -e $C/tool.sh && -e $C/sub/tool.sh ]]'
run remove --dir "$C" tool; ok "未導入の remove" '[[ $RC -eq 1 ]]'
rm -rf "$C"; run upgrade; ok "消えた導入先を復活させない" 'has "飛ばします" && [[ ! -e $C ]]'
run prune; ok "prune" 'has "1 件"'
run remove --all --force tool; ok "remove --all" '[[ $RC -eq 0 && ! -e $A/tool.sh && ! -e $B/tool.sh ]] && grep -rq mine "$LOCALCMDPKG_HOME/backup"'
sed -i '/^qr/d' "$SRC/localcmdpkg.catalog"; git -C "$SRC" commit -qam 5; run update; run list; ok "配布終了の表示" 'has "配布終了"'
run remove -g qr; ok "配布終了でも remove できる" '[[ $RC -eq 0 && ! -e $HOME/bin/qr ]]'

# 管理の対象から外す
E="$T/repos/除外 テスト[1]"; mkdir -p "$E/公開/scripts" "$E/公開2"
printf '#!/bin/bash\necho v1\n' >"$E/公開/scripts/tool.sh"; cp "$E/公開/scripts/tool.sh" "$E/tool.sh"; cp "$E/tool.sh" "$E/公開2/"
export LOCALCMDPKG_HOME=$T/data8; run init "$SRC"; run scan "$E" --adopt
run exclude; ok "exclude: 一覧（なし）" '[[ $RC -eq 0 ]] && has "ありません"'
run exclude -n "$E/公開"; ok "exclude: dry-run" 'has "外れるもの: 1 件" && [[ ! -e $T/data8/excluded.txt ]]'
cd "$E" || exit 1; run exclude 公開/; ok "exclude: 相対パス、サブフォルダの記録も外す" '[[ $RC -eq 0 ]] && has "外したもの: 1 件"'; cd "$T" || exit 1
run exclude; ok "exclude: 一覧" '[[ $OUT == "$E/公開" ]]'
run exclude "$E/公開/scripts"; ok "exclude: 重複" 'has "すでに除外" && [[ $(grep -c "" "$T/data8/excluded.txt") -eq 1 ]]'
run scan "$E" --adopt; ok "scan --adopt で再登録しない" '[[ $RC -eq 0 ]] && has "新しく登録したもの: 0 件" && has "飛ばしたもの: 1 件"'
run upgrade; ok "upgrade は除外先を変えない（似た名前は対象）" 'grep -q v1 "$E/公開/scripts/tool.sh" && ! grep -q v1 "$E/tool.sh" && ! grep -q v1 "$E/公開2/tool.sh"'
run install --dir "$E/公開/scripts" tool; ok "除外先への install は断る" '[[ $RC -eq 1 ]] && has "外されています" && grep -q v1 "$E/公開/scripts/tool.sh"'
run remove --all tool; ok "remove --all は除外先を消さない" '[[ $RC -eq 0 && -f $E/公開/scripts/tool.sh && ! -e $E/tool.sh && ! -e $E/公開2/tool.sh ]]'
run include "$E/公開/scripts"; ok "include: 親が除外" '[[ $RC -eq 1 ]] && has "親のフォルダ"'
run include "$E/公開"; run scan "$E" --adopt; ok "include で戻せる" 'has "新しく登録したもの: 1 件"'
run include "$E/公開"; ok "include: 除外されていない" '[[ $RC -eq 1 ]]'
export LOCALCMDPKG_HOME=$T/data

# -n は確認だけとわかる表示をし、何も変えない
export LOCALCMDPKG_HOME=$T/data8
same() { [[ $(find "$T/data8" "$T/repos" "$HOME/bin" -type f ! -path '*/.git/*' ! -path '*.git/*' -exec cksum {} + | sort) == "$SNAP" ]]; }
SNAP=$(find "$T/data8" "$T/repos" "$HOME/bin" -type f ! -path '*/.git/*' ! -path '*.git/*' -exec cksum {} + | sort)
note() { has "何も変更していません" && [[ $RC -eq 0 ]] && same; }
run remove --all -n tool; ok "remove -n" 'note && has "削除の予定: tool" && has "削除の対象: 1 件" && ! has "削除: "'
run install -n --dir "$E" tool; ok "install -n" 'note && has "インストールの予定: tool" && has "インストールの対象: 1 件"'
run upgrade -n; ok "upgrade -n" 'note && has "更新の予定: tool" && has "更新の対象: 1 件"'
cp "$E/公開/scripts/tool.sh" "$E/公開2/tool.sh"; SNAP=$(find "$T/data8" "$T/repos" "$HOME/bin" -type f ! -path '*/.git/*' ! -path '*.git/*' -exec cksum {} + | sort)
run scan "$E" --adopt -n; ok "scan --adopt -n" 'note && has "登録の予定  tool" && has "新しく登録するもの: 1 件" && ! has "登録したもの"'
run exclude -n "$E/公開"; ok "exclude -n" 'note && has "記録から外す予定: tool"'
run prune -n; ok "prune -n" 'note && has "記録から外れるもの: 0 件"'
run init -n "$SRC"; ok "init -n は断る" '[[ $RC -eq 2 ]] && same'
run remove --all tool; ok "remove は件数を表示" '[[ $RC -eq 0 ]] && has "削除: tool" && has "削除しました: 1 件" && ! has "変更していません"'
export LOCALCMDPKG_HOME=$T/data

# README の欄
Q="$T/repos/説明 書"; mkdir -p "$Q/下" "$Q/空/x"; (cd "$Q" && git init -q); cd "$Q/下" || exit 1
rd() { OUT=$(bash "$P" readme "$@" 2>&1); RC=$?; }
LOCALCMDPKG_HOME=$T/data7; export LOCALCMDPKG_HOME; S7=$T/配布元7; git clone -q "$SRC" "$S7" 2>/dev/null
(cd "$S7" && printf 'tool | repo | tool.sh | ツール\nmulti | global | m1, m3 | 複|数\nlocalcmdpkg | global | localcmdpkg | 自身\n' >localcmdpkg.catalog && git add -A && git commit -qm 7); run init "$S7"
rd; ok "readme: README なし" '[[ $RC -eq 0 ]] && has "記載がありません"'
rd add -n tool; ok "readme add: dry-run" '[[ $RC -eq 0 && ! -e $Q/README.md ]]'
rd add tool multi; ok "readme add: README を作る" '[[ $RC -eq 0 ]] && grep -q "^# 説明 書$" "$Q/README.md" && grep -qF "| \`multi\` | \`m1\` | 複\\|数 |" "$Q/README.md"'
rd; ok "readme: 未導入" '[[ $RC -eq 1 ]] && has "未導入      tool" && has "未導入      multi"'
rd install </dev/null; ok "readme install: 確認なしでは入れない" '[[ $RC -eq 1 && ! -e $Q/tool.sh ]]'
rd install <<<y; ok "readme install" '[[ $RC -eq 0 && -f $Q/tool.sh && -f $HOME/bin/m1 ]]'
rd; ok "readme: すべて最新" '[[ $RC -eq 0 ]] && has "最新        tool  $Q" && has "最新        multi  $HOME/bin"'
rd install <<<y; ok "readme install: 足りないものなし" '[[ $RC -eq 0 ]] && has "足りないものはありません"'
rm "$Q/tool.sh"; run install -g tool; rd; ok "readme: PC 単位の導入も認める" '[[ $RC -eq 0 ]] && has "最新        tool  $HOME/bin"'
echo x >>"$HOME/bin/tool.sh"; rd; ok "readme: 変更あり" '[[ $RC -eq 1 ]] && has "変更あり    tool"'
cp "$Q/README.md" "$T/before"; rd add tool; ok "readme add: 変わらなければ書かない" 'has "変更はありません" && cmp -s "$T/before" "$Q/README.md"'
# CRLF・BOM・末尾の改行なし・手書きの内容
printf '\xef\xbb\xbf# 題\r\n\r\n本文 `x` \\n | a |' >"$Q/README.md"; cp "$Q/README.md" "$T/before"
rd add tool; ok "readme add: CRLF と BOM を保つ" '[[ $RC -eq 0 ]] && cmp -s "$T/before" <(head -c "$(wc -c <"$T/before")" "$Q/README.md") && [[ $(tr -cd "\r" <"$Q/README.md" | wc -c) -eq $(tr -cd "\n" <"$Q/README.md" | wc -c) ]]'
printf 'a\n<!-- localcmdpkg:begin -->\n手書き\n| 名前 | メモ |\n|---|---|\n| tool | 古い説明 |\n| unknown_x | 手書きの行 |\n\n続き\n<!-- localcmdpkg:end -->\n| tool | 欄の外 |' >"$Q/README.md"
rd add multi tool; ok "readme add: 手書きと欄の外を残す" 'diff "$Q/README.md" <(printf "a\n<!-- localcmdpkg:begin -->\n手書き\n| 名前 | メモ |\n|---|---|\n| \`tool\` | \`tool.sh\` | ツール |\n| unknown_x | 手書きの行 |\n| \`multi\` | \`m1\` | 複\\\\|数 |\n\n続き\n<!-- localcmdpkg:end -->\n| tool | 欄の外 |") >/dev/null'
rd; ok "readme: 一覧にない名前" '[[ $RC -eq 1 ]] && has "一覧にない  unknown_x"'
rd remove unknown_x tool; ok "readme remove" '[[ $RC -eq 0 ]] && ! grep -q unknown_x "$Q/README.md" && grep -q "欄の外" "$Q/README.md" && grep -q multi "$Q/README.md"'
rd remove tool; ok "readme remove: ない名前" '[[ $RC -eq 1 ]] && has "欄にありません"'
rd add nope; ok "readme add: 一覧にない名前は断る" '[[ $RC -eq 1 ]]'
bad() { printf "$1" >"$Q/README.md"; cp "$Q/README.md" "$T/before"; rd add tool; [[ $RC -eq 1 ]] && cmp -s "$T/before" "$Q/README.md"; }
ok "readme: 目印が壊れていれば触らない" 'bad "<!-- localcmdpkg:begin -->\nx\n" && bad "<!-- localcmdpkg:end -->\n<!-- localcmdpkg:begin -->\n"'
ok "readme: UTF-8 以外は触らない" 'bad "\x93\xfa\x96\x7b\n" && bad "\xff\xfea\x00\n\x00"'
rm "$Q/README.md"; echo x >"$Q/README.txt"; rd add tool; ok "readme: README.txt だけなら作らない" '[[ $RC -eq 1 && ! -e $Q/README.md ]]'
rm "$Q/README.txt"; git --git-dir="$T/data7/source.git" config remote.origin.url https://u:himitsu@example.invalid/x.git
rd add tool; ok "readme: 導入手順の URL にパスワードを書かない" 'grep -q "^URL=https://u@example.invalid/x.git$" "$Q/README.md" && ! grep -q himitsu "$Q/README.md"'
rd foo; ok "readme: 不明な指定" '[[ $RC -eq 2 ]]'
export LOCALCMDPKG_HOME=$T/data

# 不正な一覧
echo 'evil | repo | m1:../x | だめ' >>"$SRC/localcmdpkg.catalog"; git -C "$SRC" commit -qam 6; run update; run install --dir "$A" evil
ok "フォルダの外へは書かない" '[[ $RC -eq 1 && ! -e $T/repos/x ]]'
run install --dir; ok "引数不足" '[[ $RC -eq 2 ]]'
ok "一時ファイルが残らない" '[[ -z $(find "$T" -name "*localcmdpkg-tmp*") ]]'
echo "成功 $OK / 失敗 $NG"; [[ $NG -eq 0 ]]
