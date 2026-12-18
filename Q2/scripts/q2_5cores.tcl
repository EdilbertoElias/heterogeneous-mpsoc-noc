# Extensao 5 nucleos (slide 20): 1 ARM + 4 MicroBlaze, a partir da v4_fpu (multi-clock, FPU).
# Acrescenta microblaze_2 e microblaze_3, copias exatas de microblaze_0 e microblaze_1
# (mesma configuracao, LMB de 32 KB cada), e mais 2 BRAM no NoC:
#   BRAM0 0x4000_0000 | BRAM1 0x4200_0000 | BRAM2 0x4400_0000 | BRAM3 0x4600_0000 | BRAM4 0x4800_0000  (8 KB cada)
# Crossbar SAMD 3x3 -> 5x5. MDM 2 -> 4 portas.
# Clocks: microblaze_2 no dominio do microblaze_0 (FCLK1), microblaze_3 no do microblaze_1 (FCLK2);
# cada copia usa o mesmo clock e o mesmo reset do original (clock converter + protocol converter iguais).
# Todos os 4 MicroBlaze enxergam as 5 BRAM; o ARM tambem.
#
# Uso: vivado -mode batch -source q2_5cores.tcl     (set DRYRUN 1 antes: so monta e valida o block design)
# Em outro computador: set Q2 <pasta> ; set BASE <.xpr da v4_fpu>

if {![info exists DRYRUN]} { set DRYRUN 0 }
set JOBS 2
if {![info exists Q2]} { set Q2 D:/Universidade/ENSTA/Robotique/MPSOC/Q2 }
if {![info exists BASE]} { set BASE $Q2/variantes/q2_v4_fpu/q2_v4_fpu.xpr }
set v 5cores_v4_fpu

proc util_num {txt name} {
  if {[regexp "\\|\\s*${name}\\*?\\s*\\|\\s*(\[0-9.\]+)" $txt -> n]} { return $n }
  return NA
}
# copia a celula src com o nome dst (mesma configuracao; hierarquias copiam o conteudo)
proc copia {src dst} {
  set antes [get_bd_cells -quiet /*]
  copy_bd_objs / [get_bd_cells /$src]
  set novas {}
  foreach c [get_bd_cells -quiet /*] { if {[lsearch -exact $antes $c] < 0} { lappend novas $c } }
  if {[llength $novas] != 1} { error "copia $src: esperava 1 celula nova, veio $novas" }
  set c [lindex $novas 0]
  if {[get_property NAME $c] ne $dst} { set_property NAME $dst $c }
  if {[get_property NAME $c] ne $dst} { error "copia $src: ficou [get_property NAME $c], nao $dst" }
  puts "COPIA $src -> $dst"
}
# liga cada pino (nao-interface) de dst a mesma net do pino de mesmo nome em src: mesmo clock, mesmo reset
proc espelha_pinos {src dst} {
  foreach p [get_bd_pins -quiet /$src/*] {
    set nome [get_property NAME $p]
    set net [get_bd_nets -quiet -of $p]
    if {$net eq ""} { continue }
    set q [get_bd_pins -quiet /$dst/$nome]
    if {$q eq "" || [get_bd_nets -quiet -of $q] ne ""} { continue }
    connect_bd_net -net $net $q
    puts "  $dst/$nome <- $net"
  }
}
proc liga {a b} {
  if {[get_bd_intf_nets -quiet -of [get_bd_intf_pins $a]] ne ""} { return }
  connect_bd_intf_net [get_bd_intf_pins $a] [get_bd_intf_pins $b]
}

if {[llength [get_projects -quiet]]} { close_project }
open_project $BASE
save_project_as q2_$v $Q2/variantes/q2_$v -exclude_run_results -force
open_bd_design [get_files design_1.bd]

# NoC 5x5
set xb [get_bd_cells axi_crossbar_0]
set_property -dict {CONFIG.NUM_SI 5 CONFIG.NUM_MI 5 CONFIG.S03_SINGLE_THREAD 1 CONFIG.S04_SINGLE_THREAD 1} $xb
# MDM com 4 portas
set_property CONFIG.C_MB_DBG_PORTS 4 [get_bd_cells mdm_0]

# k = numero do novo MicroBlaze (2, 3); s = original copiado (0, 1); b = BRAM nova (3, 4)
foreach {k s b} {2 0 3  3 1 4} {
  set pcs [expr {$s + 1}]
  copia microblaze_$s                microblaze_$k
  copia microblaze_${s}_local_memory microblaze_${k}_local_memory
  copia axi_clock_converter_$s       axi_clock_converter_$k
  copia axi_protocol_convert_$pcs    axi_protocol_convert_$b
  copia axi_bram_ctrl_0              axi_bram_ctrl_$b
  copia blk_mem_gen_0                blk_mem_gen_$b
  # interfaces
  liga microblaze_$k/DLMB microblaze_${k}_local_memory/DLMB
  liga microblaze_$k/ILMB microblaze_${k}_local_memory/ILMB
  liga microblaze_$k/M_AXI_DP axi_clock_converter_$k/S_AXI
  liga axi_clock_converter_$k/M_AXI axi_protocol_convert_$b/S_AXI
  liga axi_protocol_convert_$b/M_AXI axi_crossbar_0/S0${b}_AXI
  liga axi_crossbar_0/M0${b}_AXI axi_bram_ctrl_$b/S_AXI
  liga axi_bram_ctrl_$b/BRAM_PORTA blk_mem_gen_$b/BRAM_PORTA
  liga mdm_0/MBDEBUG_$k microblaze_$k/DEBUG
  # clocks e resets iguais aos do original
  espelha_pinos microblaze_$s                microblaze_$k
  espelha_pinos microblaze_${s}_local_memory microblaze_${k}_local_memory
  espelha_pinos axi_clock_converter_$s       axi_clock_converter_$k
  espelha_pinos axi_protocol_convert_$pcs    axi_protocol_convert_$b
  espelha_pinos axi_bram_ctrl_0              axi_bram_ctrl_$b
}

# mapa de enderecos
set BR {0 0x40000000 1 0x42000000 2 0x44000000 3 0x46000000 4 0x48000000}
foreach m {processing_system7_0 microblaze_0 microblaze_1 microblaze_2 microblaze_3} {
  foreach {i off} $BR {
    set seg [get_bd_addr_segs axi_bram_ctrl_$i/S_AXI/Mem0]
    set ja 0
    foreach s [get_bd_addr_segs -quiet -of [get_bd_addr_spaces $m/Data]] {
      if {[get_bd_addr_segs -of $s] eq $seg} { set ja 1 }
    }
    if {!$ja} { assign_bd_address -target_address_space [get_bd_addr_spaces $m/Data] -offset $off -range 8K $seg }
  }
}
foreach k {2 3} {
  foreach {sp c} {Data dlmb Instruction ilmb} {
    set seg [get_bd_addr_segs microblaze_${k}_local_memory/${c}_bram_if_cntlr/SLMB/Mem]
    set ja 0
    foreach s [get_bd_addr_segs -quiet -of [get_bd_addr_spaces microblaze_$k/$sp]] {
      if {[get_bd_addr_segs -of $s] eq $seg} { set ja 1 }
    }
    if {!$ja} { assign_bd_address -target_address_space [get_bd_addr_spaces microblaze_$k/$sp] -offset 0 -range 32K $seg }
  }
}
foreach m {processing_system7_0 microblaze_0 microblaze_1 microblaze_2 microblaze_3} {
  foreach sp {Data Instruction} {
    foreach s [get_bd_addr_segs -quiet -of [get_bd_addr_spaces -quiet $m/$sp]] {
      puts "MAPA $m/$sp: [get_bd_addr_segs -of $s] [get_property OFFSET $s] [get_property RANGE $s]"
    }
  }
}

validate_bd_design
save_bd_design
foreach mb {microblaze_0 microblaze_1 microblaze_2 microblaze_3} {
  set c [get_bd_cells $mb]
  puts "CONFIG $mb: FPU=[get_property CONFIG.C_USE_FPU $c] HW_MUL=[get_property CONFIG.C_USE_HW_MUL $c]\
 BARREL=[get_property CONFIG.C_USE_BARREL $c] DIV=[get_property CONFIG.C_USE_DIV $c]\
 clk=[get_bd_nets -of [get_bd_pins $mb/Clk]] rst=[get_bd_nets -of [get_bd_pins $mb/Reset]]"
}
if {$DRYRUN} { puts "DRYRUN ok"; close_project; return }

set_property synth_checkpoint_mode None [get_files design_1.bd]
generate_target all [get_files design_1.bd]
reset_run synth_1
for {set tent 1} {$tent <= 3} {incr tent} {
  if {[catch { launch_runs impl_1 -to_step write_bitstream -jobs $JOBS; wait_on_run impl_1 } err]} { puts "AVISO (tentativa $tent): $err" }
  if {[get_property PROGRESS [get_runs impl_1]] eq "100%"} { break }
  catch {reset_run synth_1}
}
if {[get_property PROGRESS [get_runs impl_1]] ne "100%"} {
  puts "ERRO: nao terminou. Veja variantes/q2_$v/q2_$v.runs/impl_1/runme.log"
  close_project; return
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
set hold [get_property SLACK [get_timing_paths -hold -max_paths 1]]
if {$hold < 0} { set ok 0 }
set row [list $v [util_num $all "Slice LUTs"] [util_num $all "Slice Registers"] [util_num $all "DSPs"] [util_num $all "Block RAM Tile"] \
  [util_num $mb0 "Slice LUTs"] [util_num $mb0 "Slice Registers"] [util_num $mb0 "DSPs"]]
set fh [open $Q2/resultats/5cores.csv w]
puts $fh "variante;LUT_total;FF_total;DSP_total;BRAM_total;LUT_mb0;FF_mb0;DSP_mb0;WNS_noc;WNS_mb02;WNS_mb13;Fmax_noc;Fmax_mb02;Fmax_mb13;timing_ok"
puts $fh [join [concat $row $wns $fm [list $ok]] ";"]; close $fh
puts "RESULTADO $v: WNS(noc/mb0+2/mb1+3)=$wns WHS=$hold Fmax=$fm MHz [expr {$ok ? {OK} : {VIOLACAO DE TIMING}}]"
close_project
