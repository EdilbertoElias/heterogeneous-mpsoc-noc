# Q2.4b - variantes do MicroBlaze (guia Parte F).
# Para cada variante: copia o projeto BASE -> variantes/q2_<v>/, muda OS DOIS MicroBlaze,
# implementa ate o bitstream, salva relatorios em resultats/<v>/, exporta o .xsa
# (para a Q3) e acrescenta uma linha em resultats/mb_variants.csv.
#
# Uso recomendado (sem interface, ~15-20 min por variante): feche o projeto base no
# Vivado e execute  Q2\scripts\run_mb_variants.bat
# Tambem funciona na interface:  source .../Q2/scripts/q2_mb_variants.tcl
#
# DRYRUN 1 = so cria as copias e valida o block design (rapido, para testar o script).

if {![info exists DRYRUN]} { set DRYRUN 0 }
set JOBS 4
if {![info exists Q2]} { set Q2 D:/Universidade/ENSTA/Robotique/MPSOC/Q2 }
# projeto de partida: o multi-clock final (NoC 111 MHz, MicroBlaze 125 MHz)
if {![info exists BASE]} { set BASE $Q2/variantes/q2_multiclock/q2_multiclock.xpr }

# nome  {parametros aplicados aos dois MicroBlaze}
set VARIANTS {
  v1_barrel {CONFIG.C_USE_BARREL 1}
  v2_mul    {CONFIG.C_USE_HW_MUL 1}
  v3_div    {CONFIG.C_USE_DIV 1}
  v4_fpu    {CONFIG.C_USE_FPU 1}
  v5_btc    {CONFIG.C_USE_BRANCH_TARGET_CACHE 1}
  v6_full   {CONFIG.C_USE_BARREL 1 CONFIG.C_USE_HW_MUL 1 CONFIG.C_USE_DIV 1
             CONFIG.C_USE_FPU 1 CONFIG.C_USE_BRANCH_TARGET_CACHE 1}
}
# para rodar so algumas, sobrescreva antes do source:  set ONLY {v2_mul v4_fpu}
if {![info exists ONLY]} { set ONLY {} }

# numero da linha "| <nome> | N |" de um report_utilization em texto
proc util_num {txt name} {
  if {[regexp "\\|\\s*${name}\\*?\\s*\\|\\s*(\[0-9.\]+)" $txt -> n]} { return $n }
  return NA
}

set csv $Q2/resultats/mb_variants.csv
if {![file exists $csv]} {
  set fh [open $csv w]
  puts $fh "variante;LUT_total;FF_total;DSP_total;BRAM_total;LUT_mb0;FF_mb0;DSP_mb0;WNS_noc;WNS_mb0;WNS_mb1;Fmax_noc;Fmax_mb0;Fmax_mb1;timing_ok"
  close $fh
}

# variantes ja medidas (linha no CSV) sao puladas: rodar de novo continua de onde parou
set fh [open $csv r]; set feitas [read $fh]; close $fh

foreach {v params} $VARIANTS {
  if {[llength $ONLY] && [lsearch $ONLY $v] < 0} { continue }
  if {[regexp -line "^${v};" $feitas]} { puts "$v ja esta no CSV, pulando"; continue }
  puts "\n================ $v : $params ================"
  if {[llength [get_projects -quiet]]} { close_project }
  open_project $BASE
  save_project_as q2_$v $Q2/variantes/q2_$v -exclude_run_results -force

  open_bd_design [get_files design_1.bd]
  foreach mb {microblaze_0 microblaze_1} {
    set_property -dict $params [get_bd_cells $mb]
  }
  validate_bd_design
  save_bd_design
  if {$DRYRUN} {
    foreach mb {microblaze_0 microblaze_1} {
      puts "DRYRUN $v $mb: BARREL=[get_property CONFIG.C_USE_BARREL [get_bd_cells $mb]]\
 MUL=[get_property CONFIG.C_USE_HW_MUL [get_bd_cells $mb]] DIV=[get_property CONFIG.C_USE_DIV [get_bd_cells $mb]]\
 FPU=[get_property CONFIG.C_USE_FPU [get_bd_cells $mb]] BTC=[get_property CONFIG.C_USE_BRANCH_TARGET_CACHE [get_bd_cells $mb]]"
    }
    close_project
    continue
  }

  reset_run synth_1
  # o erro intermitente "Could not open 'C'" as vezes derruba uma sintese de IP: tenta de novo
  for {set tent 1} {$tent <= 3} {incr tent} {
    if {[catch {
      launch_runs impl_1 -to_step write_bitstream -jobs $JOBS
      wait_on_run impl_1
    } err]} { puts "AVISO ($v, tentativa $tent): $err" }
    if {[get_property PROGRESS [get_runs impl_1]] eq "100%"} { break }
    foreach r [get_runs -filter {IS_SYNTHESIS && PROGRESS != "100%"}] { catch {reset_run $r} }
    catch {reset_run impl_1}
  }
  if {[get_property PROGRESS [get_runs impl_1]] ne "100%"} {
    puts "ERRO: $v nao terminou. Veja variantes/q2_$v/q2_$v.runs/impl_1/runme.log"
    close_project
    continue
  }

  open_run impl_1
  set d $Q2/resultats/$v
  file mkdir $d
  report_utilization -hierarchical -hierarchical_depth 2 -file $d/util_hier.rpt
  report_timing_summary -max_paths 10 -file $d/timing.rpt
  report_power -file $d/power.rpt
  write_hw_platform -fixed -include_bit -force $Q2/variantes/q2_$v/design_1_wrapper.xsa

  set all [report_utilization -return_string]
  set mb0 [report_utilization -cells [get_cells design_1_i/microblaze_0] -return_string]

  set ps [get_cells design_1_i/processing_system7_0]
  set wns {}; set fm {}; set ok 1
  foreach i {0 1 2} {
    set p [get_timing_paths -quiet -setup -max_paths 1 -group clk_fpga_$i]
    if {$p eq ""} { lappend wns NA; lappend fm NA; continue }
    set s [get_property SLACK $p]
    set T [get_property PERIOD [get_clocks clk_fpga_$i]]
    if {$s < 0} { set ok 0 }
    lappend wns $s
    lappend fm [format %.1f [expr {1000.0 / ($T - $s)}]]
  }

  set row [list $v \
    [util_num $all "Slice LUTs"] [util_num $all "Slice Registers"] [util_num $all "DSPs"] [util_num $all "Block RAM Tile"] \
    [util_num $mb0 "Slice LUTs"] [util_num $mb0 "Slice Registers"] [util_num $mb0 "DSPs"]]
  set fh [open $csv a]
  puts $fh [join [concat $row $wns $fm [list $ok]] ";"]
  close $fh
  puts "RESULTADO $v: WNS(noc/mb0/mb1)=$wns  Fmax=$fm MHz  [expr {$ok ? {OK} : {VIOLACAO DE TIMING}}]"
  close_project
}
puts "\nFim. Resumo em $csv"
