# Q2.4a - fluxo completo e reproduzivel da etapa multi-clock (guia E0 + E2 + E3):
#   1. copia o projeto base (Q2.2/Q2.3) para variantes/<NAME>/
#   2. crossbar mono-thread (E0)
#   3. multi-clock: q2_multiclock.tcl (FCLK1/2, resets, clock converters) (E2)
#   4. varredura de frequencias: q2_freq_sweep.tcl, relatorios em resultats/<NAME>/ (E3)
#   5. configuracao final: bitstream + .xsa em variantes/<NAME>/design_1_wrapper.xsa
#
# Uso: Q2\scripts\run_multiclock.bat   (sem interface; ~15 min por combinacao + bitstream final)
# DRYRUN 1 = so monta e valida o block design (passos 1-3), sem implementar.

if {![info exists DRYRUN]} { set DRYRUN 0 }
if {![info exists Q2]}     { set Q2 D:/Universidade/ENSTA/Robotique/MPSOC/Q2 }
set SRC   $Q2/Project/q2_multicore/q2_multicore.xpr
# nome diferente de q2_multiclock para nao sobrescrever o projeto feito a mao
set NAME  q2_multiclock_rep
set CONFIGS {
  {100 100 100}
  {111 118 118}
  {111 125 125}
}
set FINAL {111 125 125}
set S [file dirname [file normalize [info script]]]

# 1. copia
if {[llength [get_projects -quiet]]} { close_project }
open_project $SRC
save_project_as $NAME $Q2/variantes/$NAME -exclude_run_results -force
open_bd_design [get_files design_1.bd]

# 2. crossbar mono-thread
set_property -dict {CONFIG.S00_SINGLE_THREAD 1 CONFIG.S01_SINGLE_THREAD 1 CONFIG.S02_SINGLE_THREAD 1} \
  [get_bd_cells axi_crossbar_0]

# 3. multi-clock (valida e salva o block design)
source $S/q2_multiclock.tcl

if {$DRYRUN} {
  puts "DRYRUN: crossbar S00..S02_SINGLE_THREAD = [get_property CONFIG.S00_SINGLE_THREAD [get_bd_cells axi_crossbar_0]]\
 [get_property CONFIG.S01_SINGLE_THREAD [get_bd_cells axi_crossbar_0]] [get_property CONFIG.S02_SINGLE_THREAD [get_bd_cells axi_crossbar_0]]"
  foreach p {microblaze_0/Clk microblaze_1/Clk microblaze_0/Reset axi_clock_converter_0/m_axi_aclk} {
    puts "DRYRUN: $p -> [get_bd_nets -of_objects [get_bd_pins $p]]"
  }
  close_project
  return
}

# 4. varredura (sem bitstream)
set SWEEP_OUT     $Q2/resultats/$NAME
set SWEEP_CONFIGS $CONFIGS
set SWEEP_BITSTREAM 0
source $S/q2_freq_sweep.tcl

# 5. configuracao final: bitstream + .xsa
set SWEEP_CONFIGS [list $FINAL]
set SWEEP_BITSTREAM 1
set SWEEP_OUT $Q2/resultats/$NAME/final
source $S/q2_freq_sweep.tcl
open_run impl_1
write_hw_platform -fixed -include_bit -force $Q2/variantes/$NAME/design_1_wrapper.xsa
close_project
unset SWEEP_OUT SWEEP_CONFIGS SWEEP_BITSTREAM
puts "\nFim. Resumo em $Q2/resultats/$NAME/freq_sweep.csv ; .xsa em variantes/$NAME/"
