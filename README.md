# Smart Energy Limiter & Billing Monitor (Zybo Z7-10)

Sistem pembatas daya listrik otomatis (*anti-jeglek*) berbasis FPGA **Digilent Zybo Z7-10 (Zynq-7000 SoC)** dengan mekanisme pemutusan beban prioritas rendah (*auto-shedding*), pencatatan riwayat gangguan pada *Block RAM* (BRAM), serta pemantauan tagihan listrik *real-time* melalui antarmuka UART pada prosesor ARM Cortex-A9.

## Pembagian Tugas & Progres Tim

| Peran | Anggota | Modul & File Tanggung Jawab | Status |
| :--- | :--- | :--- | :---: |
| **Datapath & Synthesis Lead** | Carlos Ricardo Dwi Syaputra | `.gitignore`, `README.md`, `hdl/power_decoder.vhd`, `hdl/standalone_top.vhd`, `constraints/Zybo-Z7-10-Master.xdc` | [x] Selesai |
| **FSM & Protection Logic Lead** | Anggota 2 | `hdl/power_protection_fsm.vhd` | [x] Selesai |
| **Memory & Top-Level Architect** | Dayson Marshal Sitorus | `hdl/trip_logger_bram.vhd`, `hdl/energy_limiter_top.vhd` | [x] Proses |
| **Simulation & Lab Verification Lead** | Anggota 4 | `sim/tb_energy_limiter.vhd`, `docs/waveforms/` | [ ] Proses |
| **AXI IP & Vitis PS Lead** | Anggota 5 | `ip_repo/energy_monitor_ip_v1_0_S00_AXI.vhd`, `ps_app/main.c` | [ ] Proses |

## Pemetaan Perangkat Keras (Zybo Z7-10)

* **Slide Switch (`SW0–SW3`):** Simulasi beban listrik rumah tangga (`SW0` = 100 W, `SW1` = 300 W, `SW2` = 450 W, `SW3` = 900 W).
* **Push Button (`BTN0` & `BTN1`):** `BTN0` untuk reset sistem setelah *trip*; `BTN1` untuk mengganti kapasitas batas MCB (`900 W` $\rightarrow$ `1300 W` $\rightarrow$ `2200 W`).
* **LED Indikator (`LED0–LED3`):** Menampilkan status suplai daya aktual ke masing-masing perangkat.
* **RGB LED (`LED6`):** Hijau (`Aman <80%`), Kuning (`Peringatan 80%–100%`), Merah Berkedip (`Masa Tenggang 3 Detik`), Merah Diam (`Auto-Shedding Aktif`).

## Arsitektur Modul

### 1. Datapath & Standalone Wrapper (`power_decoder.vhd`, `standalone_top.vhd`)
* Menggunakan gaya pemodelan *Dataflow* (`when-else` dan `with-select`) untuk menjumlahkan daya aktif secara paralel dan membandingkannya terhadap ambang peringatan (~81,25% kapasitas MCB) serta batas *overload* (100%).
* `standalone_top.vhd` berfungsi sebagai *top-level wrapper* untuk pengujian langsung pada board Zybo Z7-10 menggunakan *clock* onboard 125 MHz tanpa prosesor ARM.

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

![Waveform Simulasi](docs/waveforms/sim_2500ns.png)
