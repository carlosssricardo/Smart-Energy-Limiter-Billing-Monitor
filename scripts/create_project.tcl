# ============================================================================
# create_project.tcl - Bangun ulang project Vivado dari isi repo, lalu
#                      synth -> impl -> bitstream -> export XSA untuk Vitis.
#
# Jalankan dari folder root repo (Vivado 2026.1):
#   vivado -mode batch -source scripts/create_project.tcl
#
# Hasil:
#   build/vivado/energy_limiter.xpr      (project Vivado, bisa dibuka di GUI)
#   build/system_bd_wrapper.xsa          (hardware untuk Vitis)
# ============================================================================
set repo  [file normalize [file join [file dirname [info script]] ..]]
set build $repo/build
set part  xc7z010clg400-1

file mkdir $build
create_project energy_limiter $build/vivado -part $part -force
set_property target_language VHDL [current_project]

# ---------------------------------------------------------------- sources
add_files -norecurse -fileset sources_1 [glob $repo/hdl/*.vhd]
add_files -norecurse -fileset sim_1     $repo/sim/tb_energy_limiter.vhd
set_property top tb_energy_limiter [get_filesets sim_1]

# Constraint PS+PL dipakai; constraint standalone (clk K17) disimpan tapi nonaktif
add_files -norecurse -fileset constrs_1 $repo/constraints/zybo_ps_pl.xdc
add_files -norecurse -fileset constrs_1 $repo/constraints/Zybo-Z7-10-Master.xdc
set_property used_in_synthesis      false [get_files */Zybo-Z7-10-Master.xdc]
set_property used_in_implementation false [get_files */Zybo-Z7-10-Master.xdc]
update_compile_order -fileset sources_1

# ---------------------------------------------------------------- block design
# PS7 (preset Zybo Z7-10) + AXI Interconnect + energy_monitor_axi @ 0x43C00000
source $repo/scripts/system_bd.tcl

set bd_file [get_files system_bd.bd]
generate_target all $bd_file
add_files -norecurse [make_wrapper -files $bd_file -top -force]
set_property top system_bd_wrapper [get_filesets sources_1]
update_compile_order -fileset sources_1

# ---------------------------------------------------------------- build
launch_runs impl_1 -to_step write_bitstream -jobs 4
wait_on_run impl_1
if {[get_property PROGRESS [get_runs impl_1]] ne "100%"} {
    error "Implementasi/bitstream GAGAL - cek log di build/vivado/energy_limiter.runs/impl_1"
}

open_run impl_1
report_timing_summary -file $build/timing_summary.rpt
write_hw_platform -fixed -include_bit -force -file $build/system_bd_wrapper.xsa
puts "=== XSA siap: $build/system_bd_wrapper.xsa ==="
close_project
