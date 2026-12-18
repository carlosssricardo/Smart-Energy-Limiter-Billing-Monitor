# Smart Energy Limiter & Billing Monitor (Zybo Z7-10)

Sistem pembatas daya listrik otomatis (*anti-jeglek*) berbasis FPGA **Digilent Zybo Z7-10 (Zynq-7000 SoC)** dengan mekanisme pemutusan beban prioritas rendah (*auto-shedding*), pencatatan riwayat gangguan pada *Block RAM* (BRAM), serta pemantauan tagihan listrik *real-time* melalui antarmuka UART pada prosesor ARM Cortex-A9.

## Pembagian Tugas & Progres Tim

| Peran | Anggota | Modul & File Tanggung Jawab | Status |
| :--- | :--- | :--- | :---: |
| **Datapath & Synthesis Lead** | Carlos Ricardo Dwi Syaputra | `.gitignore`, `README.md`, `hdl/power_decoder.vhd`, `hdl/standalone_top.vhd`, `constraints/Zybo-Z7-10-Master.xdc`, `constraints/zybo_ps_pl.xdc` | [x] Selesai |
| **FSM & Protection Logic Lead** | Mifzal | `hdl/power_protection_fsm.vhd` | [x] Selesai |
| **Memory & Top-Level Architect** | Dayson Marshal Sitorus | `hdl/trip_logger_bram.vhd`, `hdl/energy_limiter_top.vhd` | [x] Selesai |
| **Simulation & Lab Verification Lead** | Razi | `sim/tb_energy_limiter.vhd`, `docs/waveform/`, `docs/hardware_test.md`, `scripts/run_on_board.tcl` | [x] Selesai |
| **AXI IP & Vitis PS Lead** | Gerald | `hdl/energy_monitor_axi.vhd`, `ps_app/main.c`, `ps_app/energy_monitor.h`, `scripts/system_bd.tcl`, `scripts/create_project.tcl`, `scripts/build_sw.py`, `scripts/build_app.py` | [x] Selesai |

## Dokumentasi

| Dokumen | Isi |
| :--- | :--- |
| [`docs/modul_praktikum.md`](docs/modul_praktikum.md) | Pemetaan Modul Praktikum 1–10 ke file & baris kode, alur data antar-modul, pembagian tugas |
| [`docs/implementation_report.md`](docs/implementation_report.md) | Utilisasi resource, timing (WNS/WHS), dan estimasi daya hasil implementasi PS+PL |
| [`docs/hardware_test.md`](docs/hardware_test.md) | Log uji langsung di board Zybo Z7-10 (AXI, skenario proteksi, dashboard) |
| [`docs/waveform/sim_2500ns.jpg`](docs/waveform/sim_2500ns.jpg) | Waveform simulasi testbench 2.500 ns |

**Ringkasan implementasi (PS+PL):** 614 LUT (3,49%) · 659 FF (1,87%) · 1× RAMB18 · 0 DSP · WNS +2,318 ns @ 100 MHz · 1,534 W.

## Struktur Repositori

```
.
├── hdl/            # Desain VHDL (sintesis)
├── sim/            # Testbench
├── constraints/    # XDC: zybo_ps_pl.xdc (PS+PL, dipakai) & Zybo-Z7-10-Master.xdc (standalone)
├── ps_app/         # Program C bare-metal untuk ARM (Vitis)
├── scripts/        # Script build Vivado/Vitis & program board
├── docs/           # Waveform simulasi & hasil uji di board
└── build/          # (dibuat otomatis, tidak di-push) project Vivado, XSA, workspace Vitis
```

## Pemetaan Perangkat Keras (Zybo Z7-10)

* **Slide Switch (`SW0–SW3`):** Simulasi beban listrik rumah tangga (`SW0` = 100 W, `SW1` = 300 W, `SW2` = 450 W, `SW3` = 900 W).
* **Push Button (`BTN0` & `BTN1`):** `BTN0` untuk reset sistem setelah *trip*; `BTN1` untuk mengganti kapasitas batas MCB (`900 W` $\rightarrow$ `1300 W` $\rightarrow$ `2200 W`).
* **LED Indikator (`LED0–LED3`):** Menampilkan status suplai daya aktual ke masing-masing perangkat.
* **RGB LED (`LED6`):** Hijau (`Aman <80%`), Kuning (`Peringatan 80%–100%`), Merah Berkedip (`Masa Tenggang 3 Detik`), Merah Diam (`Auto-Shedding Aktif`).

## Arsitektur Modul

### 1. Datapath & Standalone Wrapper (`power_decoder.vhd`, `standalone_top.vhd`)
* Menggunakan gaya pemodelan *Dataflow* (`when-else` dan `with-select`) untuk menjumlahkan daya aktif secara paralel dan membandingkannya terhadap ambang peringatan (~81,25% kapasitas MCB) serta batas *overload* (100%).
* `standalone_top.vhd` berfungsi sebagai *top-level wrapper* untuk pengujian langsung pada board Zybo Z7-10 menggunakan *clock* onboard 125 MHz tanpa prosesor ARM (constraint `Zybo-Z7-10-Master.xdc`).
* Pada mode PS + PL (versi final), *clock* PL berasal dari `FCLK_CLK0` prosesor Zynq (100 MHz), sehingga digunakan constraint `zybo_ps_pl.xdc` tanpa pin clock K17.

### 2. Kontrol Proteksi & Akumulator Energi (`power_protection_fsm.vhd`)
* **Clock Divider:** Menurunkan frekuensi *clock* utama menjadi pulsa `tick_1hz` (1 detik) dan `blink_2hz` (kedip indikator peringatan).
* **FSM 4-State:** Mengatur transisi antara `IDLE_NORMAL`, `WARNING_STATE`, `GRACE_PERIOD` (hitung mundur 3 detik sebelum pemutusan), dan `AUTO_SHEDDING` (memutus jalur beban berdaya besar `SW3` atau `SW2` secara otomatis).
* **Akumulator Energi:** Menjumlahkan daya tersuplai setiap detik ke dalam register 32-bit dalam satuan *Watt-detik* (`Ws`).

### 3. Pencatat Riwayat Gangguan & Integrator Sistem (`trip_logger_bram.vhd`, `energy_limiter_top.vhd`)
* **Block RAM Logger:** Memori internal `32 x 32-bit` yang menyimpan daya puncak (`16-bit`), *timestamp* kejadian (`12-bit`), dan kombinasi *switch* pemicu (`4-bit`) setiap kali pulsa *trip* aktif.
* **Top-Level Structural:** `energy_limiter_top.vhd` menghubungkan unit dekoder daya, FSM proteksi, dan BRAM logger serta dilengkapi *edge detector* pada `BTN1`.

## Hasil Simulasi & Verifikasi

Verifikasi dilakukan menggunakan `sim/tb_energy_limiter.vhd` pada Vivado Simulator selama `2.500 ns` (`CLK_FREQ_HZ = 20` untuk percepatan waktu simulasi):
1. **Kondisi Aman (`sw = 0011`, 400 W):** `LED6` menyala hijau dan energi bertambah `400 Ws` per detik.
2. **Kondisi Peringatan (`sw = 0111`, 850 W):** `LED6` berubah kuning saat daya melewati 80% batas MCB `900 W`.
3. **Overload & Auto-Shedding (`sw = 1111`, 1.750 W):** Setelah masa tenggang 3 detik terlewati, `LED3` (900 W) diputus otomatis menjadi `led = 0111` dan data puncak tercatat ke BRAM (`0x06D6007F`).
4. **Reset & Upgrade MCB:** Penekanan `BTN0` memulihkan sistem, dan `BTN1` menaikkan batas MCB menjadi `1.300 W`.

![Waveform Simulasi](docs/waveform/sim_2500ns.jpg)

### Uji di Board (Zybo Z7-10, PS + PL)
Pengujian langsung di board melalui JTAG + UART menunjukkan perilaku yang sama dengan simulasi (normal → peringatan → masa tenggang 3 detik → *auto-shedding* `SW3` → reset `BTN0`), serta kontrol MCB dari PC (`1`/`2`/`3`/`0`) berhasil diteruskan ke FPGA lewat AXI. Detail log: [`docs/hardware_test.md`](docs/hardware_test.md).

## Integrasi AXI4-Lite & Vitis Dashboard (`hdl/energy_monitor_axi.vhd`, `ps_app/`)

Logika VHDL dibungkus menjadi *slave* AXI4-Lite (`energy_monitor_axi`) dan dihubungkan ke **ZYNQ7 Processing System** melalui AXI Interconnect pada alamat dasar **`0x43C00000`** (*clock* PL = `FCLK_CLK0` 100 MHz). Peta register:

| Offset | Nama | Akses | Isi |
| :--- | :--- | :---: | :--- |
| `0x00` | `CTRL` | RW | `bit0` = override MCB dari PS, `bit1` = soft reset (pulsa) |
| `0x04` | `MCB_VAL` | RW | `[15:0]` batas MCB dari PS (W) |
| `0x08` | `BRAM_ADDR` | RW | `[4:0]` alamat baca riwayat BRAM |
| `0x0C` | `P_SUPPLIED` | RO | `[15:0]` daya tersuplai (W) |
| `0x10` | `MCB_ACTIVE` | RO | `[15:0]` batas MCB aktif (W) |
| `0x14` | `ENERGY_WS` | RO | `[31:0]` akumulasi energi (Ws) |
| `0x18` | `STATUS` | RO | `[31:16]` uptime, `[9:4]` jumlah trip, `[1:0]` state FSM |
| `0x1C` | `BRAM_DATA` | RO | `[31:16]` daya puncak, `[15:4]` timestamp, `[3:0]` switch |
| `0x20` | `IO` | RO | `[3:0]` SW, `[7:4]` relay/LED, `[10:8]` RGB, `[15:12]` BTN |
| `0x24` | `ID` | RO | `0xE11E0001` (cek IP terdeteksi) |

Program `ps_app/main.c` menampilkan *dashboard* berwarna di Serial Terminal (115200 8N1, lebar minimal 100 kolom) yang diperbarui tiap 1 detik: banner status berwarna (hijau/kuning/merah berkedip + hitung mundur pemutusan), bar persentase beban terhadap MCB, tabel perangkat (`ON` / `OFF` / `DIPUTUS`), grafik mini daya 46 detik terakhir, energi (kWh & Ws), tagihan saat ini & proyeksi per bulan (tarif Rp 1.444,70/kWh), riwayat *trip* dari BRAM, serta log kejadian. Perintah keyboard: `1`/`2`/`3` = MCB 900/1300/2200 W, `0` = MCB dari tombol `BTN1`, `r` = reset, `u` = garis bingkai/ASCII, `c` = warna on/off.

### Cara Build & Menjalankan (Vivado/Vitis 2026.1)
Semua perintah dijalankan dari folder root repositori:
```bash
# 1. Buat project Vivado + block design, generate bitstream, export XSA  (±10 menit)
vivado -mode batch -source scripts/create_project.tcl

# 2. Buat platform + aplikasi Vitis, build energy_app.elf  (±3 menit)
vitis -s scripts/build_sw.py

# 3. Colok Zybo (JP5 = JTAG), program bitstream + jalankan aplikasi
xsdb scripts/run_on_board.tcl
```
Lalu buka Serial Terminal (PuTTY/Tera Term/Vitis Serial Monitor) ke COM port Zybo, *baud rate* **115200**. Jika `ps_app/main.c` diubah, cukup jalankan `vitis -s scripts/build_app.py` lalu langkah 3 lagi.

Alternatif lewat GUI: buka workspace `build/vitis_ws` di Vitis IDE, pilih komponen `energy_app`, lalu klik **Run**.
