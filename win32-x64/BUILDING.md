# @vivliostyle/qemu-win32-x64 ビルドドキュメント

## 背景

QEMU公式はWindows向けのプリビルドバイナリを提供していない。
唯一の実質的なWindows配布版はStefan Weil氏（https://qemu.weilnetz.de/）による個人メンテナンスのビルドである。

## Stefan Weil配布版の調査結果（2026-03-31時点）

### ソースコード

- リポジトリ: https://github.com/stweil/qemu (ブランチ `ar7`)
- upstream QEMUのmasterを追従する独自ブランチ
- 独自パッチ: CI設定、MinGWクロスコンパイル時の警告抑制等

### ビルド方法

**配布版は GitHub Actions ではなくローカルのMSYS2環境でビルドされている。**

根拠:
- GitHub Actionsの「Cross build for Windows」ワークフローは直近5回すべてfailure
  （GLib 2.54.3 < 要求 2.66.0 のバージョンエラー）
- にもかかわらず2026-03-24にインストーラがリリースされている
- リポジトリに `make-installers-all` スクリプトがあり、ローカルパス
  `/home/stefan/src/qemu/repo.or.cz/qemu/ar7/` を参照している
- このスクリプトは `PKG_CONFIG_PATH=/mingw64/lib/pkgconfig` を設定しており、
  これはMSYS2の標準パス

### GLib問題

- QEMU v9.1.0以降、GLib >= 2.66を要求（コミット 0d8caac904, 2024-04-18）
- Stefan WeilのaptリポジトリのMinGW GLibパッケージ（mingw64-x86-64-glib2.0）は
  バージョン2.54.3のまま更新されていない
- GitHub ActionsのCIはこの古いGLibしか使えないため壊れている
- 配布版はMSYS2の `/mingw64` にインストールされたGLib（2.82+）を使用してビルドされている

### CI vs 配布版の構成の違い

| 項目 | GitHub Actions (build.sh) | 配布版 (make-installers-all) |
|------|--------------------------|------------------------------|
| 実行環境 | Ubuntu (ubuntu-latest) | MSYS2 (ローカル) |
| GLibの出所 | Weilnetz aptリポジトリ (2.54.3) | MSYS2 /mingw64 (2.82+) |
| pkg-config | カスタムcrosswrapper | /mingw64/lib/pkgconfig |
| 状態 | 壊れている | 動作している |

## 本パッケージのビルド方針

Stefan Weilのローカルビルドと同様に、**MSYS2のMinGWパッケージをクロスコンパイル用
ライブラリとして使用する**。

具体的には、MSYS2の公式リポジトリ（https://repo.msys2.org/mingw/mingw64/）から
必要なパッケージのtarballをダウンロードし、devcontainer内の
`/opt/mingw64` に展開してpkg-configパスを設定する。

### 必要なMSYS2パッケージ

QEMUの最小ヘッドレスビルド（TCG + WHPX + SLiRP + virtfs）に必要:

- `mingw-w64-x86_64-glib2` — GLib (>= 2.66)
- `mingw-w64-x86_64-pixman` — ピクセル操作
- `mingw-w64-x86_64-libslirp` — ユーザーモードネットワーク
- `mingw-w64-x86_64-zlib` — 圧縮
- およびこれらの推移的依存

### configureフラグ

Stefan Weilの `make-installers-all` に準じる:

```bash
configure \
    --cross-prefix=x86_64-w64-mingw32- \
    --target-list=x86_64-softmmu \
    --without-default-features \
    --enable-tcg \
    --enable-whpx \
    --enable-slirp \
    --enable-pixman \
    --enable-attr \
    --enable-virtfs \
    --enable-tools \
    --enable-strip \
    --disable-guest-agent-msi \
    --disable-werror \
    --disable-docs \
    --extra-cflags="-idirafter /opt/mingw64/include" \
    --extra-ldflags="-L/opt/mingw64/lib"
```

### DLL収集

Windows版はRPATHが使えないため、すべての依存DLLを実行ファイルと同じ `bin/`
ディレクトリに配置する。収集元:

1. MinGWランタイム: `libgcc_s_seh-1.dll`, `libstdc++-6.dll`, `libwinpthread-1.dll`
2. MSYS2パッケージ: `/opt/mingw64/bin/*.dll`
3. `objdump -p qemu-system-x86_64.exe | grep "DLL Name"` で必要なDLLを特定

### WHPXヘッダ

MinGW-w64のmasterブランチから直接ダウンロード:
- `winhvemulation.h`
- `winhvplatform.h`
- `winhvplatformdefs.h`

ソース: https://sourceforge.net/p/mingw-w64/mingw-w64/ci/master/tree/mingw-w64-headers/include/
