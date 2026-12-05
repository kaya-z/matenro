# pi800: 800 digits of pi on the four CPUs of Matenro

`pi800.c` (the spigot algorithm, int is 16 bit, `long` for the numbers that grow; from the MK09 project, `new-sbc09/mk09/disk/c/pi800.c`,
unchanged) is the benchmark.  The compilers:

| CPU | compiler | source |
|---|---|---|
| MC6809 (OS-9) | CMOC 0.1.100 (`cmoc --os9 -O2`) | `pi800_cmoc.c` (the original + the printf of the four digits) |
| Z80 (CP/M-80) | HI-TECH C 3.09 (`cc80 -r`) | `pi800.c` as it is |
| 8088 (MS-DOS) | bcc 0.16.17 (`bcc -0 -Md`) | `pi800_bcc.c` (the original + the printf of the four digits) |
| MC68008 (CP/M-68K) | Alcyon C 1.3 (`cc68`) | `pi800_alcyon.c` (the same algorithm; see the comment: the compiler has a fault with `d % --g`) |

The output is checked against the 800 digits of pi (Machin's formula).  The time: `bench/pi800/run.sh` (see there).

## 測定結果 (2026-12-04、Tang Nano 20K、実機、`etime`)

ビットストリームは最新の RTL (システムクロック 54 MHz、読み出しキャッシュあり)。6809 + Z80 + 8088 は `SUBS=both`、68008 は `SUBS=z80_68k`。
プログラムは、どれも 800 桁の円周率が正しく出ることを確かめた (Machin の公式)。1 CPU 1 回の測定 (処理は決まった手順なので、ばらつきは小さい)。

| CPU | クロック (おおよそ) | コンパイラ | 時間 | 68008 に対して |
|---|---|---|---|---|
| MC68008 | 54 MHz (8 ビットバスで SDRAM) | Alcyon C 1.3 | **94.9 秒** | 1.0 |
| 8088 | 4.9 MHz (54 / 11)。2026-12-05 より前の値。実効は約 2.7 MHz で、今は CLK に合わせて直した (7.7 MHz) ので、もっと速い | bcc 0.16.17 (`-0 -Md`) | 390.9 − 36.6 (DOS の起動、`dos ret.com`) = **354.3 秒** | 3.7 |
| Z80 | 7.7 MHz (54 / 7) | HI-TECH C 3.09 | **929.0 秒** | 9.8 |
| MC6809 | 1.9 MHz (E クロック、54 / 28) | CMOC 0.1.100 (`-O2`) | **3510.8 秒** | 37.0 |

読むときの注意:
* コンパイラと標準ライブラリが違う。800 桁は `long` (32 ビット) の掛け算・割り算が中心で、その実装 (ライブラリか、インラインか) が、時間を大きく左右する。CPU の素の速さの比ではない。
* 68008 は、プログラムのコードが、バイト単位で SDRAM から読まれる (読み出しキャッシュつき)。クロックは 54 MHz だが、1 バイトの読み書きに数クロックかかる。
* 8088 の時間は、DOS の起動と、ファイルの受け渡し (`HOSTIN` / `HOSTOUT`) の 36.6 秒を引いた。
* Alcyon C は、`long` を `int` の変数で割った余りが、商が 16 ビットを超えると間違える。そのため、Alcyon 用は、別の書き方 (`pi800_alcyon.c`) にした。bcc と CMOC は、`printf` の `%.4ld` が使えないので、4 桁を書き出す関数だけを足した。Z80 は、原本のまま。
