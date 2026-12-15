# 摩天楼 (Matenro) ユーザーマニュアル

摩天楼は、**MC6809 で OS-9 Level 2 を動かし、同じメモリに Z80 (CP/M-80) または 8088 (CP/M-86) をつないだ**マシンです。
OS-9 のコマンドから CP/M や MS-DOS のプログラムを、そのまま動かせます。3 つの形があります。

| 形 | 内容 | サブ CPU | 動かせるもの |
|---|---|---|---|
| **シミュレータ** (`./matenro`) | Linux (Debian 12) で動く C のプログラム | Z80 または 8088 | CP/M-80、CP/M-86、MS-DOS 1.25 / 2.0 |
| **FPGA 版 Tang Nano 20K** | 実機 (54 MHz)。OS-9 は SD カードから起動。HDMI の画面つき | Z80 と 8088 (OS-9 から `subsel` で切り替え) | CP/M-80、CP/M-86、MS-DOS 1.25 / 2.0、HDMI の文字・漢字・フレームバッファ、デモ |
| **FPGA 版 Tang Nano 9K** | 実機 (67.5 MHz)。OS-9 は SD カードから起動 | Z80 のみ | CP/M-80 (HI-TECH C、Turbo Pascal、ZEXDOC) |

**どれを使うか**: まず試すだけなら、シミュレータです (3 章)。実機なら **20K** をすすめます (CPU も画面も 9K より多い)。9K は Z80 だけで、HDMI がありません。章によって「20K」「9K」「FPGA 版」と書き分けています。**「FPGA 版」とだけ書いてあるときは、9K と 20K の両方です。**

設計の詳細は [DESIGN.md](DESIGN.md)、FPGA の詳細は [FPGA.md](FPGA.md) と [FPGA_RESOURCES.md](FPGA_RESOURCES.md)、クレジットは [../CREDITS.md](../CREDITS.md) にあります。
このマニュアルは「使う人」向けです。

---

## 1. 目次

1. [できること、できないこと](#2-できることできないこと)
2. [シミュレータを使う](#3-シミュレータを使う)
3. [FPGA 版 (Tang Nano 20K / 9K) を使う](#4-fpga-版-tang-nano-20k--9k-を使う)
4. [OS-9 の起動のあと](#5-os-9-の起動のあと)
5. [CP/M のプログラムを動かす (`cpm`)](#6-cpm-のプログラムを動かす-cpm)
6. [C で書く: `cpp80` と `cc80`、Turbo Pascal](#7-c-で書く-cpp80-と-cc80)  (68008 の C と Pascal は 6.11)
7. [`xrun` (サブ CPU に直接プログラムを渡す)](#8-xrun-サブ-cpu-に直接プログラムを渡す)
8. [SD カードのイメージを作る](#9-sd-カードのイメージを作る)
9. [FPGA のビットストリームを作る・書く](#10-fpga-のビットストリームを作る書く)
10. [困ったとき](#11-困ったとき)
11. [リファレンス](#12-リファレンス)

---

## 2. できることできないこと

**できること**

* OS-9 Level 2 のコマンドとアプリ (6809 側は sim09 と同じメモリマップ、物理 2MB、8KB × 8 ページの MMU)。
* `cpm ファイル` で、Z80 では CP/M-80 の `.COM`、8088 では CP/M-86 の `.CMD` を実行。コンソールとファイルは OS-9 のものを使います。
* **MC68008** (20K の `SUBS=z80_68k` のビルドと、シミュレータの `-sub 68008`): `cpm ファイル.68k` で CP/M-68K のプログラムを実行し、`cc68` で C、`pc68` で Pascal をコンパイルします (6.11)。
* `dos プログラム` で、8088 に **MS-DOS 1.25 / 2.0** を載せて、DOS のプログラム (`.COM` `.EXE`、バッチ、DOS の内部コマンド) を OS-9 のコマンドラインから動かす (6.8、6.9)。シミュレータでも、20K の実機でも動きます。
* 20K の実機では、HDMI の文字画面、漢字、320 × 240 · 256 色のフレームバッファに、6809、Z80、8088 から描く (6.8.2〜6.8.4、6.10 のデモ)。
* OS-9 で作ったツールと CP/M のツールを続けて使う: C のソースを OS-9 の `cpp80` に通し、CP/M-80 の HI-TECH C でコンパイルして動かす (`cc80`)。
* パイプ・リダイレクト: `list a.txt ! cpm filter ! ...` のように、CP/M のフィルタを OS-9 のパイプにつなげます。

**できないこと (主なもの)**

* CP/M の本物の CCP・BDOS・BIOS は動きません。OS-9 が BDOS の役をします (**BDOS レベルの互換**)。BIOS は、コンソール (CONST/CONIN/CONOUT) の入口だけを用意してあります (Turbo Pascal が使います)。BIOS のディスクの入口を呼ぶプログラム、ディスクのセクタを直接読むプログラムは動きません。
* ワイルドカードの名前変更、SYS とアーカイブの属性は未対応です。ドライブ B: 以降は `-m=` で対応づけたものだけ、ユーザ番号は OS-9 のサブディレクトリです。
* 同時に動くサブ CPU は 1 つです。
* **9K** に載っているのは Z80 だけです (8088 は 9K の FPGA に入りません)。したがって 9K では CP/M-86 も MS-DOS も動きません。HDMI の画面もありません。
* FPGA 版 (9K、20K とも) には、電池つきの時計 (RTC) と `/v0` (ホストのファイルを見せる機能) がありません。
* MS-DOS は、IBM PC のハードウェアそのものは持ちません。DOS の機能呼び出し (`INT 21h`) が中心のプログラムと、BIOS が代わりに答える一部の割り込み (画面の文字 `INT 10h`、キーボード `INT 16h`、時計 `INT 1Ah`。6.9) だけを使えます。CGA などのグラフィックを直接使うプログラムは、まだ動きません。

詳しい制約は [DESIGN.md の 12.4](DESIGN.md) を見てください。

---

## 3. シミュレータを使う

### 3.1 用意するもの

* Linux (Debian 12 で確認)、`gcc`、`make`、`python3`。テストには `nasm` も要ります。
* **`git clone` から始めるときは [SETUP.md](SETUP.md) を先に読んでください** (確認した環境と版、外部のものの入手、実行ファイルの違い)。
* [sim09](https://github.com/kaya-z/sim09) を `git clone` します (6809 のアセンブラ `tools/a09` と OS-9 のディスクイメージ `os9/` を、読み取り専用で使います)。

```sh
git clone https://github.com/kaya-z/sim09 ~/sim09
export A09=~/sim09/tools/a09
export OS9DIR=~/sim09/os9            # テスト用。FPGA のスクリプトは SIM09=~/sim09
make                                 # ./matenro ができる
make os9cmds                         # build/os9/ に cpm xrun reboot etime cpp80 cc80 (OS-9 のコマンド) ができる
```

テストは `make test` です (Z80 179 項目、8088 67 項目、統合テスト、OS-9 上の `cpm` など。`MATENRO_HTC` を設定すると HI-TECH C の試験も、`MATENRO_DOS_SRC` `MATENRO_DOS2_SRC` と `UASM` を設定すると MS-DOS の試験も走ります)。

### 3.2 すぐ試す

```sh
tools/try_cpm.sh            # Z80 (CP/M-80)
tools/try_cpm.sh 8088       # 8088 (CP/M-86)
```

OS-9 が起動するので、次のように打ちます。

```
OS9:chx /v0/cmds
OS9:chd /v0
OS9:cpm hello.com abc
Hello from CP/M-80 on the Z80
!
 ABC
```

`/v0` は、ホストの `$WORK/v0` (既定 `/tmp/matenro_try/v0`) を OS-9 に見せたディレクトリです。ここにホストで作った `.com` を置けば、OS-9 から見えます。
終了は **`Ctrl-]`** でモニタに入り、`q` です。

### 3.3 自分で起動する

```sh
./matenro -m 1M -sub z80 -rom $OS9DIR/os9v2.rom -0 OS9.dsk -1 WORK.dsk -v v0dir
```

| オプション | 意味 |
|---|---|
| `-sub z80\|8088` | サブ CPU を差し込む (Level 2 のみ) |
| `-m サイズ` | 6809 (OS-9) が使う RAM。`-m 1M` で下半分に閉じ込め、上半分がサブ CPU 用 (ドライバ `xlink` を使うなら付けない) |
| `-subclock Hz` | サブ CPU のクロック (既定: Z80 8MHz、8088 8MHz) |
| `-clock Hz` | 6809 のクロック (既定 2000000) |
| `-0 イメージ` `-1 イメージ` | ディスク `/d0` `/d1` (ディスクは書き換わるので、複製を使ってください) |
| `-v ディレクトリ` | ホストのディレクトリを `/v0` として見せる |
| `-max` | 実時間に合わせず全速で動かす |
| `-script ファイル` | `expect` / `send` / `sleep` / `quit` の行で端末を自動操作 |
| `-xt ファイル` `-xcon ファイル` | サブ CPU の命令トレース / デバッグコンソール |
| `-nomemtest` | 電源投入時のメモリ検査をしない |

全オプションは `./matenro -h` と [README.md](../README.md) にあります。

**ドライバを使う場合**: `-m` を付けずに起動し、OS-9 で `load xlink` `load x0` します。サブ CPU のメモリは OS-9 の空き RAM から借ります (FPGA 版と同じ使い方です)。

---

## 4. FPGA 版 (Tang Nano 20K / 9K) を使う

実機は 2 種類あります。**20K** は Z80 と 8088 の両方と HDMI を持ち、**9K** は Z80 だけです。手順はほとんど同じで、違うところを分けて書きます。

| | **Tang Nano 20K** | Tang Nano 9K |
|---|---|---|
| サブ CPU | Z80 と 8088 (`subsel` で切り替え) | Z80 のみ |
| システムクロック | 54 MHz (6809 は約 1.93 MHz、Z80 は 7.7 MHz、8088 は 7.7 MHz (CLK。MCL86 を CLK に合わせて直した版) ) | 67.5 MHz (6809 は 1.875 MHz、Z80 は 7.5 MHz) |
| メモリ (2 MB が OS-9 とサブ CPU の共有) | パッケージ内の SDRAM (8 MB。2 MB の上は漢字のデータと画面) | PSRAM 2 MB |
| 画面 | UART と、HDMI (文字 80 × 25、漢字、320 × 240 のフレームバッファ) | UART のみ |
| 使える CP/M・DOS | CP/M-80、CP/M-86、MS-DOS 1.25 / 2.0 | CP/M-80 |
| `load xlink` `load x0` | 要りません | 要ります (5 章) |
| ビットストリーム | `fpga/tn20k/build/boot/impl/pnr/matenro20k_boot.fs` | `fpga/tn9k/build/boot/impl/pnr/matenro_boot.fs` |
| `openFPGALoader` の `-b` | `tangnano20k` (版が古いと一覧にありません。後述) | `tangnano9k` |
| SD カードを作る | [9 章](#9-sd-カードのイメージを作る)の 20K の項 | 9 章 |
| 詳細 | [TN20K.md](TN20K.md) | [FPGA.md](FPGA.md) |

### 4.1 用意するもの

* **Tang Nano 20K または 9K** のボードと USB ケーブル (書き込みと、シリアルコンソールの両方に使います)。
* **microSD カード**と、ホストのカードリーダー。20K は、カードの `/d1` に 64 MB を使うので、**192 MB 以上**のものを使います。
* **20K で HDMI を使うとき**: HDMI ケーブルとモニタ (DVI の入力でもよい)。モニタの入力を、20K につないだ HDMI に切り替えておきます。
* ホストの Linux に `openFPGALoader`。シリアルは `screen` `minicom` `picocom` など。

### 4.2 SD カードを作る

カードには、OS-9 の `/d0` (ドライブ 0) と `/d1` (ドライブ 1) をまとめたイメージを書きます。作り方は [9 章](#9-sd-カードのイメージを作る)です。

```sh
sudo dd if=カードのイメージ of=/dev/sdX bs=1M conv=fsync     # sdX はカードの名前。全体が上書きされます
```

* 9K: `mkdisk_d1.sh` の 3 番目の引数に指定したファイル (9 章の例では `fpga/tn9k/build/matenro_card.img`。`/d1` が 64 MB なので約 192 MB)。
* 20K: `fpga/tn20k/build/matenro20k_card.img` (約 192 MB)。作り方は 9 章の「20K のカード」です。

**`sdX` を間違えると、別のディスクを壊します。** `lsblk` で、カードリーダーのデバイスであることを確かめてから書いてください。**9K のカードと 20K のカードは、`/d0` の中身が違います** (20K は OS-9 の起動 ROM の名前、`dos`、`subsel`、`gfx` などが入っています)。9K のカードを 20K に差しても OS-9 は起動しますが、20K のコマンドがありません。

### 4.3 ビットストリームを書く

作ったビットストリーム (作り方は [10 章](#10-fpga-のビットストリームを作る書く)) を、ボードに書きます。

```sh
# 9K
openFPGALoader -b tangnano9k -f fpga/tn9k/build/boot/impl/pnr/matenro_boot.fs     # フラッシュ (電源を切っても残る)
openFPGALoader -b tangnano9k    fpga/tn9k/build/boot/impl/pnr/matenro_boot.fs     # SRAM だけ (試すとき。電源を切ると消える)
openFPGALoader -b tangnano9k -r                                                   # ボードをリセット (フラッシュから読み直す)

# 20K
openFPGALoader -m fpga/tn20k/build/boot/impl/pnr/matenro20k_boot.fs      # SRAM だけ (電源を切ると消える。-b なし: 0.10.0 で確認)
openFPGALoader -f fpga/tn20k/build/boot/impl/pnr/matenro20k_boot.fs      # フラッシュ (電源を切っても残る。-b なし: 0.10.0 で確認)
```

* **9K は、フラッシュに書くと、電源を入れるたびに自動で読み込まれます。**
* **20K もフラッシュに書けます** (`-f`)。実機で、書いてから USB を抜き差しして電源を入れ直し、OS-9 がそのまま起動することを確かめました。**`-f` は、書いている間も終わっても何も表示せず、終了コード 0 で終わります** (異常ではありません)。SRAM に書く `-m` は、試すとき用です (電源を切ると消える)。
* `openFPGALoader` の版が古いと、`-b tangnano20k` が一覧にありません (筆者の版 0.10.0 は `cannot find board 'tangnano20k'` と出ます)。**その場合は `-b` を付けずに、`openFPGALoader -m ファイル` とします** (ボードを自動で見つけて、SRAM に書けることを確かめました)。新しい版の名前は `openFPGALoader --list-boards` で確かめてください。上のコマンドの `-b tangnano20k` は、名前のある版のためのものです。
* 書き込んだ直後の UART には、数文字の文字化けが出ることがあります。書き込みの雑音で、故障ではありません。

### 4.4 つなぐ

シリアルコンソールは **115200 bps、8N1、フロー制御なし**です。ボードの USB は 2 つのシリアルとして見え、Linux では `/dev/ttyUSB1` が JTAG、**`/dev/ttyUSB2` がコンソール**でした (番号は環境で変わります。`dmesg` で確認してください)。

```sh
picocom -b 115200 /dev/ttyUSB2
```

20K では、**HDMI のモニタにも同じ文字が出ます** (80 × 25 の画面。入力は UART のキーボードだけです)。

### 4.5 起動

電源を入れる (またはリセットする) と、次のように出ます。

```
YUKARI Semiconductor Devices                               ← クレジット (メモリ検査の前)
Matenro Memory >>>>>>>>>>>>>>>>>>>>>>>> OK 2048K        ← メモリの検査 (約 4.5 秒。>>> は緑)
NitrOS-9/6809 Level 2 V1.0.1
Tang Nano 20K                                              ← 9K では「Tang Nano 9K」
(C) 2014 The NitrOS-9 Project
(C) 2026 YUKARI Semiconductor Devices                      ← 20K のカードだけ
http://www.nitros9.org
Shell
OS9:
```

メモリ検査で食い違いが見つかると、`NG @アドレス` と出ます (そのまま起動は続けます)。起動から `OS9:` まで、全部で約 5 秒です。

**LED と S2 ボタン**: ボードの LED は 2 通りの表示を、ボタン **S2** (S1 はリセット) を押すたびに切り替えます。

| 表示 | LED0 | LED1 | LED2 | LED3 | LED4 | LED5 |
|---|---|---|---|---|---|---|
| **A** (起動時、リセットのあと) | 心拍 (点滅) | 動作中 (メモリの準備と消去が済んだ) | カードの準備ができた (失敗は点滅) | カードのアクセス中 | OS が起動した | 電源オフ |
| **B** (S2 を押す) | **Z80 が有効** (リセットが外れていて、止められていない: Z80 で `cpm` を動かしている間) | **20K だけ: 8088 が有効** (`subsel 8088` のとき。9K は消灯) | 消灯 | 消灯 | 消灯 | 消灯 |

リセット (S1)、`reboot`、電源投入では表示 A に戻ります。LED の割り当ては `fpga/tn9k/rtl/tn9k_top.v` と `fpga/tn20k/rtl/tn20k_top.v` の先頭にも書いてあります。

---

## 5. OS-9 の起動のあと

**Tang Nano 20K** では、最初に次の 1 行を打つだけです (ドライバは要りません)。

```
OS9:chx /d0/cmds        コマンドの場所を /d0/cmds にする
OS9:subsel z80          (または subsel 8088、68008 のビルドでは subsel 68008) 使うサブ CPU を選ぶ。電源を入れた直後は 2 番目の CPU (8088 または 68008) (6.8.1)
```

**Tang Nano 9K** (またはドライバを使うシミュレータ) では、最初に次の 3 行を打ちます。

```
OS9:chx /d0/cmds        コマンドの場所を /d0/cmds にする
OS9:load xlink          サブ CPU を扱うドライバ (Z80 のメモリを OS-9 の空き RAM から借ります: Z80 は 64KB、8088 は 256KB)
OS9:load x0             ドライバのデスクリプタ
OS9:chd /d1             カレントのデータディレクトリを /d1 に (HI-TECH C や ZEXDOC を置いた場所)
```

* `/d0` は OS-9 のシステムディスク (1MB、4096 セクタ、2 セクタ/クラスタ) で、`cmds` に `cpm` `xrun` `reboot` `etime` `duo` `cpp80` `cc80` と、sim09 のコマンド (`dir` `copy` `attr` `mdir` `mfree` など) があります。`/d0/hello.com` も入っています。**20K のカードには、さらに `dos` `subsel` `kanjild` `gfx`、デモ (`mand09` `ball09` `cube09`、`/d0/race` `demo2` `demo3` `show`)、MS-DOS 2.0 の一式 (`/d0/dos`)、CP/M-86 のテスト (`hello86.cmd` など) が入っています。**
* `/d1` は 2 つ目のディスク (512KB。64MB にもできる: 9 章) で、HI-TECH C、ZEXDOC などを置きます ([9 章](#9-sd-カードのイメージを作る))。**20K のカードの `/d1` は 64MB で、HDMI の漢字のデータ `kanji.bin`、SKK 辞書、MS-DOS の作業用イメージ (`dostmp.img`) の置き場所です。**
* `reboot` は機械を再起動します (電源を入れ直したのと同じ。FPGA 版は S1 を押したのと同じで、メモリ検査から SD からの読み込みまでやり直すので約 5 秒かかります。ディスクの内容はそのまま。開いたまま書いていないファイルの内容は失われます)。**20K は、再起動で漢字のデータが消えるので、日本語を出す前に `kanjild` をやり直します** (6.8.2)。
  シミュレータでは、RAM を消して ROM イメージを読み直します。
* `Error #216` は「ファイルまたはコマンドが見つからない」です。`chx` が合っているか、ファイル名を確かめてください。

---

## 6. CP/M のプログラムを動かす (`cpm`)

```
cpm [-b] [-d] [-k] [-p=ディレクトリ] [-m=ドライブ:ディレクトリ] ファイル [引数...]
```

| オプション | 意味 |
|---|---|
| (なし) | `ファイル` を探して開く。拡張子がなければ `.COM` (8088 は `.CMD`) を付けて探す |
| `-p=dir` | ファイルが現在のディレクトリになければ、`dir` も探す (読み出しだけ)。プログラム自身もここから探す。HI-TECH C の `crtcpm.obj` `libc.lib` を置いた場所を指すのに使う |
| `-m=B:/d1` | CP/M のドライブ B: を OS-9 のディレクトリ `/d1` に対応づける (A:〜P: のうち 4 つまで。何度でも書ける)。A: は何も書かなければカレントのデータディレクトリです |
| `-i=B:/d1/CPM2D00.IMG` | CP/M のドライブ B: を、FM-11 の CP/M の 2D ディスクイメージ (327,680 B の OS-9 のファイル) にする。ファイルは読み出し専用 (`cpm -i=B:/d1/a.img pip.com con:=b:x.txt`)。`-w` を `-i=` より前に付けると書ける (作る・書く・削除・名前変更・属性)。空のイメージは `python3 tools/cpmimg.py blank a.img`、一覧は `ls`、検査は `check`。`-m=` と同じドライブ番号は使えない |
| `-k` | コマンドテール (引数) を**大文字にしない** (CP/M の CCP は大文字にしますが、HI-TECH C は大文字小文字を区別します) |
| `-b` | 拡張子での判定をやめ、すべてのファイルをバイナリとして扱う |
| `-d` | BDOS の呼び出しと、開けなかったファイルの OS-9 のエラー番号を表示 |

### 6.1 例

```
OS9:cpm /d0/hello.com abc
Hello from CP/M-80 on the Z80
!
 ABC
```

`hello.com` は、コマンドテール (`0080h`) の引数を表示するテスト用のプログラムです。`abc` は CP/M の流儀で大文字 (`ABC`) になって渡ります (`-k` を付けると小文字のままです)。

### 6.2 ファイル

* ファイルは **OS-9 のカレントデータディレクトリ**のファイルそのものです (`chd` で変えられます)。CP/M のドライブ文字は無視されます。ファイル名は 8.3 で、大文字小文字は区別されません (作ったファイルの名前は大文字になります)。
* **テキストファイルは自動で変換されます**: 拡張子が `.C` `.H` `.I` `.AS` `.ASM` `.TXT` などのファイルは、OS-9 の行末 (CR) と CP/M の行末 (CR LF) とファイル末尾の `^Z` を相互に変換します。それ以外 (`.COM` `.OBJ` `.LIB` `.DAT` など) はバイナリのままです。`-b` で全部バイナリ扱いにできます。
* 128 バイトのレコード単位で読み書きします。
* プログラムが閉じずに終わったファイルは、終了時に閉じます。同じ名前のファイルを複数回開いても、OS-9 のパスは 1 つだけ使います (OS-9 のシステムメモリを節約するためです)。

### 6.3 コンソールとパイプ

* 標準入力・標準出力・標準エラーは、OS-9 のものです。
* `STDIN` `STDOUT` `STDERR` という名前のファイルは、OS-9 の標準入出力に結び付きます。CP/M のフィルタをパイプにつなげられます。

```
OS9:list a.txt ! cpm tcat                 tests/cpm/tcat.asm: STDIN を読んで STDOUT へ写す (OUT.TXT にも書く) CP/M-80 のフィルタ
```

* キーの有無を調べる BDOS (6 と 11) は、標準入力が**ファイルのとき**は「キーなし」を返します (手順ファイルを読み捨てないためです)。キーボードとパイプは通常どおりです。

### 6.4 止める

* プログラムは、BDOS 0 か `RET` (Z80) / `RETF` (8088) で終わります。
* `Ctrl-C` は `cpm` の待ち中には効きません (この OS-9 は、プロセスが端末を読むときにしか入力を見ません)。止まったときは、シミュレータなら `Ctrl-]` でモニタに入って `q`、FPGA 版ならボードのリセットです (S1 を押す。9K は `openFPGALoader -b tangnano9k -r` でもよい)。

### 6.4a 動作を確認した CP/M のプログラム

次の実物のプログラムを、**無変更で**動かしました (どれもこのリポジトリには入っていません。自分で用意してください)。

| プログラム | 確認したこと |
|---|---|
| `STAT` | ドライブと空き容量 (`A: R/W, Space: 3968k`)、ファイルの一覧 (`stat *.*`、`stat b:*.*`) |
| `ASM` + `LOAD` | 8080 のソースをアセンブルし (`asm hi`)、`.HEX` から `.COM` を作って (`load hi`)、動かす |
| `PIP` | ファイルのコピー、ワイルドカード (`pip b:=*.asm`)、コンソールへ (`pip con:=file`) |
| `ED` | 新しいファイルを作って保存し、開き直して編集する (`.BAK` ができる) |
| `DDT` | プログラムを読み込み、ダンプ・逆アセンブル・実行する |
| `MBASIC` 5.21 | 計算、プログラムの実行、`SAVE`/`LOAD` (トークン形式と ASCII)、`FILES`、ファイルの入出力 (`OPEN`/`PRINT#`/`INPUT#`)、`SYSTEM` |
| Turbo Pascal 3.0 | 7.3 節 |
| HI-TECH C 3.09 | 7.2 節 (`cc80`) |
| ZEXDOC | Z80 の命令試験 |

SD カードのイメージに入れるには、`CPM=<ディレクトリ>` を付けて `mkdisk.sh` を動かします (`/d0/cpm` に入ります)。使うときは次のようにします。

```
OS9:chd /d1
OS9:cpm -p=/d0/cpm stat.com
OS9:cpm -p=/d0/cpm mbasic.com
```

* ドライブ B: 以降は `-m=B:/d1/b` で OS-9 のディレクトリに対応づけます (`cpm -m=B:/d1/b -p=/d0/cpm pip.com b:=*.asm`)。ユーザ番号は、ドライブの下のサブディレクトリ `U1`〜`U15` です。
* MBASIC の `SAVE "X.BAS"` が書くトークン形式のファイルは、**そのまま (バイナリで)** 扱います。`.BAS` で先頭が FFh でない既存のファイルは、ASCII のテキストとして変換します。`SAVE "X.BAS",A` で**新しく**作った ASCII のファイルは、変換されません (CP/M の行末 CR LF と ^Z のまま)。
* 動かなかった/試していないもの: `SUBMIT` と `XSUB` (CCP の仕組みが要る)、`SYSGEN` `MOVCPM` `DSKMAINT` (BIOS のディスクの入口を直接使う)、WordStar。`^C` での中断はできません (この OS-9 の端末は割り込みとして扱いません)。

### 6.5 実行時間の目安 (9K の実機)

| 内容 | 時間 |
|---|---|
| `cpm hello.com` | 一瞬 |
| `cc80 -r hello.c` (HI-TECH C で 4 パス + リンク + 実行) | 約 81 秒 |
| ZEXDOC (Z80 の命令 67 項目) | 約 3 時間 4 分 (7.5MHz) |

シミュレータは全速で動かすと、同じ作業が数秒〜数十秒です。20K の Z80 は 7.7 MHz で、9K とほぼ同じ速さです。

### 6.6 時間を測る (`etime`)

`etime コマンド [引数…]` は、コマンドを動かして、かかった時間を出します。`-c` を付けると、サブ CPU (Z80) が実行したクロック数も出します。

```
OS9:etime -c cpm hello.com abc
Hello from CP/M-80 on the Z80
!
 ABC
Elapsed 0.142267 s
Sub CPU 230358 clocks (28 ms at 8000 kHz)
```

* 時間は、XLINK のマイクロ秒カウンタから読みます (OS-9 の時計は秒しか数えません)。FPGA 版はシステムクロックの実時間、シミュレータは 6809 の時間 (機械の時間) です。**71 分で一周します**。
* `-c` のクロック数は 32 ビットなので、7.5MHz では約 9.5 分で一周します。ミリ秒は クロック数 ÷ kHz です。
* シェルの組み込みコマンド (`chd` など) は測れません。`etime shell <手順ファイル` のように使います。終了ステータスはコマンドのものです。

---

### 6.7 二つの CPU で描く (`duo`)

```
duo [-1] [-z] [-n]
```

マンデルブロ集合の絵 (25 行 × 79 桁) を 6809 と Z80 が同時に計算して描くデモです。共通の行カウンタから行を一行ずつ取り、Z80 が idle なら次の行を渡し、Z80 が計算している間に 6809 が自分の行を計算します。Z80 のプログラム (`os9/duo/duoz80.asm`) は `duo` に組み込まれ、起動時に Z80 へ渡されます。Z80 は行の間は HALT で待ち、6809 のドアベルの割り込みで次の行を計算します。ドライバ (`load xlink`、`load x0`) があれば、6809 もドアベルの割り込みで起きます (なければ 1 tick ずつ眠ってフラグを見ます)。結果の行は共有 RAM から XLINK の窓で読み出します。両方とも固定小数点 (小数 8 ビット) なので、誰が計算した行でも絵は同じです。

絵は計算の後に書きます (Z80 の行はシアン、6809 の行は黄色)。最後に各 CPU が計算した行数と計算時間 (XLINK のマイクロ秒カウンタ) を出します。
色は ANSI のエスケープシーケンスで付けるので、解釈する端末にだけ出ます。シミュレータの端末では付きますが、実機では付きませんでした (原因は未調査)。色なしは `-n` です。

| オプション | 意味 |
|---|---|
| `-1` | 6809 だけで計算する (比較用) |
| `-z` | Z80 だけで計算する |
| `-n` | 色を付けない |
| `-i` | `/x0` (XLINK ドライバ) が処理したドアベルの割り込みの数も出す |

シミュレータでの例: 二つの CPU で 4.1 s (6809 が 17 行、Z80 が 8 行)、`-1` で 5.6 s、`-z` で 10.6 s。Z80 にかけ算命令がないので、Z80 一つでは 6809 の約半分の速さです。

### 6.8 MS-DOS 1.25 / 2.0 を 8088 で動かす (`dos`、シミュレータと Tang Nano 20K)

```
dos [-v=2 [-s=BIOS]] [-k=カーネル] -a=イメージ [-b=イメージ] [-c=イメージ] [-d=イメージ] [-p=プリンタ] [-i=補助入力] [-o=補助出力]
```

**シミュレータ** (`-sub 8088`) と **Tang Nano 20K** (`subsel 8088` のあと) で、MS-DOS 1.25 と 2.0 (カーネルと `COMMAND`) が動きます。**9K は 8088 が無いので動きません** (`dos` は「dos: the sub CPU is not an 8088」と出ます)。この節の説明は 1.25 を中心に書き、2.0 は節の後半、実行モードは 6.9 です。

> **20K の実機で使うとき**: カードの `/d0/dos` に、2.0 のカーネル `msdos.sys`、BIOS `bios2.bin`、ディスクイメージ `dosrun2.img` (`COMMAND.COM` と、6.9 の `HOSTIN` `HOSTOUT`)、試験のプログラム (`tbasic.com` `pctest.com` `keytest.com`) が入っています。使い方は、`chx /d0/cmds`、`subsel 8088`、`cd /d0/dos` のあと、6.9 の実行モード (`dos -v=2 -a=dosrun2.img -t=/d1/dostmp.img tbasic`) です。端末は UART (115200 bps) で、**HDMI の画面には DOS の文字は出ません** (`-w=1` を付けたときだけ出ます。6.9)。**`-a=` のイメージを DOS が直接書き換えるので、プロンプトを使う対話の起動は、イメージの複製に対して行ってください** (実機で確認: `copy dosrun2.img /d1/t.img` のあと `dos -v=2 -a=/d1/t.img`。日付と時刻を聞かれるので Enter を 2 回押すと `A>` が出て、`ver` `dir` が動き、`^]` で OS-9 に戻る)。
>
> カードの MS-DOS 2.0 の一式 (`msdos.sys` と `COMMAND.COM`) は、`fpga/tn20k/scripts/mkdisk.sh` が、Microsoft が公開したソースから作ります (9 章)。1.25 のカーネルは、20K のカードには入っていません (`tools/build_dosbin.sh` で作って、`-v` なしの `dos` で使うなら、自分で `/d1` に置きます)。

MS-DOS は Microsoft が公開したソース (`github.com/microsoft/MS-DOS`、MIT ライセンス) から、`tools/build_dosbin.sh` で組みます (MASM 互換のアセンブラ UASM が要ります。ソースもアセンブラもこのリポジトリには入っていません)。

```
MSDOS_SRC=.../MS-DOS/v1.25/source UASM=.../uasm tools/build_dosbin.sh dosbin      -> dosbin/msdos.sys dosbin/command.com
python3 tools/mkdosimg.py a.img 160 dosbin/command.com 他のファイル...            160 KB のディスクイメージ (320、360、8192 もある。360 は 2.0 用の 9 セクタ形式)
```

`msdos.sys` と `a.img` を OS-9 から見える場所に置き (シミュレータでは `-v` で見せたホストのディレクトリなど。20K では SD カードの `/d0` か `/d1`)、`dos -a=a.img` を実行します。A: の `COMMAND.COM` が読まれて、日付と時刻を聞かれ (Enter でそのまま)、プロンプト `A:` が出ます。`DIR`、`TYPE`、`COPY`、`DEL` と、イメージに入れた `.COM` のプログラム (`CHKDSK` など) が使えます。キーボードは DOS がそのまま受けます (OS-9 は端末の変換を止めます)。**DOS を終わるキーは `^]` (Ctrl-]) です。**ただし `^]` はシミュレータが「モニタに入るキー」でもあり、端末で対話的に使うと DOS に届かずモニタに入ります。**シミュレータでは、`matenro` に `-e 0x1c` (モニタに入るキーを `^\` に変える) を付けて起動してください** (20K の実機にはモニタがないので、このことは要りません。ただし、端末ソフトによっては `^]` を自分で使うので、送れないときは設定を確かめてください)。ディスクのイメージは OS-9 の普通のファイルで、DOS が書いた内容はそこに残ります。使えるメモリは 256 KB です。

* **日付と時刻**: `DATE` と `TIME` で変えられます。変えるのは DOS の時計だけで (OS-9 の時計とのずれを DOS が覚えます)、OS-9 の時計は変わりません。`dos` を終わると元に戻ります。
* **プリンタと補助ポート**: `-p=パス` を付けると、`PRN` (`COPY ファイル PRN` など) への出力がそのパスに追記されます。`-o=パス` は `AUX` への出力、`-i=パス` は `AUX` からの入力 (そのファイルの先頭から。終わりは `^Z`) です。パスはファイルでもデバイス (`/p` など) でもよく、ファイルがなければ作ります。付けなければ、出力は捨てて、入力はすぐ終わりになります。
* **実行ファイル**: Microsoft が公開した `bin` のうち、`EDLIN.COM` と `DEBUG.COM` が動きます (イメージに入れます)。`DEBUG` は PC DOS 用で、画面モードを `INT 10h` で問い合わせるので、BIOS がその最小の答えを返します。`BASIC.COM` は動きません (IBM PC 用の版で、起動しても何も出ません)。`FORMAT`、`DISKCOPY`、`MODE` などは試していません。

**MS-DOS 2.0** も動きます (`-v=2`)。BIOS は `tools/build_dosbin2.sh` で、カーネルと `COMMAND.COM` は公開された完成品を使います:

```
MSDOS2_SRC=.../MS-DOS/v2.0/source UASM=.../uasm tools/build_dosbin2.sh dos2bin     -> dos2bin/bios2.bin msdos.sys command.com
python3 tools/mkdosimg.py a.img 320 dos2bin/command.com 他のファイル...
dos -v=2 -a=a.img          (BIOS は bios2.bin、カーネルは msdos.sys がカレントのデータディレクトリにあること)
```

**20K では、2.0 (`-v=2`) を使います** (カードに入っているのは 2.0 です)。2.0 ではサブディレクトリ (`MKDIR`、`CD`)、`PRN`/`AUX`/`CON`、`EDLIN`、`DEBUG` が使えます (使い方と制限は 1.25 と同じ)。`CONFIG.SYS` はイメージに置けば `SYSINIT` が読みます (`FILES=` `BUFFERS=` など。知らない行は報告されます。`DEVICE=` でデバイスドライバも入れられます)。ディスクイメージは 160 KB、320 KB、360 KB、8 MB から起動できます。

詳しくは [DESIGN.md](DESIGN.md) の 18 章。

### 6.8.1 サブ CPU を切り替える (`subsel`)

```
subsel [z80|8088|68008]
```
サブ CPU が Z80 か 8088 (`SUBS=z80_68k` のビルドでは、Z80 か 68008) かを OS-9 の実行中に切り替えます (Tang Nano 20K の FPGA は両方のコアを持っています。シミュレータも同じレジスタを持ちます)。引数なしで今のサブ CPU を表示します。切り替えるとサブ CPU はリセットから始まるので、`cpm` や `dos` はそのあと実行します。9K の版 (Z80 だけ) では「サブ CPU は 1 つだけ」と出ます。

### 6.8.2 HDMI の漢字を読み込む (`kanjild`、Tang Nano 20K)

**電源を入れるたびに 1 回要ります** (`/d0/demo2` などの手順ファイルは、最初に `kanjild` を実行します)。漢字を出すには、そのあと `ESC % G` (UTF-8) を端末に送ります。

```
kanjild [ファイル]          既定: /d1/kanji.bin
```
20K の HDMI の画面に漢字を出すための字形のデータ (`kanji.bin`、185,856 バイト) を、SDRAM に読み込みます。電源を入れるたびに 1 回要ります (読み込むまでの漢字は〓で出ます)。日本語は UTF-8 で出します (`ESC % E` で EUC-JP、`ESC % S` で Shift_JIS)。漢字のレジスタ (`$FFC8`) がないマシン (9K、シミュレータ) では「no kanji register」と出ます。カードの `/d1/kanji.bin` は `fpga/tn20k/scripts/mkdisk.sh` が入れます。

### 6.8.3 HDMI のフレームバッファ (`gfx`、Tang Nano 20K)

```
gfx on | over | off | fill n | test | load ファイル | pal ファイル
gfx pix x y c | line x0 y0 x1 y1 c | rect x y w h c | box x y w h c | text x y fg bg 文字列
```
20K の HDMI に、320 × 240 画素 (1 画素 8 ビット、256 色のパレット) の絵を 2 倍にして出します。

* **表示**: `on` で絵、`over` で絵の上にコンソールの文字を重ね (文字の背景が黒のところは絵が見える)、`off` で文字画面。
* **HDMI ケーブルの確認**: `gfx status` は、モニタが接続されていれば `HDMI: a monitor is connected (HPD high)` と出し、そうでなければ警告 (`no HDMI cable`) を出して終了コード 1 で終わります。`gfx on` / `over` / `test` も、HPD が低いと警告を出します (表示の指示は実行します)。HPD は HDMI コネクタの 19 番ピン (FPGA のピン 26) で、モニタの電源が入っていて、ケーブルがつながっていて、**モニタの入力がこの HDMI に切り替わっている**ときに高くなります (入力が別になっているモニタは、HPD を低くします。実機で確認)。9K、シミュレータでは使えません。
* **全体**: `fill n` はバイト n で塗りつぶし、`test` は 3-3-2 の色のテスト画面、`load` は 76,800 バイトの生の画像 (1 画素 1 バイト) を読み込み、`pal` は 768 バイト (R、G、B × 256) をパレットに設定します。パレットがなければ、1 バイトが `rrrgggbb` の色です。
* **描画** (数は 10 進。色 c は 0〜255 のバイト。絵の外 (x が 0〜319、y が 0〜239 の外) は描きません):
  * `pix x y c`: 点。
  * `line x0 y0 x1 y1 c`: 線 (Bresenham。端を含む)。
  * `rect x y w h c`: 四角の枠 (幅 w、高さ h)。`box x y w h c`: 塗りつぶした四角。
  * `text x y fg bg 文字列`: 8 × 16 のフォント (HDMI の文字画面と同じ。ASCII の `$20`〜`$7E`) の文字を、(x, y) から右へ。点を fg、セルの残りを bg で描きます (透明にはできません)。右の端に 1 文字が入らなければ、そこで止めます。**シェルの特殊文字 (`!` `;` `#` `<` `>` など) は、文字列に使えません。**
* **速さ**: 窓 (XLINK) 経由で書くので、1 点が約 60 µs です (線は 1 本で数 ms〜十数 ms)。四角と文字は連続して書くので、速いです。
* **CPU の速さへの影響**: 絵を表示している間 (`gfx on` / `gfx over`) は、表示のための SDRAM の読み出しが CPU より先に取られるので、6809 の速さへの影響は、読み出しキャッシュを入れた今は見えません (`dhry` は絵ありでもなしでも 209 回/秒。連続読み出しだけのときは約 2.6%、その前は約 10%)。文字の画面と漢字の画面は影響しません。詳しくは [FPGA_RESOURCES.md](FPGA_RESOURCES.md) の 7.7。
* ないマシン (9K、シミュレータ) では「no frame buffer」と出ます。詳しくは [TN20K.md](TN20K.md) の 2.3。

### 6.8.4 CP/M と MS-DOS のプログラムからフレームバッファに描く (Tang Nano 20K)

Z80 の CP/M-80、8088 の CP/M-86 と MS-DOS のプログラムから、6.8.3 のフレームバッファに描けます。**描くのは 6809 (OS-9 の `cpm` と `dos`) です**: サブ CPU は、「何を描くか」を書いたブロックを渡して頼みます (CP/M の BDOS と同じ「代行型」)。点ごとに約 60 µs で、速さは `gfx` と同じです。

* **呼び出し**: CP/M-80: `LD C,112` / `LD DE,ブロック` / `CALL 5`。CP/M-86: `MOV CL,112` / `MOV DX,ブロック` / `INT 0E0h`。MS-DOS: `MOV BX,ブロック` / `INT 0E2h` (BIOS の割り込み。DOS 1.25 と 2.0 のどちらでも)。ブロックは**プログラム自身のセグメント (CP/M-80 は 64 KB の中) の中**にあります。
* **戻り値** (A / AL): 0 = 描いた、`FFh` = フレームバッファのないマシン (9K、シミュレータ)、`FEh` = 知らない操作。
* **ブロック**: 16 ビットのワード (**下位バイトが先**) が 7 つと、そのあとに文字列 (終わりは 0 のバイト、96 文字まで) です。

  | 位置 | 内容 |
  |---|---|
  | +0 | 操作: 1 点 / 2 線 / 3 四角の枠 / 4 塗りつぶした四角 / 5 文字 / 6 全体を塗る / 7 表示 / 8 パレット |
  | +2 +4 +6 +8 | w1 w2 w3 w4: 点は x y、線は x0 y0 x1 y1、四角は x y 幅 高さ、文字は x y、表示は w1 = 0 文字 / 1 絵 / 3 絵の上に文字、パレットは w1 = 番号 w2 w3 w4 = R G B |
  | +10 | c: 色のバイト (文字は点の色) |
  | +12 | bg: 文字のセルの残りの色 |
  | +14 | 文字列 (操作 5) |

* **例**: `tests/cpm/gdemo.asm` (CP/M-80)、`tests/cpm/gdemo86.asm` (CP/M-86)、`tests/dos/gdemo.asm` (MS-DOS)。どれも、箱、枠、線 2 本、点、文字を描いて、絵の上に文字を重ねます。CP/M-80 は `subsel z80` のあと `cpm gdemo.com`、CP/M-86 は `subsel 8088` のあと `cpm gdemo86.cmd`、MS-DOS は `subsel 8088` のあと `cd /d0/dos` して `dos -v=2 -a=dosrun2.img -t=/d1/dostmp.img gdemo` (カードの `/d0` に入っています)。
* **仕組み**: `cpm` は BDOS の関数 112 (`os9/cpm/cpmgfx.asm`)、`dos` は BIOS の割り込み E2h を要求の 30 番にして (`os9/dos/dos.asm` の `f_gfx`)、どちらも `os9/gfx/gfxlib.inc` の描画 (6.8.3 の `gfx` と同じコード) を呼びます。サブ CPU が直接 VRAM に書く経路は、まだありません。

**サブ CPU が直接書く** (操作 9、`map`): ブロックの `w1` (サブ CPU のメモリの 8KB のブロック。Z80 なら 0〜7、`$A000` は 5) を、`w2` (フレームバッファの 8KB のブロック、0〜9) に割り当てます。`w2` が `$FFFF` なら元のメモリに戻ります。割り当てたあとは、そのアドレスへの普通の書き込みと読み出しが、6809 を通さずにフレームバッファに届きます (`GCTL` のビット 2。物理ブロック `$70`〜`$7F`)。1 点は `$A000 + y*320 + x` のように (1 行 320 バイト、ブロックをまたぐので 2 つ以上割り当てます) 書けます。例: `tests/cpm/gdirect.asm` (`subsel z80` のあと `cpm gdirect.com`: `$A000` から 16KB に勾配を書いて、絵に切り替えます)。MS-DOS からも同じブロックを `INT 0E2h` で渡せます (`tests/dos/gdirect.asm`: `dos -v=2 -a=dosrun2.img -t=/d1/dostmp.img gdirect`)。CP/M-86 の例は `tests/cpm/gdirect86.asm` (セグメント `$A000`)。実機で確認しました (Z80、8088)。

### 6.9 DOS のアプリを OS-9 のコマンドラインから動かす (実行モード)

```
dos [-v=2] [-w=1] [-a=イメージ] [-t=作業用イメージ] プログラム [引数...]      例: dos -v=2 -a=dosrun2.img tbasic
```

**もっと簡単に**: `/d0/dos` に `msdos.sys`、`bios2.bin`、`dosrun2.img` があれば (20K のカードにはあります)、`dos [-w=1] プログラム 引数` だけで動きます。いまのディレクトリに無いカーネルと BIOS とイメージは `/d0/dos/` から探し、`-v` と `-a` が無い実行モードで `/d0/dos/dosrun2.img` があれば MS-DOS 2.0 を選びます。例: `chd /d1/work`、`dos copy in.txt out.txt`。(実機で確認しました。) 20K のカードは `/d0` が満杯なので、作業用のイメージ (`dostmp.img`、約 360KB) を `/d1` に作らせてください: `dos -t=/d1/dostmp.img ver` (指定しないと「cannot open the kernel or an image file」で止まります)。MS-DOS 2.0 の `pctest.com`・`ver`、Turbo Pascal 3.0 (`/d1/tpdos`、`-w=1`) の hello は、CLK に合わせた 8088 (2026-12-05) の実機で確認しました。

**`-w=1` (MS-DOS 2.0 だけ。Tang Nano 20K): IBM PC の文字画面で動かします。** 画面に直接書く DOS のプログラム (Turbo Pascal の IDE `TURBO.COM` など) のために、BIOS (`bios2.asm`) が、`B800:0000` の文字メモリ (80 × 25 マス、1 マスは文字と属性の 2 バイト) を持ち、`INT 10h` (00 モード、01 カーソルの形、02/03 カーソルの位置、06/07 スクロール、08 読み出し、09/0A 書き込み、0E ティッカ出力、0F モード) と DOS のコンソール出力を、そのメモリに書きます。キーボードの `INT 16h` (00 待つ、01 あるか、02 シフトの状態) と、時計の `INT 1Ah` (00 ティック数。55 ms 単位で進む。1 回目は 6809 の時刻と XLINK のマイクロ秒カウンタ、あとはマイクロ秒の経過から計算する) も BIOS にあります (Turbo Pascal が使う)。**矢印キーなどの拡張キー**は、端末の `ESC [ A` (上) `ESC [ B` `ESC [ C` `ESC [ D`、`ESC [ H` `ESC [ F`、`ESC [ 1 ~` … `6 ~` (Home、Ins、Del、End、PgUp、PgDn)、`ESC O P` … `S` (F1 〜 F4) を、`dos` (6809) が 20 ms 待って見分け、PC のスキャンコードにします (`INT 16h` AH=0 は AL=0、AH=スキャンコード。DOS のコンソール入力は 0 のあとにスキャンコード)。続きがなければ、ESC (1Bh) のままです。HDMI の文字画面が、そのメモリを読んで (`hdmi_pctext.v`、約 20 ms ごと。PC の色を端末の色に変える)、カーソルは BIOS が 6809 に伝えます (要求 31)。その間、OS-9 のコンソールの出力は、HDMI の画面には出ません (UART には出ます)。`dos` が終わると、文字画面は消去されて、OS-9 のものに戻ります。`-w=2` は、メモリだけ (HDMI のレジスタがない機械やシミュレータでの試験用: `tests/dos/pctest.asm`)。**Turbo Pascal 3.0 の IDE** (`TURBO.COM`、`TURBO.MSG` を、あるディレクトリに置いて、そこで): `cd /d1/tpdos`、`dos -v=2 -k=/d0/dos/msdos.sys -s=/d0/dos/bios2.bin -w=1 -a=/d0/dos/dosrun2.img -t=/d1/dostmp.img turbo` (カーネルと BIOS は、カレントのディレクトリから探すので、別の場所にあるときは `-k=`、`-s=` で指す)。起動して、`Include error messages (Y/N)?` に `n`、メニューで `e` (編集)、`Ctrl-K D` (編集の終了)、`r` (実行) などです。キーは、OS-9 のコンソール (UART) から入ります。

`cpm hello.com abc` のように、**DOS のプログラムを OS-9 のコマンドラインから実行**します。`-` で始まらない最初の語から行末までが、DOS に渡すコマンドです (`.COM` や `.EXE`、`COPY` のような `COMMAND` の内部コマンドも、バッチファイルも書けます。`%` は使えません)。

本物の MS-DOS (1.25 または 2.0) を起動して、**カレントの OS-9 ディレクトリのファイルを DOS のディスクに出し入れ**します。

1. `dos` が、`-a=` のイメージ (既定は `dosrun.img`) を `dostmp.img` に写します (元のイメージは変わりません)。**空きの少ないディスクでは `-t=/d1/dostmp.img` のように、作業用イメージの置き場所を指定します** (2.0 のイメージは 360 KB。FPGA のカードの `/d0` には置けません)。
2. DOS が起動し、`dos` が日付と時刻の質問に Enter で答え、`HOSTIN` と `RUNJOB` を打ち込みます。`HOSTIN` が OS-9 のカレントディレクトリのファイルを DOS のディスクに写し、`RUNJOB.BAT` (コマンドと `HOSTOUT`) を作ります。
3. コマンドが走ります。プログラムは普通にキーボードを使えます。
4. `HOSTOUT` が DOS のディスクのファイル (ルートディレクトリ) を OS-9 のカレントディレクトリに書き戻し、DOS を終わります。`dostmp.img` は消えます。

* **イメージ**: `dosrun.img` (1.25、160 KB) と `dosrun2.img` (2.0、360 KB) を `tools/build_dosrun.sh OUTDIR DOSBIN DOS2BIN` で作ります (`COMMAND.COM` に `HOSTIN.COM` と `HOSTOUT.COM` を足したもの)。`DOSBIN` と `DOS2BIN` は `tools/build_dosbin.sh` / `tools/build_dosbin2.sh` の出力ディレクトリです。`msdos.sys` (2.0 は `bios2.bin` も) はカレントディレクトリに置きます (6.8 と同じ)。
* **ファイル名**: DOS の 8.3 の名前になれるものだけが写されます (OS-9 の名前は大文字にされます)。OS-9 のディレクトリ、`.IMG` のファイル、`COMMAND.COM`、`HOSTIN.COM`、`HOSTOUT.COM`、`RUNJOB.BAT`、`MSDOS.SYS`、`BIOS2.BIN` は写しません。書き戻すとき、同じ名前 (大文字小文字を問わない) の OS-9 のファイルは置き換え、新しいファイルは小文字の名前で作ります。**DOS のサブディレクトリは書き戻しません。**
* **中身**: バイト単位でそのまま写します (改行の変換はしません。OS-9 のテキストは LF、DOS のテキストは CR LF です)。DOS のディスクは 360 KB (1.25 は 160 KB) なので、ディレクトリのファイルが多いと `HOSTIN: the disk is full` と出ます。
* **画面**: DOS の起動から `HOSTIN` までの出力は隠します。そのあとの `A>RUNJOB`、コマンドの行、`A>HOSTOUT` は見えます。
* **終わりかた**: コマンドが終わると自動で OS-9 に戻ります。途中で終わりたいときは `^]` です (6.8)。シミュレータの端末では `matenro -e 0x1c` で起動してください (`^]` がシミュレータのモニタに取られるため)。
* **遅さ**: 起動のたびにイメージを写して (160 KB〜360 KB)、ファイルを写します。
* **20K の実機での例** (`chx /d0/cmds`、`subsel 8088`、`cd /d0/dos` のあと): `dos -v=2 -a=dosrun2.img -t=/d1/dostmp.img tbasic` (Tiny BASIC。`RUN` で計算し、`bye` で OS-9 に戻る)。`dostmp.img` は 360 KB で `/d0` に置けないので、`-t=/d1/dostmp.img` で `/d1` に置きます (置き場所がないと `HOSTIN: the disk is full` と出ます)。**カーネルと BIOS (`msdos.sys` `bios2.bin`) は、カレントのディレクトリ (`/d0/dos`) から探します** (別の場所なら `-k=` `-s=`)。見つからないと `dos: cannot open the kernel or an image file` (Error #001) と出ます。

詳しくは [DESIGN.md](DESIGN.md) の 18.9。

### 6.10 20K のデモ: 8088 と 6809 で HDMI に描く

Tang Nano 20K の HDMI (320 × 240、256 色) に、8088 と 6809 が一緒に描く 3 つのデモと、それを順に見せる `show` が SD カードの `/d0` にあります。HDMI を接続して、モニタの入力を切り替えておきます。実行は `chd /d0` のあと、次のとおりです。`kanjild` (日本語のタイトルに要る) は、手順ファイルの中で実行します。

| ファイル | 内容 | 時間 |
|---|---|---|
| `shell <race` | **マンデルブロ競演**: 8088 が画面の上半分を真ん中から上へ、6809 (`mand09`) が下半分を真ん中から下へ描く (同じ仕事量)。終わると各 CPU の所要時間 (8088 が約 1.7 倍速い) を画面に出し、8 秒そのまま表示する | 約 2 分 |
| `shell <race68` | **マンデルブロ競演 (68008)**: `race` の 8088 を MC68008 (FX68K、7.714 MHz) に替えたもの。68008 (`mand68.bin`、`demo/mand68.s`) が上半分、6809 (`mand09`) が下半分を描く。絵も仕事量も `race` と同じ (画素は 8088 版と全部一致)。画面のタイトルと時間の文字は「68008」になる (`mand09` が `XID` で選ぶ)。20K の `z80_68k` ビルドで使う | 約 2 分 |
| `shell <demo2` | **星空とボール**: 8088 が星 128 個を 3 層の速さで流し、6809 (`ball09`) が影つきのボールを跳ねさせる。タイトルは日本語で、文字画面に出る。キーで終了 | キーまで |
| `shell <demo3` | **3D ワイヤーフレーム**: 8088 (`cube88.bin`) が立方体を回し、遠近法で投影して 12 本の辺をブレゼンハム線で描く (約 21 フレーム/秒)。6809 (`cube09`) は 1 秒ごとにフレーム数を読み、FPS を文字画面に出す。キーで終了 | キーまで |
| `shell <show` | 上の 3 つを順に (星空と立方体は 25 秒ずつ)。最後に `gfx off` で文字画面に戻る | 約 3 分 |

* **終わったあと**は `gfx off` で文字画面に戻します (`show` は自分で戻します)。`ball09 r 秒数`、`cube09 r 秒数` は、秒数で止まります (0 または省略はキーまで)。
* **仕組み** (どれも同じ形):
  1. `xxx09 s` (6809): パレット、黒で塗る、絵と文字を重ねて表示 (`GCTL`)、8088 のメモリの 8KB ブロック (`$50` から) を、絵の先頭のブロックに割り当てる (`g_run` の操作 9。8088 は `A000h` の 64 KB に直接書ける)。
  2. `xrun -l=400 xxx88.bin` (8088): 素の 8088 のプログラムを読み込んで起動する (DOS なし。起動は即座)。プログラムは、画素 0 (命令) を見て、**253 でマンデルブロのスタート、254 で止まる**。
  3. `xxx09 r` (6809): 日本語のタイトルを出し、描き、キーか時間で終わる。終わるとき画素 0 に 254 を書いて 8088 を止める。
* **8088 と 6809 の同期** は、絵の画素を使う: 画素 0 が命令、画素 1・2 が 8088 のフレーム数 (立方体)、マンデルブロの行 0 の最後の画素 (319, 0) が 8088 の終了 (最初は 255 で塗ってある)。
* **注意すること** (作ったときに見つけた):
  * **`dos` (DOS 2.0) を `&` で背景に回すと、起動が極端に遅くなり、入力も乱れた。** DOS の起動中は、`dos` が XLINK の窓 (`XIDX`/`XDAT`) をずっと使うので、6809 の別のプロセスが窓を使うと壊れる (割り込みを止めた短い使い方でも)。素の 8088 のプログラムを `xrun` で起動する方式にした。
  * **手順ファイル (`shell <file`) の中の背景プロセスは、標準入力がそのファイル**になる。キーを調べるときは `/term` を開く (`SS.Ready` を標準入力で調べると、すぐ「キーあり」になって終わる)。
  * **文字画面は 25 行**。改行が多いとタイトルがスクロールで消える。タイトルは、デモが動き出す直前に、1 回で出す (あとのシェルのメッセージで流れてしまう)。
  * **漢字**: `kanjild` のあと `ESC % G` (UTF-8) を出す。HCTL のビット 0 (漢字が読み込み済み) は、描画の共通処理 `g_probe` が消していたので、直した (今は保つ)。
  * ちらつきを減らすには、新しい絵を先に描いて、古い絵のはみ出しだけを消す (ボール)。辺ごとに「古い辺を消してから新しい辺」を続ける (立方体)。
* **ファイル**: `demo/mand88.asm` `demo/stars88.asm` `demo/cube88.asm` (8088)、`demo/mand68.s` (68008)、`os9/demo/mand09.asm` `ball09.asm` `cube09.asm` (6809)。カードには `fpga/tn20k/scripts/mkdisk.sh` が入れる (`race`、`demo2`、`demo3`、`show`、`*.bin`、`/d0/cmds` の `mand09` `ball09` `cube09`)。

### 6.11 MC68008 と CP/M-68K (`cpm`、`cc68`、`pc68`)

**用意**: 20K の実機は、`SUBS=z80_68k` で作ったビットストリーム (10.2) と、`cpm` `cc68` `pc68` を入れた `/d0`、`/d1/cpm68k` `/d1/pascal` を入れた `/d1` が要ります (9.2)。シミュレータは、68000 のコア (Musashi、MIT) が要ります: `git clone https://github.com/kstenerud/Musashi private/musashi_dl/src` のあと `make` (自動で付きます)。`./matenro -sub 68008 ...` で起動します。

**プログラムを動かす**

```
OS9:subsel 68008                       (68008 のビルドの既定。確かめるだけ)
OS9:cpm hello68r.68k                   CP/M-68K の実行ファイル (.68k)
Hello, CP/M-68K!
```

`.68k` は、CP/M-68K の形式 (ヘッダ `$601A`、再配置あり・なし) です。再配置つきのファイルは、ベースページ (`$400`) の次の `$500` に置いて動かします (CP/M-68K の標準の配置。`$500` 固定で作った絶対形式のプログラムも動きます)。BIOS の直接呼び出し (`TRAP #3`) も使えます (例: `cpm F83.68K` で 68000 Forth 83。`F83.68K` は同梱していません)。非連続配置 (`$601B`) は読めません。拡張子の無い名前は、`.68K`、次に `.REL` を探します (BDOS 47 の連鎖で、そのまま使えます)。ファイルとコンソールは、CP/M-80 や CP/M-86 と同じように、OS-9 のものです。BDOS 47 (連鎖)、50 (BIOS 直接: コンソール、IOBYTE)、59 (プログラム読み込み)、61 (例外ベクタ)、62、63 (TPA) が使えます。例外は、`Exception nn at user address aaaaaaaa. Aborted.` と出て終わります。**Z80 に `.68K` を渡すと、`subsel 68008` を案内して終わります。**

**C を書く (`cc68`)**: CP/M-68K 1.3 の Alcyon C です。

```
OS9:chd /d1/cpm68k
OS9:cc68 hello                         hello.c から hello.68k まで (cp68 c068 c168 as68 lo68 を順に)
cc68: done
OS9:cpm hello.68k
Hello from C on the MC68008
```

途中の工程でファイルができないと、`cc68: failed at the step 3` のように、どの工程か言って止まります。成功すると、途中のファイルを消します。**Alcyon C の癖**: `long` を `int` の変数で割った余りは、商が 16 ビットを超えると間違います (long の変数にコピーして使う)。`printf` に精度 (`%.4ld`) はありません。

**Pascal を書く (`pc68`)**: Pascal/MT+ 3.3 (Digital Research) です。

```
OS9:chd /d1/pascal
OS9:pc68 test1                         test1.pas から test1.68k まで (コンパイラのルートとオーバレイ、リンク)
pc68: done
OS9:cpm test1.68k
This is just a test
```

**アセンブラ**: ホストでは、binutils-m68k-linux-gnu を使います (`tools/asm68k.sh FILE.s OUT.bin [アドレス]`)。`.68k` にするのは `tools/mk68k.py` (再配置なし) と `tools/mk68kr.py` (再配置あり)、まとめては `tools/mkcpm68.sh` です。

**速さ**: 800 桁の円周率 (`bench/pi800`) は、68008 が約 95 秒で、Z80 の約 10 倍、8088 の約 4 倍です (コンパイラが違うので、目安です。[bench/pi800/README.md](../bench/pi800/README.md))。

## 7. C で書く: `cpp80` と `cc80`

### 7.1 `cpp80` (C のプリプロセッサ)

OS-9 の 6809 のアセンブラで書いた、プリプロセッサです。

```
cpp80 [-Dname[=値]] [-Idir] [-oファイル] file.c
```

`#include` (4 段まで)、`#define` (引数あり/なし)、`#undef`、`#if` `#ifdef` `#ifndef` `#elif` `#else` `#endif`、`#error`、`#`(文字列化) と `##`(連結、関数形式マクロの中)、式 (`defined` `?:` 論理・ビット・比較・シフト・四則) に対応します。`-o` を付けなければ標準出力に出ます。

### 7.2 `cc80` (OS-9 の cpp80 → CP/M-80 の C コンパイラ)

```
cc80 [-s] [-c] [-r] [-k] [-v] [-lf] [-t=dir] [-Dname[=値]] [-Idir] file.c
```

`cpp80` で展開し (途中のファイルは、拡張子 `.i` のテキストです)、HI-TECH C 3.09 の各パス (`p1` `cgen` `zas` `linq`) を `cpm` で Z80 に動かして、`file.com` を作ります。

| オプション | 意味 |
|---|---|
| `-r` | できた `.com` をすぐ実行する |
| `-s` `-c` | `.as` / `.obj` で止める |
| `-k` | 途中のファイル (`.i` `.p1` `.as` `.obj`) を残す |
| `-v` | 実行するコマンドを表示する |
| `-lf` | 浮動小数点のライブラリ `libf.lib` をリンクする (HI-TECH C の `-LF` と同じ)。`float` の計算や `%f` の `printf` を使うときに要ります。コードの中に `float` の計算があれば (`fladd` `flmul` `aitof` などを呼んでいれば) **自動で付きます** |
| `-t=dir` | コンパイラのある場所 (既定 `/v0/htc`。FPGA 版では `-t=/d1/htc`) |
| `-D` `-I` | `cpp80` に渡す |

```
OS9:chd /d1
OS9:cc80 -t=/d1/htc -r hello.c
Hello from Hi-Tech C on CP/M
```

**HI-TECH C はこのリポジトリに入っていません。** 配布元 <https://github.com/agn453/HI-TECH-Z80-C> から自分で取得し、`P1.COM` `CGEN.COM` `ZAS.COM` `LINQ.COM` `CRTCPM.OBJ` `LIBC.LIB` `LIBF.LIB` とヘッダ (`*.H`) を、`-t` で指すディレクトリに置いてください。ライセンスは HI-TECH のものに従います。

手順ファイル (`shell <ファイル`) の中から `cc80` を続けて呼ぶこともできます。

---

### 7.3 Turbo Pascal 3.0 (CP/M-80)

Turbo Pascal 3.01A for CP/M-80 が動きます。**このリポジトリには入っていません** (ライセンス)。`TURBO.COM` `TURBO.MSG` `TURBO.OVR` (と、端末の設定に使う `TINST.COM` `TINST.DTA` `TINST.MSG`) を自分で用意してください。

**1. 端末の設定** (最初の 1 回だけ。付属の `TURBO.COM` は別の端末向けです): `TINST` で ANSI を選びます。

```
OS9:cpm tinst.com
  S                      画面の設定
  6                      端末の番号 (6 = ANSI) と Enter
  N                      定義は変更しない
  8                      CPU の周波数 (MHz。待ち時間の調整に使うだけ) と Enter
  Q                      終了 (ここで TURBO.COM に書かれます)
```

**2. 使う**: ソースのあるディレクトリで `TURBO.COM` を動かします (`TURBO.MSG` と `TURBO.OVR` は `-p=dir` で探せる場所に)。

```
OS9:chd /d1
OS9:cpm -p=/d1/tp /d1/tp/turbo.com
Include error messages (Y/N)? N
```

メニューのキーは、`W` 作業ファイル (`hello` と入力)、`E` 編集 (`^KD` で保存して抜ける)、`C` コンパイル、`R` 実行、`S` 保存 (古いファイルは `.BAK` になります)、`D` ディレクトリ、`Q` 終了、`O` コンパイラのオプションです。
オプションで `Com-file` を選んでコンパイルすると、`HELLO.COM` ができて、`cpm hello.com` で単独で動きます。

* `.PAS` と `.INC` はテキストファイルとして扱います (OS-9 の CR と CP/M の CR LF を変換します)。
* TP は端末をプログラムで直接動かすので、動いている間は端末が生入力になります (エコーなし、`^C` が効かない)。`Q` で終わると元に戻ります。
* 試験: `MATENRO_TP=<TURBO.COM のあるディレクトリ> python3 tests/matenro_test.py`。
* SD カードのイメージに入れる: `TP=<ディレクトリ>` を指定して `mkdisk_d1.sh` を動かすと、`/d1/tp` に ANSI 用に設定した TP が入り、`/d1/hello.pas` も入ります (9 章)。

---

### 7.4 OS-9 のプログラムから BDOS を呼ぶ (`bdos`)

6809 のアセンブラで書く OS-9 のプログラムは、`bdos` というサブルーチンモジュールで、CP/M の BDOS を**関数番号で**呼べます (Z80 は使いません。FCB やバッファは、プログラム自身のメモリに置きます)。使い方は `os9/bdos/bdos.d` に、動く例は `bdostest` (SD にも入っています) にあります。

```
OS9:chx /d0/cmds
OS9:load bdos
OS9:bdostest
BDOS lib: BDOS 9
!BDOS LIB OK
```

* 呼ぶ前に `load bdos` します。
* 作業領域 (`BDOSSZ` = 2500 バイト) は、呼び出し側が用意します。関数番号 `$FF` で初期化、`$FE` で終了 (開いたファイルを閉じる) を呼びます。
* 詳しくは [DESIGN.md](DESIGN.md) の 16 章です。

---

## 8. `xrun` (サブ CPU に直接プログラムを渡す)

CP/M ではなく、素のプログラムをサブ CPU に載せて走らせ、メールボックスで答えを受け取るコマンドです (主にテスト用)。

```
xrun [-l=16進アドレス] ファイル [n]
```

```
OS9:chx /v0/cmds
OS9:xrun /v0/sumz80.bin 100        Z80 に 100 を渡す → 1+2+...+100 = 5050 = $13BA
reply: BA 13 00 00
```

---

## 9. SD カードのイメージを作る

カードは、先頭にドライブ 0、**128MB の位置**にドライブ 1 を置いた生のイメージです (9K も 20K も同じ形)。

| ファイル (`fpga/tn9k/build/` `fpga/tn20k/build/`、git には入れない) | 内容 |
|---|---|
| `matenro_l2.dsk` (9K)、`matenro20k_l2.dsk` (20K) (1MB、4096 セクタ) | `/d0`: OS-9 Level 2 のブート、コマンド (`cpm` `xrun` `reboot` `etime` `xlink` `x0` `cpp80` `cc80` ほか、20K はさらに `dos` `subsel` `kanjild` `gfx` とデモ)、`hello.com`。20K は `/d0/dos` に MS-DOS 2.0 の一式 |
| `matenro_d1.dsk` (9K。既定は **64MB**) | `/d1`: HI-TECH C (`/d1/htc`)、`zexdoc.com` `zexall.com`、`zexdoc8.com` `zexall8.com` (8 項目目だけ)、`bstress.com` (リンクの負荷試験)、`demo.c` `mandel.c` (浮動小数点) `hello.c`、`TP=` を指定したときは Turbo Pascal (`/d1/tp`) と `hello.pas` |
| `matenro_card.img` (9K)、`matenro20k_card.img` (20K) (約 192MB) | `/d0` と `/d1` を置くべき位置に置いたカード全体。20K は `/d1` に、さらに漢字のデータ `kanji.bin`、SKK 辞書 `skk.dic`、(用意すれば) MS-DOS 版の Turbo Pascal (`/d1/tpdos`) が入る |

### 9.1 9K のカード

```sh
# /d0 (OS-9 とコマンド): sim09 のイメージに Matenro のコマンドを入れる
fpga/tn9k/scripts/mkdisk.sh fpga/tn9k/build/matenro_l2.dsk

# /d1 とカード全体: HTC と ZEX を指定して作る
HTC=<HI-TECH C のディレクトリ> ZEX=<zexdoc.com と zexall.com のディレクトリ> \
  TP=<Turbo Pascal のディレクトリ (TURBO.COM TURBO.MSG TURBO.OVR TINST.*。省いてもよい)> \
  fpga/tn9k/scripts/mkdisk_d1.sh fpga/tn9k/build/matenro_l2.dsk fpga/tn9k/build/matenro_d1.dsk fpga/tn9k/build/matenro_card.img
```

### 9.2 20K のカード

20K のカードは、**9K のカード全体 (9.1 の `matenro_card.img`、`/d1` が 64 MB のもの) の先頭の 1 MB (`/d0`) を、20K 用に差し替えて**作ります。ですから、先に 9.1 を済ませておきます (HTC と ZEX が要ります)。

```sh
MSDOS2_SRC=<MS-DOS の v2.0/source のディレクトリ> UASM=<uasm の実行ファイル> \
  fpga/tn20k/scripts/mkdisk.sh fpga/tn20k/build/matenro20k_l2.dsk \
    fpga/tn9k/build/matenro_card.img fpga/tn20k/build/matenro20k_card.img
```

* `MSDOS2_SRC` と `UASM` は**必須**です (MS-DOS 2.0 の BIOS の組み立てに使います。入手は [SETUP.md](SETUP.md) の「外部のもの」)。ほかに、`make os9cmds` で作る OS-9 のコマンドと、`nasm`、`python3`、`./matenro` (`make`) が要ります。
* 漢字のデータは、sim09 の `fpga/tn9k/images/kanji.bin` (既定。`KANJI_BIN=` で変えられます) を `/d1/kanji.bin` に入れます。
* SKK 辞書 (`jwp` 用) は、`SKK-JISYO.L` (`apt install skkdic`、`SKKJISYO=` で場所を指定) があれば作って `/d1/skk.dic` に入れます (無くても、カードはできます)。
* MS-DOS 版の Turbo Pascal は、`TPDIR=<TURBO.COM と TURBO.MSG のあるディレクトリ>` があれば `/d1/tpdos` に入れます (リポジトリには入っていません)。
* 第 2・第 3 引数を省くと、`/d0` だけ (`matenro20k_l2.dsk`) ができます。`/d0` だけを書き直すなら `sudo dd if=fpga/tn20k/build/matenro20k_l2.dsk of=/dev/sdX bs=1M count=1 conv=fsync` です (`/d1` は変わりません)。
* **C と Pascal と pi800 (68008 用)**: `tools/cpm68k_d1.sh D1.dsk` が、`/d1` のイメージ (カードから `dd if=/dev/sdX of=d1.dsk bs=1M skip=128 count=64` で読み出したもの) に `/d1/cpm68k` (Alcyon C と、記号表 `AS68SYMB.DAT`)、`/d1/pascal` (Pascal/MT+ 3.3) を入れ、シミュレータで `hello.c` と `test1.pas` を通します (CP/M-68K 1.3 と Pascal/MT+ は `private/CPM68K` に置きます: [CREDITS.md](../CREDITS.md))。`bench/pi800/mkbench.sh OUTDIR D1.dsk` が、そこに `/d1/bench` (4 つの CPU の pi800) を足します。書き込みは `sudo dd if=D1.dsk of=/dev/sdX bs=1M seek=128 conv=fsync` (**書く前に `lsblk` でカードのデバイス名を確かめてください**)。
* **`/d0` の空きは少ないです** (できあがりで `free /d0` は約 212 セクタ。MS-DOS の作業用イメージは 360 KB で、`/d0` に置けません。`dos` の `-t=/d1/dostmp.img` で `/d1` に置きます)。実行中に `Error #216` が何十行も出ますが、コマンドを入れる前に古いファイルを `del` しているためで、無害です。上の手順 (9K のカード全体を土台に、MS-DOS のソースと UASM を指定) は、通して実行し、192 MB のカードのイメージができることを確かめました (カードに書いての起動までは、この手順では確かめていません。ビットストリームを書いて動かした実機のカードは、同じスクリプトで作ったものです)。

### 9.3 注意

* sim09 は、このリポジトリと同じ階層 (`../sim09`) にあれば、指定は要りません (別の場所なら `SIM09=<sim09 の場所>`)。
* HI-TECH C、ZEXDOC/ZEXALL、Turbo Pascal、MS-DOS のソースは、**このリポジトリに入っていません**。ZEXDOC は Frank D. Cringle の Z80 命令試験 (Yaze 付属、GPL v2) です。
* `/d1` は**既定で 64MB** (`D1SECTORS=262144`) です。512KB の `/d1` (`D1SECTORS=2048`) にもできますが、**空きは 130 セクタしかありません** (1 セクタの割り当て表の限界)。`cc80 -r` は、できた `.COM` を残すので、使い終えたら `del` で消してください。満杯になると `cc80` は `cpm: a write failed (disk full)` で止まります。`/d0` は 4096 セクタ (2 セクタ/クラスタ) で、空きは 9K のカードで約 1900 セクタです (20K は `dos` などが入るので少なくなります。`free /d0` で確かめてください)。
* 割り当て表は 1 セクタに収まらなくなり (64MB で 128 セクタ)、OS-9 の RBF は複数セクタの表を扱えます (255 セクタまで)。カード全体は 128MB (ドライブ 1 の位置) + 64MB = 192MB になるので、**192MB 以上のカード**に書きます。
* 古い 512KB の `/d1` のファイルを、新しい 64MB のボリュームへ移すには `fpga/tn9k/scripts/bigd1.sh` を使います (`tools/mkrbf.py` が空のボリュームを作り、シミュレータが `copy` で移します。属性も同じ)。HTC や ZEX がなくてもできます:

  ```sh
  D0=fpga/tn9k/build/matenro_l2.dsk CARD=fpga/tn9k/build/matenro_card_big.img \
    fpga/tn9k/scripts/bigd1.sh fpga/tn9k/build/matenro_d1_old.dsk fpga/tn9k/build/matenro_d1.dsk
  ```
* 大きな `/d1` の最初の割り当てが、大きなファイル (たとえば `copy /d0@ …`) だと、1 回だけ `Media Full` (エラー 248) で失敗します (次は通ります)。sim09 の元のボリュームでも同じで、小さなファイルを先に作れば出ません。
* 書き込みは [4.2](#42-sd-カードを作る) の `dd` です。
* `/d1` のファイルには `attr -s` を付けてあります。`s` 属性 (単一ユーザ) が付いていると、同じファイルを 2 回開けず、HI-TECH のリンカが `libc.lib: Can't open` で止まります。

---

## 10. FPGA のビットストリームを作る・書く

### 10.1 用意するもの

* **Gowin IDE** (`/usr/local/IDE` など。`gw_sh` を使います。ライセンスは Gowin のものに従います)。**注意: スクリプトは、筆者の環境の Gowin IDE V1.9.11.03 Education (Linux) に特化していて、ほかの版や環境では確認していません。結果 (Fmax、LUT 数) も、その版での値で、ほかの環境ではタイミングが通らないことがあります。環境変数 `GOWIN_IDE` で場所を変えられます。詳しくは [SETUP.md の 7 章](SETUP.md#7-gowin-ide-について-注意)。**
* **TV80** (Z80 の Verilog コア、Guy Hutchison / MIT): <https://github.com/hutch31/tv80> の `rtl/core/` にある `tv80s.v` `tv80_core.v` `tv80_mcode.v` `tv80_alu.v` `tv80_reg.v`。リポジトリには入っていません。
* sim09 (`SIM09=` で場所を指定。`../sim09` にあれば省けます)。
* 20K のビットストリームにも、TV80 (Z80 のコア) が要ります (9K と同じ。20K は Z80 と 8088 の両方を載せます)。8088 のコア (MCL86) は、リポジトリの `fpga/tn20k/rtl/` に入っています。
* 20K の HDMI の回路は、sim09 の `fpga/tn9k/rtl` のものを読みます (コピーしません)。

### 10.2 作る

```sh
# 9K
TV80=<TV80 のファイルのあるディレクトリ> SIM09=<sim09 の場所> fpga/tn9k/scripts/build.sh boot
# 結果: fpga/tn9k/build/boot/impl/pnr/matenro_boot.fs

# 20K
TV80=<TV80 のファイルのあるディレクトリ> SIM09=<sim09 の場所> fpga/tn20k/scripts/build.sh boot
# 結果: fpga/tn20k/build/boot/impl/pnr/matenro20k_boot.fs
```

| 環境変数 | 意味 |
|---|---|
| `MEMTEST=0` | 起動時のメモリ検査を入れない (既定は入れる) |
| `HDMI=0` `KANJI=0` | **20K**: HDMI の回路、漢字の回路を省く (既定は入れる) |
| `SUBS=8088` | **20K**: 8088 だけにする (既定は Z80 と 8088 の両方) |
| `SUBS=z80_68k` | **20K**: Z80 と **MC68008** (8088 の代わり)。既定のコアは **FX68K** (`private/fx68k` に要る: `git clone https://github.com/ijor/fx68k`。`tools/mk_fx68k.py` が変える)。システムクロックは既定の 54 MHz で、68008 は 54 ÷ 7 = 7.714 MHz (`CLKMHZ=67.5` は HDMI の絵に横線が出るので使わない)。`CORE68=ao68000` で、ao68000 (`private/ao68000`) の版も作れます。例: `SUBS=z80_68k TAG=_fx68k fpga/tn20k/scripts/build.sh boot`。試験用の ROM は `xltest68` (`build.sh xltest68`) |
| `CLKMHZ=54\|60\|67.5` | **20K**: システムクロック (既定 54。60 は余裕が小さく、67.5 は通りません) |
| `WDOG=1 TAG=_wd` | **診断ビルド** ([10.4](#104-診断ビルド))。出力は `build/boot_wd/` |
| `PLACE=n` | 配置の設定 (タイミングが通らないとき、別の値を試す) |
| `GOWIN_IDE=dir` | Gowin IDE の場所 |

**作ったら必ず**、`impl/pnr/matenro_boot_tr_content.html` の `Total Negative Slack Summary` が全部 0 であることを確かめてください (負の値があると、67.5MHz で正しく動かないことがあります)。配置配線の結果は、RTL を少し変えただけで変わります。`build.sh` は、制約のエラーでは「ビットストリームは新しくない」と止まります。

資源は、9K は Logic の 92% (CLS 96%、ほぼ満杯) で、67.5 MHz を満たします。20K は、Z80 + 8088 + HDMI + フレームバッファで Logic の約 62% で、54 MHz を満たします。**どちらも余裕は小さいです** ([FPGA_RESOURCES.md](FPGA_RESOURCES.md))。

### 10.3 書く

[4.3](#43-ビットストリームを書く) のとおりです。まず SRAM だけに書いて動作を確かめ、よければ `-f` でフラッシュに書くのが安全です (20K は、筆者は SRAM だけを使っています)。

### 10.4 診断ビルド

ボードが無反応になったとき、何が止まっているかを調べるための版です (`WDOG=1`。**9K のビルドだけ**にあります)。LUT が約 5% 増えるので、普段は使いません。

* 6809 が約 1 秒以上止まると、UART に 31ms ごとに状態の 1 行が出ます。
* ホストから **`0x1F` を 3 回送る**と、いつでも同じ行を出します (**`0x1E` を 3 回** で戻ります。コンソールは止まります)。

行の形式は `PPPP SSSS AA BB XXXX YYYY UUUU CC DD ssss pppp aaaa ff` (6809 の PC、S、A、B、X、Y、U、CC、DP、止めている要因、Z80 の最後の命令フェッチのアドレス、Z80 のアドレスバス、Z80 のフラグ) で、詳しくは [FPGA.md の 9.3](FPGA.md) です。

---

## 11. 困ったとき

| 症状 | 原因と対処 |
|---|---|
| `Error #216` | コマンド/ファイルが見つからない。`chx /d0/cmds`、ファイル名、`chd` を確かめる |
| `cpm: no Z80 or 8088 sub CPU` | シミュレータを `-sub z80` で起動していない、または 9K で `load xlink` `load x0` をしていない |
| `dos: the sub CPU is not an 8088` | 20K で `subsel 8088` をしていない (電源を入れた直後は 8088 ですが、`subsel z80` のあとは Z80 です)。9K は 8088 が無いので `dos` を使えません |
| `cpm` が `.CMD` を断る / `subsel 8088` と案内される | Z80 のまま CP/M-86 の `.CMD` を動かそうとした。`subsel 8088` で切り替える (20K) |
| `dos: cannot open the kernel or an image file` (Error #001) | `msdos.sys` `bios2.bin` がカレントのディレクトリにない、または `-a=` のイメージがない。20K では `cd /d0/dos` するか、`-k=` `-s=` `-a=` で指す |
| `HOSTIN: the disk is full` | MS-DOS の作業用イメージ (`dostmp.img`、360 KB) の置き場所がない。`-t=/d1/dostmp.img` で `/d1` に置く (6.9)。前回の `dostmp.img` が残っていたら `del` する |
| HDMI に何も映らない / 漢字が〓になる | 20K: モニタの入力がこの HDMI になっているか (`gfx status`)、`kanjild` をしたか (電源を入れるたびに要る)、`ESC % G` を出したか (6.8.2、6.8.3) |
| `libc.lib: Can't open` | ファイルに `s` 属性が付いている (`attr libc.lib -s` で外す)、または HI-TECH のファイルが `-t` のディレクトリに無い |
| `Not enough memory to run.` | OS-9 のシステムメモリが足りない。`load` したモジュールや、開いたままのパスを減らす。シェルの子プロセスを重ねすぎない |
| 起動時に何も出ない | シリアルのデバイス番号 (`/dev/ttyUSB2`) とボーレート (115200) を確かめる。ログを取るソフトは、ボードをリセットする**前に**起動しておく |
| 起動時に `NG @アドレス` | PSRAM に異常。ボードの接触や個体を疑う |
| 長い実行のあと止まる | `Ctrl-C` は効きません。診断ビルドで状態を取る ([10.4](#104-診断ビルド))、またはリセット |
| ボードの USB が見えなくなる | ケーブル、USB ポート、給電を確かめる (実機で 1 度あった)。見えなくなると、実行中のプログラムの経過が分からなくなる |

---

## 12. リファレンス

### 12.1 クロックとメモリ

| | シミュレータ | Tang Nano 20K | Tang Nano 9K |
|---|---|---|---|
| システムクロック | | 54 MHz | 67.5 MHz |
| 6809 | 2MHz (既定) | 約 1.93MHz (54MHz ÷ 28) | 1.875MHz (67.5MHz ÷ 36) |
| Z80 | 8MHz (既定) | 7.7MHz (54MHz ÷ 7) | 7.5MHz (67.5MHz ÷ 9) |
| 8088 | 8MHz | 7.7MHz (54MHz ÷ 7。以前は 4.9MHz (÷ 11) だが、MCL86 のタイミングが CLK ではなくコアクロックで決まっていて、実効は約 2.7MHz だった。2026-12-05 に直した) | なし |
| RAM | 物理 2MB を共有 | SDRAM の 2MB を共有 (上は漢字と画面) | PSRAM 2MB を共有 |
| 画面 | 端末 | UART と HDMI | UART |
| OS-9 | `-rom os9v2.rom` + ディスク | SD から起動 | SD から起動 |

Z80 の CP/M のメモリは、`0100h` から TPA (約 63KB)、`FC00h` 以降にスタブ (BDOS = `FC06h`) です。Z80 のメモリ (64KB) は、9K では OS-9 の空き RAM からドライバが借ります (20K はドライバなしで、SDRAM の決まった領域を使います) (シミュレータで `-m 1M` を使うときは、上半分の 1MB から取ります)。

### 12.2 実装している BDOS 関数

| 番号 | 内容 |
|---|---|
| 0 | システムリセット (プログラムの終了) |
| 1, 2, 6, 9, 10, 11 | コンソール入力・出力・直接入出力・文字列出力・行入力・状態 |
| 12 | バージョン (Z80: `0022h`) |
| 13, 14, 24, 25, 29 | ディスクのリセット/選択、ログインベクタ、現在のドライブ、読み出し専用ベクタ (A: と、`-m=` で対応づけたドライブ) |
| 32 | ユーザ番号 (1〜15 は、ドライブのディレクトリの下のサブディレクトリ `U1`〜`U15`) |
| 15, 16, 19, 22 | open、close、delete、make (`?` のワイルドカードの open は最初の一致、delete は全部) |
| 3, 4, 5, 7, 8, 28, 37, 40 | リーダ・パンチ・リスト、IOBYTE、書き込み禁止、ドライブのリセット、乱数書き込み |
| 30 | ファイルの属性 (読み出し専用) |
| 27, 31 | 割り当てベクタ、ディスクパラメータブロック (`STAT` 用の、4MB のディスクの値) |
| 17, 18 | 検索 (first/next、`?` のワイルドカード) |
| 20, 21, 33, 34, 35, 36 | 順次・乱数の読み書き、ファイルサイズ、乱数レコード番号の設定 |
| 26 | DMA アドレスの設定 |
| 51, 52 (CP/M-86) | DMA ベースの設定/取得 |
| 112 (20K) | HDMI のフレームバッファに描く (6.8.4) |
| 23 | 名前の変更 (新しい名前で作ってコピーし、古いファイルを消す)。新しい名前がもうあるか、古いファイルがなければ 255 |
| その他 | 何もしない (0) |

### 12.3 サブ CPU の入出力ポート (Z80 側から)

`$00`〜`$0F` が XLINK です。`$02` に何か書くと 6809 側に doorbell が鳴り、`$0E` はデバッグコンソール、`$0F` に `$A5` を書くとシミュレータが終わります (FPGA 版では電源オフではありません)。6809 側のレジスタは `$FFC9`〜`$FFCD` です。仕様の全部は [DESIGN.md](DESIGN.md) の 6 章・7 章です。

### 12.4 関連文書

| 文書 | 内容 |
|---|---|
| [../README.md](../README.md) | 概要、ビルドとテスト、主なオプション |
| [DESIGN.md](DESIGN.md) | 設計、XLINK のレジスタ、`cpm` の方式 (12 章)、`cpp80` `cc80` (13 章)、ドライバ (14 章) |
| [SETUP.md](SETUP.md) | `git clone` から使えるようにするまで (環境、外部のもの、Gowin IDE の注意) |
| [TN20K.md](TN20K.md) | Tang Nano 20K の設計と実機の記録 (8088、HDMI、フレームバッファ、デモ) |
| [FPGA.md](FPGA.md) | Tang Nano 9K の FPGA の検討と実機の記録 (9 章)、診断ビルド (9.3)、タイミング (9.4)、メモリ検査 (9.5) |
| [FPGA_RESOURCES.md](FPGA_RESOURCES.md) | FPGA の資源とタイミングの記録 |
| [../CREDITS.md](../CREDITS.md) | 出典とライセンス |

このプロジェクトは Claude Code (Anthropic) で開発しました。
