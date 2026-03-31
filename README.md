# qemu-npm-dist

Vivliostyle CLI の QEMU モードで使用する、プラットフォーム別の QEMU バイナリ配布パッケージ。

## パッケージ

| パッケージ | ホスト OS | アクセラレータ |
|---|---|---|
| `@vivliostyle/qemu-linux-x64` | Linux x64 | KVM, TCG |
| `@vivliostyle/qemu-win32-x64` | Windows x64 | WHPX, TCG |

すべてのパッケージは同一の QEMU v10.2.2 ソース（`qemu/` サブモジュール）からビルドされ、ゲストは常に x86_64 Linux。

## ビルド

各プラットフォームディレクトリに devcontainer が用意されている。

```bash
cd linux-x64  # or win32-x64
devcontainer build --workspace-folder .
timeout 10 devcontainer up --workspace-folder . || true
devcontainer exec --workspace-folder . bash -c "cd /workspaces/qemu-npm-dist/$(basename $(pwd)) && bash build.sh"
npm pack
```

Windows 向けのクロスコンパイルの詳細は `win32-x64/BUILDING.md` を参照。

## VM ディスクイメージの準備

QEMU モードでは、ブラウザの実行に必要なランタイム依存と自動起動の設定が焼き込まれた VM ディスクイメージ（qcow2）が必要。以下はクリーンな Debian 13 nocloud イメージからの構築手順。

### 1. ベースイメージの取得

https://cloud.debian.org/images/cloud/trixie/latest/ から `debian-13-nocloud-amd64.qcow2` をダウンロード。

### 2. 初回起動とパスワード設定

```bash
qemu-system-x86_64 \
  -enable-kvm \
  -hda debian-13-nocloud-amd64.qcow2 \
  -m 2G -smp 2 \
  -netdev user,id=net0 -device virtio-net-pci,netdev=net0 \
  -nographic
```

初回セットアップウィザードが表示される。タイムゾーンはスキップ可。root パスワードを設定する（スキップするとロックされログイン不能になる）。

### 3. APT ソースの設定

nocloud イメージのデフォルトでは `mirror+file://` を参照しており、パッケージが見つからない場合がある。直接のミラーに変更する:

```bash
cat > /etc/apt/sources.list.d/debian.sources << 'EOF'
Types: deb
URIs: http://deb.debian.org/debian
Suites: trixie trixie-updates trixie-backports
Components: main
Signed-By: /usr/share/keyrings/debian-archive-keyring.gpg

Types: deb
URIs: http://deb.debian.org/debian-security
Suites: trixie-security
Components: main
Signed-By: /usr/share/keyrings/debian-archive-keyring.gpg
EOF

apt-get update
```

### 4. ブラウザのランタイム依存のインストール

Chrome/Chromium/Firefox の実行に必要なライブラリをインストールする。依存一覧は Puppeteer がダウンロードする Chrome アーカイブに同梱された `deb.deps` に記載されている（`~/.cache/vivliostyle/browsers/chrome/<version>/chrome-linux64/deb.deps`）。

```bash
apt-get satisfy -y "$(paste -sd',' /path/to/deb.deps)"
```

ブラウザキャッシュを VM 内で参照するには、起動時に virtio-9p または VVFAT でホストディレクトリをマウントする。以下は VVFAT 経由でマウントして `deb.deps` を流し込む例:

```bash
# ホスト側
qemu-system-x86_64 \
  -enable-kvm \
  -hda debian-13-nocloud-amd64.qcow2 \
  -m 2G -smp 2 \
  -netdev user,id=net0 -device virtio-net-pci,netdev=net0 \
  -virtfs local,path=$HOME/.cache/vivliostyle/browsers,mount_tag=host_browsers,security_model=none,readonly=on \
  -nographic

# VM 内
mkdir -p /mnt/host
mount -t 9p -o trans=virtio,version=9p2000.L host_browsers /mnt/host
apt-get satisfy -y "$(paste -sd',' /mnt/host/chrome/linux-*/chrome-linux64/deb.deps)"
```

Firefox の追加依存は不要（Chrome の依存に GTK+3 が含まれており、Firefox の必須依存をカバーする。PulseAudio は CSS 組版には不要）。

### 5. フォントのインストール

```bash
apt-get install -y fonts-noto
```

### 6. GRUB の高速化

```bash
echo 'GRUB_TIMEOUT_STYLE=hidden' >> /etc/default/grub
echo 'GRUB_TIMEOUT=0' > /etc/default/grub.d/15_timeout.cfg
update-grub
```

注意: Debian cloud イメージでは `/etc/default/grub.d/15_timeout.cfg` が `GRUB_TIMEOUT=5` をハードコードしており、`/etc/default/grub` の設定を上書きする。`15_timeout.cfg` を直接変更する必要がある。

### 7. シリアルコンソールの自動ログイン

```bash
mkdir -p /etc/systemd/system/serial-getty@ttyS0.service.d
cat > /etc/systemd/system/serial-getty@ttyS0.service.d/autologin.conf << 'EOF'
[Service]
ExecStart=
ExecStart=-/sbin/agetty --autologin root --noclear %I 115200 linux
EOF
```

### 8. ブラウザ自動起動スクリプトの焼き込み

```bash
cat > /usr/local/bin/serve-browser.sh << 'SCRIPT'
#!/bin/bash
CDP_PORT=9222
PROXY_PORT=9223

BROWSER_PATH=$(cat /mnt/share/browser-path)

if echo "$BROWSER_PATH" | grep -q firefox; then
  $BROWSER_PATH --headless --no-sandbox --remote-debugging-port $CDP_PORT &
else
  $BROWSER_PATH --headless --no-sandbox --disable-gpu --remote-debugging-port=$CDP_PORT &
fi

while ! ss -tlnp | grep -q ":$CDP_PORT"; do sleep 0.5; done
socat TCP-LISTEN:$PROXY_PORT,bind=0.0.0.0,reuseaddr,fork TCP:127.0.0.1:$CDP_PORT &
wait
SCRIPT
chmod +x /usr/local/bin/serve-browser.sh
```

このスクリプトは:
- VVFAT でマウントされた `/mnt/share/browser-path` からブラウザのパスを読み取る
- Chrome/Firefox の引数の違いを吸収して起動する
- Chrome は `--remote-debugging-port` で CDP を `127.0.0.1` にのみバインドするため、socat で `0.0.0.0:9223` にプロキシする

### 9. systemd サービスの登録

```bash
cat > /etc/systemd/system/serve-browser.service << 'EOF'
[Unit]
Description=Serve browser via CDP
After=local-fs.target

[Service]
ExecStartPre=/bin/bash -c 'mkdir -p /mnt/share && for d in /dev/vdb1 /dev/vdb; do [ -b "$d" ] && mount -o ro "$d" /mnt/share && break; done'
ExecStart=/usr/local/bin/serve-browser.sh

[Install]
WantedBy=multi-user.target
EOF

systemctl daemon-reload
systemctl enable serve-browser.service
```

`ExecStartPre` で VVFAT デバイス（`/dev/vdb1`）を `/mnt/share` にマウントしてから `serve-browser.sh` を実行する。

### 10. シャットダウンと圧縮

```bash
poweroff
```

オプションで qcow2 を圧縮:

```bash
qemu-img convert -c -O qcow2 debian-13-nocloud-amd64.qcow2 debian-13-vivliostyle.qcow2
```

## ランタイムの動作

Vivliostyle CLI が QEMU モードで PDF をビルドする際の流れ:

```
ホスト (Vivliostyle CLI)
  │
  ├─ qemu-img create -b base.qcow2 overlay.qcow2  (エフェメラルオーバーレイ)
  ├─ ブラウザキャッシュ + browser-path を共有ディレクトリに配置
  │
  ├─ qemu-system-x86_64 起動
  │    -drive file=overlay.qcow2,if=virtio          (メインディスク)
  │    -drive file=fat:<共有ディレクトリ>,if=virtio  (VVFAT: ブラウザ共有)
  │    -netdev user,hostfwd=tcp::9223-:9223          (CDP ポート転送)
  │
  └─ ポーリングで CDP 待機 → puppeteer.connect()
                                 │
VM (Debian 13)                   │
  ├─ systemd: ExecStartPre で VVFAT マウント
  ├─ serve-browser.sh:
  │    Chrome 起動 (127.0.0.1:9222)
  │    socat プロキシ (0.0.0.0:9223 → 127.0.0.1:9222)
  │                                  │
  └──────────── CDP ────────────────┘

ホスト
  ├─ ページレンダリング + PDF 生成
  ├─ puppeteer.disconnect()
  ├─ QEMU 停止
  └─ オーバーレイ・共有ディレクトリ削除
```

VM はエフェメラルに扱い、毎回オーバーレイから起動するため状態を持たない。
