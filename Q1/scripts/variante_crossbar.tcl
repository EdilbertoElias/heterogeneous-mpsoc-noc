# Cria uma variante do projeto base mudando parametros do axi_crossbar_0, implementa e salva relatorios.
# Uso (cmd/PowerShell): vivado -mode batch -source variante_crossbar.tcl -tclargs <base.xpr> <nome_copia> <pasta_relatorios> <estrategia|default> <CONFIG.X val CONFIG.Y val ...>
# Ex.: ... -tclargs .../axiCrossBar.xpr axiCrossBar_acc1 .../q1_3/v3_acc1 default CONFIG.S00_READ_ACCEPTANCE 1 CONFIG.S00_WRITE_ACCEPTANCE 1
lassign $argv base nome rep estrategia
set params [lrange $argv 4 end]
set raiz [file dirname [file dirname $base]]

open_project $base
save_project_as $nome $raiz/$nome -force
open_bd_design [get_files design_1.bd]
set_property -dict $params [get_bd_cells axi_crossbar_0]
validate_bd_design
save_bd_design
foreach {k v} $params { puts "PARAM $k = [get_property $k [get_bd_cells axi_crossbar_0]]" }

if {$estrategia ne "default"} { set_property strategy $estrategia [get_runs impl_1] }
puts "ESTRATEGIA: [get_property strategy [get_runs impl_1]]"
# opt_design continua desligado (apagaria o design sem saidas)
set_property STEPS.OPT_DESIGN.IS_ENABLED false [get_runs impl_1]
reset_run synth_2
launch_runs impl_1 -jobs 8
wait_on_run impl_1
open_run impl_1

file mkdir $rep
report_utilization -hierarchical -file $rep/util_hier.rpt
report_timing_summary -max_paths 10 -file $rep/timing.rpt
report_power -file $rep/power.rpt
close_project
