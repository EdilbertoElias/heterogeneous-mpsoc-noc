# Simula o projeto (numa copia em D:/tmp_sim, para nao conflitar com o GUI) e imprime init/done de cada mestre.
# Uso (cmd/PowerShell, NAO Git Bash): vivado -mode batch -source sim_tempos.tcl -tclargs <projeto.xpr> <pasta_copia>
# Obs.: se NoDefaultCurrentDirectoryInExePath=1 estiver definido, remova-o antes (senao: Spawn failed).
open_project [lindex $argv 0]
save_project_as simcopy [lindex $argv 1] -force
set_property -name {xsim.simulate.runtime} -value {0ns} -objects [get_filesets sim_1]
launch_simulation -simset sim_1 -mode behavioral
set b /design_tb/design_1_wrapper_i/design_1_i
foreach m {0 1 2} {
    add_condition -radix bin "$b/myipAxi4_$m/m00_axi_txn_done == 1" "puts \"EVT done$m \[current_time\]\""
}
add_condition "/design_tb/s_m00_axi_init_axi_txn == 1"   {puts "EVT init0 [current_time]"}
add_condition "/design_tb/s_m00_axi_init_axi_txn_1 == 1" {puts "EVT init1 [current_time]"}
add_condition "/design_tb/s_m00_axi_init_axi_txn_2 == 1" {puts "EVT init2 [current_time]"}
run 400us
foreach m {0 1 2} {
    puts "FIM m$m done=[get_value $b/myipAxi4_$m/m00_axi_txn_done] error=[get_value $b/myipAxi4_$m/m00_axi_error]"
}
close_sim
close_project
