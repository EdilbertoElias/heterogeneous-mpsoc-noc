# Q2.4a (guia E3.3) - varredura de frequencias do multicore multi-clock.
# Para cada combinacao {NoC MB0 MB1} (MHz pedidos ao PS):
#   muda FCLK_CLK0/1/2 -> implementa (sem bitstream) -> salva relatorios em
#   Q2/resultats/mc_<f0>_<f1>_<f2>/ -> anota WNS e Fmax de cada dominio.
# Resumo final: Q2/resultats/freq_sweep.csv (uma linha por combinacao).
#
# Uso (Tcl Console do Vivado, com o projeto MULTI-CLOCK aberto; leva ~15 min por combinacao):
#   source D:/Universidade/ENSTA/Robotique/MPSOC/Q2/scripts/q2_freq_sweep.tcl
# Para gerar o bitstream da combinacao escolhida no fim, ponha BITSTREAM 1.

set CONFIGS {
  {111 118 118}
  {111 125 125}
}
set BITSTREAM 0
set OUT D:/Universidade/ENSTA/Robotique/MPSOC/Q2/resultats
# chamado pelo q2_multiclock_flow.tcl: parametros vindos de fora
if {[info exists SWEEP_CONFIGS]}   { set CONFIGS   $SWEEP_CONFIGS }
if {[info exists SWEEP_BITSTREAM]} { set BITSTREAM $SWEEP_BITSTREAM }
if {[info exists SWEEP_OUT]}       { set OUT       $SWEEP_OUT; file mkdir $OUT }

set ps  [get_bd_cells -quiet processing_system7_0]
if {$ps eq ""} {
  open_bd_design [get_files design_1.bd]
  set ps [get_bd_cells processing_system7_0]
}
set csv $OUT/freq_sweep.csv
if {![file exists $csv]} {
  set fh [open $csv w]
  puts $fh "pedido_MHz;real_clk0;real_clk1;real_clk2;WNS0;WNS1;WNS2;Fmax0;Fmax1;Fmax2;celulas_LUT;celulas_FF;todos_ok"
  close $fh
}

# Fmax (MHz) a partir da frequencia real (MHz) e do WNS (ns)
proc fmax {f wns} { return [format %.1f [expr {1000.0 / (1000.0 / $f - $wns)}]] }

foreach cfg $CONFIGS {
  lassign $cfg f0 f1 f2
  set tag mc_${f0}_${f1}_${f2}
  puts "\n===== $tag : pedido NoC=$f0 MB0=$f1 MB1=$f2 MHz ====="

  current_bd_design [get_bd_designs design_1]
  set_property -dict [list CONFIG.PCW_FPGA0_PERIPHERAL_FREQMHZ $f0 \
                           CONFIG.PCW_FPGA1_PERIPHERAL_FREQMHZ $f1 \
                           CONFIG.PCW_FPGA2_PERIPHERAL_FREQMHZ $f2] $ps
  set real {}
  foreach i {0 1 2} {
    lappend real [format %.3f [get_property CONFIG.PCW_ACT_FPGA${i}_PERIPHERAL_FREQMHZ $ps]]
  }
  puts "Frequencias reais: $real MHz"
  validate_bd_design
  save_bd_design

  reset_run synth_1
  if {$BITSTREAM} {
    launch_runs impl_1 -to_step write_bitstream -jobs 4
  } else {
    launch_runs impl_1 -jobs 4
  }
  wait_on_run impl_1
  if {[get_property PROGRESS [get_runs impl_1]] ne "100%"} {
    puts "ERRO: impl_1 nao terminou para $tag. Veja a aba Design Runs."
    continue
  }

  open_run impl_1 -name $tag
  set d $OUT/$tag
  file mkdir $d
  report_utilization -hierarchical -hierarchical_depth 2 -file $d/util_hier.rpt
  report_timing_summary -max_paths 10 -file $d/timing.rpt
  report_cdc -file $d/cdc.rpt
  report_power -file $d/power.rpt

  set wns {}; set fm {}; set ok 1
  foreach i {0 1 2} {
    set p [get_timing_paths -quiet -setup -max_paths 1 -group clk_fpga_$i]
    set s [expr {$p eq "" ? "NA" : [get_property SLACK $p]}]
    lappend wns $s
    if {$s eq "NA"} { lappend fm NA; continue }
    if {$s < 0} { set ok 0 }
    lappend fm [fmax [lindex $real $i] $s]
  }
  set lut [llength [get_cells -hier -filter {PRIMITIVE_GROUP == LUT}]]
  set ff  [llength [get_cells -hier -filter {PRIMITIVE_GROUP == FLOP_LATCH}]]

  set fh [open $csv a]
  puts $fh [join [concat [list "$f0/$f1/$f2"] $real $wns $fm [list $lut $ff $ok]] ";"]
  close $fh
  puts "RESULTADO $tag: real=$real MHz  WNS=$wns ns  Fmax=$fm MHz  [expr {$ok ? {OK} : {VIOLACAO}}]"
  close_design
}
puts "\nResumo em $csv"
