# Pemetaan Modul Praktikum PSD → Project

Dokumen ini menunjukkan di bagian mana setiap modul praktikum (Modul 1–10) diterapkan pada project **Smart Energy Limiter & Billing Monitor**, lengkap dengan file, baris kode, dan penanggung jawabnya.

| Modul | Topik | Implementasi di Project | File & Lokasi | PJ |
| :---: | :--- | :--- | :--- | :--- |
| 1 | Briefing | Spesifikasi sistem, pembagian 5 peran, alur kerja Git (push berurutan per anggota) | [`README.md`](../README.md) | Semua |
| 2 | Dataflow Style | Konversi switch → watt dengan `when-else`, pemilihan kapasitas MCB dengan `with-select`, ambang peringatan 81,25% memakai *shift-add* (tanpa pengali), komparator `warn_flag`/`overload_flag` | [`hdl/power_decoder.vhd`](../hdl/power_decoder.vhd) baris 26–51 | Carlos |
| 3 | Behavioral Style & FSM | Clock divider `tick_1hz`/`blink_2hz` (baris 44), FSM 4-state `IDLE_NORMAL → WARNING_STATE → GRACE_PERIOD → AUTO_SHEDDING` (baris 28, 66, 111), logika *shedding* & hitung daya tersuplai (baris 150), akumulator energi Ws (baris 163), output RGB (baris 180) | [`hdl/power_protection_fsm.vhd`](../hdl/power_protection_fsm.vhd) | Mifzal |
| 4 | Testbenches | Testbench self-contained dengan `CLK_FREQ_HZ = 20` agar 1 detik simulasi = 20 siklus (160 ns); stimulus aman → peringatan → overload → reset → upgrade MCB; waveform 2.500 ns | [`sim/tb_energy_limiter.vhd`](../sim/tb_energy_limiter.vhd), [`docs/waveform/sim_2500ns.jpg`](waveform/sim_2500ns.jpg) | Razi |
| 5 | Synthesis & Implementation | Constraint pin Zybo (standalone & PS+PL), laporan utilisasi, timing, dan daya | [`constraints/`](../constraints), [`docs/implementation_report.md`](implementation_report.md) | Carlos |
| 6 | Modularity & IP Cores | Desain hierarkis: `energy_limiter_top` meng-instansiasi `power_decoder`, `power_protection_fsm`, `trip_logger_bram` (*structural*, baris 64/77/99) + *edge detector* BTN1 (baris 47); top-level ini lalu dibungkus menjadi IP AXI custom | [`hdl/energy_limiter_top.vhd`](../hdl/energy_limiter_top.vhd), [`hdl/standalone_top.vhd`](../hdl/standalone_top.vhd) | Dayson |
| 7 | Block Designs | Block design `system_bd`: ZYNQ7 Processing System + AXI Interconnect + Processor System Reset + IP `energy_monitor`, dibangun otomatis via Tcl | [`scripts/system_bd.tcl`](../scripts/system_bd.tcl), [`scripts/create_project.tcl`](../scripts/create_project.tcl) | Gerald |
| 8 | Memory | BRAM 32 × 32-bit (`ram_type`) penyimpan riwayat trip: `[31:16]` daya puncak, `[15:4]` timestamp, `[3:0]` switch. Ter-*infer* menjadi 1× RAMB18 (bukan LUTRAM) | [`hdl/trip_logger_bram.vhd`](../hdl/trip_logger_bram.vhd) baris 20–40 | Dayson |
| 9 | PL–PS Interfacing | Slave AXI4-Lite 10 register di `0x43C00000` (tulis baris 129, baca baris 182); program C bare-metal membaca/menulis register via `Xil_In32`/`Xil_Out32` dan menampilkan dashboard UART | [`hdl/energy_monitor_axi.vhd`](../hdl/energy_monitor_axi.vhd), [`ps_app/energy_monitor.h`](../ps_app/energy_monitor.h), [`ps_app/main.c`](../ps_app/main.c) | Gerald |
| 10 | Final Project | Integrasi PS+PL, build otomatis Vivado/Vitis, program board via JTAG, dan uji langsung di Zybo Z7-10 | [`scripts/run_on_board.tcl`](../scripts/run_on_board.tcl), [`docs/hardware_test.md`](hardware_test.md) | Semua (koordinasi uji: Razi) |

## Alur Data Antar-Modul

```
SW0–SW3 ─► power_decoder (M2) ─► warn/overload ─► power_protection_fsm (M3) ─► relay LED0–3, RGB LED6
                                                         │ trip
                                                         ▼
                                                trip_logger_bram (M8)
                     energy_limiter_top (M6) membungkus ketiganya
                                                         │
                          energy_monitor_axi (M9) ◄──────┘  register AXI4-Lite
                                   │
              system_bd: ZYNQ7 PS ◄┘ (M7) ──► main.c (M9) ──► dashboard UART
```

## Pembagian Tugas

| # | Anggota | Peran | File | Modul |
| :---: | :--- | :--- | :--- | :---: |
| 1 | Carlos Ricardo Dwi Syaputra | Datapath & Synthesis Lead | `power_decoder.vhd`, `standalone_top.vhd`, `Zybo-Z7-10-Master.xdc`, `zybo_ps_pl.xdc`, `.gitignore`, `README.md` | 2, 5 |
| 2 | Mifzal | FSM & Protection Logic Lead | `power_protection_fsm.vhd` | 3 |
| 3 | Dayson Marshal Sitorus | Memory & Top-Level Architect | `trip_logger_bram.vhd`, `energy_limiter_top.vhd` | 6, 8 |
| 4 | Razi | Simulation & Lab Verification Lead | `tb_energy_limiter.vhd`, `docs/waveform/`, `docs/hardware_test.md`, `run_on_board.tcl` | 4, 10 |
| 5 | Gerald | AXI IP & Vitis PS Lead | `energy_monitor_axi.vhd`, `ps_app/*`, `system_bd.tcl`, `create_project.tcl`, `build_sw.py`, `build_app.py` | 7, 9 |
