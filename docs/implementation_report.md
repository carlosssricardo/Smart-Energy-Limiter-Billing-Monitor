# Hasil Sintesis & Implementasi (PS + PL)

**Target:** Zynq-7000 `xc7z010clg400-1` (Zybo Z7-10) · **Top:** `system_bd_wrapper` · **Clock PL:** `FCLK_CLK0` 100 MHz (periode 10 ns)
Sumber angka: laporan Vivado di `build/vivado/energy_limiter.runs/impl_1/` (`*_utilization_placed.rpt`, `*_timing_summary_routed.rpt`, `*_power_routed.rpt`), dihasilkan oleh `scripts/create_project.tcl`.

## Utilisasi Resource

| Resource | Terpakai | Tersedia | Persentase |
| :--- | ---: | ---: | ---: |
| Slice LUT | 614 | 17.600 | 3,49% |
| Slice Register (FF) | 659 | 35.200 | 1,87% |
| Block RAM Tile | 0,5 (1× RAMB18) | 60 | 0,83% |
| DSP | 0 | 80 | 0,00% |
| Bonded IOB | 15 | 100 | 15,00% |
| BUFGCTRL | 1 | 32 | 3,13% |

* **BRAM 0,5 tile** membuktikan `trip_logger_bram.vhd` ter-*infer* sebagai Block RAM, bukan LUTRAM (Modul 8).
* **DSP = 0**: ambang 81,25% dihitung dengan *shift-add* (`x/2 + x/4 + x/16`), bukan pengali (Modul 2).
* 15 IOB = 4 SW + 4 BTN + 4 LED + 3 RGB LED6 (sesuai `zybo_ps_pl.xdc`); *clock* tidak lewat pin karena berasal dari PS.

## Timing (setelah routing)

| Parameter | Nilai | Keterangan |
| :--- | ---: | :--- |
| WNS (setup) | +2,318 ns | positif → timing terpenuhi |
| TNS | 0,000 ns | 0 endpoint gagal dari 1.601 |
| WHS (hold) | +0,012 ns | positif → hold terpenuhi |
| WPWS | +4,020 ns | pulse width aman |

Dengan periode 10 ns dan slack 2,318 ns, jalur terlama ≈ 7,7 ns → desain masih bisa berjalan hingga ±130 MHz.

## Estimasi Daya

| Komponen | Daya |
| :--- | ---: |
| Total on-chip | 1,534 W |
| Dinamis | 1,414 W (didominasi PS7/ARM Cortex-A9) |
| Statis | 0,121 W |
| Suhu junction | 42,7 °C |

Logika PL buatan tim hanya memakai sebagian kecil daya; sebagian besar berasal dari prosesor ARM yang menjalankan dashboard.
