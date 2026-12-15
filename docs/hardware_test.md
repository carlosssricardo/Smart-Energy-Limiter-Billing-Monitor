# Hasil Uji Hardware — Zybo Z7-10 (PS + PL)

**Metode:** bitstream + `energy_app.elf` di-load lewat JTAG (`scripts/run_on_board.tcl`), output dibaca dari UART (COM port Zybo, 115200 8N1). Perintah keyboard dikirim dari PC selama pengujian.

## 1. Komunikasi PS ↔ PL (AXI4-Lite)
| Uji | Hasil |
| :--- | :--- |
| Baca register `ID` (`0x24`) | `0xE11E0001` — IP terdeteksi di `0x43C00000` |
| Perintah `2` (MCB 1300 W dari PS) | Kapasitas MCB berubah menjadi 1300 W (PS) |
| Perintah `1` (MCB 900 W dari PS) | Kapasitas MCB berubah menjadi 900 W (PS) |
| Perintah `0`/`h` (MCB dari board) | Kontrol MCB kembali ke tombol `BTN1` |
| Uptime & energi | Bertambah setiap 1 detik |

## 2. Skenario Proteksi di Board (MCB 900 W)
| Detik | Switch | Daya | Status | Relay (LED0–3) | RGB |
| :---: | :---: | :---: | :--- | :---: | :--- |
| 19 | `0001` | 100 W | AMAN (IDLE_NORMAL) | `0001` | Hijau |
| 20 | `0111` | 850 W | PERINGATAN (WARNING_STATE) | `0111` | Kuning |
| 22–24 | `1111` | 1750 W | MASA TENGGANG (GRACE_PERIOD) | `1111` | Merah berkedip |
| 25 | `1111` | 850 W | PEMUTUSAN OTOMATIS — `SW3` diputus, trip = 1 | `0111` | Merah solid |
| ~29 | – | – | `BTN0` ditekan: uptime, energi & trip kembali 0 → AMAN | – | Hijau |

Hasil ini identik dengan skenario pada testbench `sim/tb_energy_limiter.vhd`.

## 3. Dashboard Serial Terminal
```
=============================================================
   SMART ENERGY LIMITER & BILLING MONITOR (ZYBO Z7-10)
=============================================================
 Uptime Sistem       :     13 detik
 Kapasitas MCB       :    900 W  [1:900W | 2:1300W | 3:2200W | 0:HW]
 Daya Tersuplai      :      0 W
 Status Proteksi     : AMAN (IDLE_NORMAL)
 Akumulasi Energi    : 0 Ws (0.000000 kWh)
 Estimasi Tagihan    : Rp 0,00
 Total Kejadian Trip : 0 kali
-------------------------------------------------------------
 RIWAYAT LOG OVERLOAD (BRAM - 5 TERAKHIR):
  (Belum ada kejadian overload tercatat di BRAM)
=============================================================
 Perintah: 1/2/3 = set MCB | 0 = MCB dari board | r = reset
```
Dashboard diperbarui setiap 1 detik (15 frame berurutan terekam dalam 25 detik).

> **TODO Anggota 4:** tambahkan tangkapan layar dashboard saat kondisi *overload* (riwayat log BRAM terisi) dan foto board (LED/RGB) ke `docs/`.
