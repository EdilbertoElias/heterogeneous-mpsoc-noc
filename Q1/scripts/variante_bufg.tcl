# V6: copia um projeto, pede BUFG no clock (CLOCK_BUFFER_TYPE no XDC), implementa e salva relatorios.
# Uso (cmd/PowerShell): vivado -mode batch -source variante_bufg.tcl -tclargs <origem.xpr> <nome_copia> <pasta_relatorios>
lassign $argv base nome rep
set raiz [file dirname [file dirname $base]]

open_project $base
save_project_as $nome $raiz/$nome -force
set xdc [lindex [get_files -of_objects [get_filesets constrs_1] *.xdc] 0]
set f [open $xdc a]
puts $f "\n# V6: clock pela rede global (BUFG); sem opt_design ninguem insere o BUFG\nset_property CLOCK_BUFFER_TYPE BUFG \[get_ports myClock\]"
close $f
puts "XDC: $xdc"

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
report_clock_utilization -file $rep/clock_utilization.rpt
close_project
