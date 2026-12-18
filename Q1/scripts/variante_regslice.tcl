# V5: insere um axi_register_slice entre cada saida do crossbar (M0i) e o axi_bram_ctrl_i, implementa e salva relatorios.
# Uso (cmd/PowerShell): vivado -mode batch -source variante_regslice.tcl -tclargs <origem.xpr> <nome_copia> <pasta_relatorios>
lassign $argv base nome rep
set raiz [file dirname [file dirname $base]]

open_project $base
save_project_as $nome $raiz/$nome -force
open_bd_design [get_files design_1.bd]

foreach i {0 1 2} {
    delete_bd_objs [get_bd_intf_nets axi_crossbar_0_M0${i}_AXI]
    set rs [create_bd_cell -type ip -vlnv xilinx.com:ip:axi_register_slice rs_$i]
    # 1 = fully registered em todos os canais
    set_property -dict [list CONFIG.REG_AW 1 CONFIG.REG_AR 1 CONFIG.REG_W 1 CONFIG.REG_R 1 CONFIG.REG_B 1] $rs
    connect_bd_intf_net [get_bd_intf_pins axi_crossbar_0/M0${i}_AXI] [get_bd_intf_pins rs_$i/S_AXI]
    connect_bd_intf_net [get_bd_intf_pins rs_$i/M_AXI] [get_bd_intf_pins axi_bram_ctrl_$i/S_AXI]
    connect_bd_net [get_bd_ports myClock] [get_bd_pins rs_$i/aclk]
    connect_bd_net [get_bd_ports myReset] [get_bd_pins rs_$i/aresetn]
    foreach k {REG_AW REG_AR REG_W REG_R REG_B} { puts "PARAM rs_$i $k = [get_property CONFIG.$k $rs]" }
}
validate_bd_design
save_bd_design
foreach s [get_bd_addr_segs -of_objects [get_bd_addr_spaces */M00_AXI]] {
    puts "ADDR $s [get_property OFFSET $s] [get_property RANGE $s]"
}

set_property STEPS.OPT_DESIGN.IS_ENABLED false [get_runs impl_1]
puts "ESTRATEGIA: [get_property strategy [get_runs impl_1]]"
reset_run synth_2
launch_runs impl_1 -jobs 8
wait_on_run impl_1
open_run impl_1

file mkdir $rep
report_utilization -hierarchical -file $rep/util_hier.rpt
report_timing_summary -max_paths 10 -file $rep/timing.rpt
report_power -file $rep/power.rpt
close_project
