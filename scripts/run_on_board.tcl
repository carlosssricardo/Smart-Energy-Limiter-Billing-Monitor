# run_on_board.tcl - Program bitstream + jalankan energy_app.elf di Zybo Z7-10 lewat JTAG
# Jalankan dari folder root repo:  xsdb scripts/run_on_board.tcl
# Lalu buka Serial Terminal (COM port Zybo, 115200 8N1).
set repo [file normalize [file join [file dirname [info script]] ..]]
set ws   $repo/build/vitis_ws
set hw   $ws/zybo_platform/export/zybo_platform/hw/sdt
set bit  $hw/system_bd_wrapper.bit
set init $hw/ps7_init.tcl
set elf  $ws/energy_app/build/energy_app.elf

foreach f [list $bit $init $elf] {
    if {![file exists $f]} { error "File tidak ditemukan: $f (jalankan build_sw.py dulu)" }
}

connect
after 1000
if {[llength [jtag targets]] == 0} {
    error "Board tidak terdeteksi. Cek kabel USB PROG/UART, power, dan jumper JP5 = JTAG."
}

# Reset sistem & program FPGA
targets -set -nocase -filter {name =~ "APU*"}
rst -system
after 1000
targets -set -filter {name =~ "xc7z*"}
fpga -file $bit

# Inisialisasi PS (clock, DDR, MIO, level shifter PS<->PL)
targets -set -nocase -filter {name =~ "APU*"}
source $init
ps7_init
ps7_post_config

# Download & jalankan aplikasi di Cortex-A9 #0
targets -set -nocase -filter {name =~ "*A9*#0"}
dow $elf
con
puts "=== energy_app berjalan. Buka Serial Terminal 115200 8N1 ==="
