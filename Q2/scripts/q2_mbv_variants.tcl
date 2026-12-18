# Extensao RISC-V: troca os 2 MicroBlaze pelo MicroBlaze V (IP microblaze_riscv) no
# sistema multi-clock final (NoC 111,1 MHz, MicroBlaze 125 MHz).
# Mantem: mesmos nomes de celula (microblaze_0/1), LMB, M_AXI_DP -> clock converter -> NoC,
# debug no mdm_0, clock/reset de cada dominio e o mapa de enderecos.
# O mdm_0 classico vira MDM V (mdm_riscv, 2 portas): o MicroBlaze V nao valida com o MDM classico.
# Para cada variante: copia o projeto -> variantes/q2_<v>/, implementa ate o bitstream,
# relatorios em resultats/<v>/, .xsa com bit, linha em resultats/mbv_variants.csv.
#
# Uso: vivado -mode batch -source q2_mbv_variants.tcl   (ou  set ONLY {mbv_fpu}  antes do source)
# Em outro computador, antes do source:
#   set Q2   <pasta onde criar variantes/ e resultats/>
#   set BASE <.xpr do projeto multi-clock 111/125/125 MHz (FCLK0 = NoC, FCLK1/2 = MicroBlaze)>
#   set DRYRUN 1   para so trocar os processadores e validar o block design, sem implementar

if {![info exists DRYRUN]} { set DRYRUN 0 }
set JOBS 2
if {![info exists Q2]} { set Q2 D:/Universidade/ENSTA/Robotique/MPSOC/Q2 }
if {![info exists BASE]} { set BASE $Q2/variantes/q2_multiclock/q2_multiclock.xpr }

# "sem opcoes" = RV32I: sem M (mul/div), sem F, sem C, sem A.
# Barrel shifter: o MicroBlaze V so aceita 1 ou 2 (shifts fazem parte do RV32I); fica no padrao 1.
# Contadores (Zicntr) e o debug ficam como no padrao do IP.
set COMUM {CONFIG.C_D_AXI 1 CONFIG.C_D_LMB 1 CONFIG.C_I_LMB 1 CONFIG.C_DEBUG_ENABLED 1 CONFIG.C_DEBUG_INTERFACE 0
           CONFIG.C_USE_MULDIV 0 CONFIG.C_USE_COMPRESSION 0 CONFIG.C_USE_ATOMIC 0
           CONFIG.C_USE_ICACHE 0 CONFIG.C_USE_DCACHE 0 CONFIG.C_USE_MMU 0 CONFIG.C_USE_BRANCH_TARGET_CACHE 0}
# mbv_fpu = RV32IMF: no MicroBlaze V a FPU (F) exige a extensao M (mul/div, STANDARD = 1).
if {![info exists VARIANTS]} {
set VARIANTS {
  mbv_base {CONFIG.C_USE_FPU 0}
  mbv_fpu  {CONFIG.C_USE_MULDIV 1 CONFIG.C_USE_FPU 1}
}
}
# FMB (opcional, MHz): muda o clock dos dois MicroBlaze (FCLK1 e FCLK2); o NoC (FCLK0) fica em 111,1.
# O PS divide 1000 MHz por inteiros: 125 (/8), 111,1 (/9), 100 (/10).
if {![info exists FMB]} { set FMB {} }
if {![info exists ONLY]} { set ONLY {} }

proc util_num {txt name} {
  if {[regexp "\\|\\s*${name}\\*?\\s*\\|\\s*(\[0-9.\]+)" $txt -> n]} { return $n }
  return NA
}
# pino de saida (driver) de uma net
proc driver {net} {
  foreach p [get_bd_pins -quiet -of $net] { if {[get_property DIR $p] eq "O"} { return $p } }
  return ""
}

# troca a celula mb (MicroBlaze classico) por um MicroBlaze V com o mesmo nome
proc troca_mb {mb cfg} {
  set c [get_bd_cells $mb]
  # 1. guarda as ligacoes
  set intf {}
  foreach bi {DEBUG DLMB ILMB M_AXI_DP} {
    set n [get_bd_intf_nets -quiet -of [get_bd_intf_pins $mb/$bi]]
    if {$n eq ""} { error "$mb/$bi nao esta ligado" }
    set peer ""
    foreach p [get_bd_intf_pins -of $n] { if {$p ne "/$mb/$bi"} { set peer $p } }
    lappend intf $bi $peer
  }
  set clk [driver [get_bd_nets -of [get_bd_pins $mb/Clk]]]
  set rst [driver [get_bd_nets -of [get_bd_pins $mb/Reset]]]
  # 2. guarda o mapa de enderecos (Data e Instruction)
  set segs {}
  foreach sp {Data Instruction} {
    foreach s [get_bd_addr_segs -quiet -of [get_bd_addr_spaces $mb/$sp]] {
      lappend segs $sp [get_bd_addr_segs -of $s] [get_property OFFSET $s] [get_property RANGE $s]
    }
  }
  puts "TROCA $mb: intf=$intf clk=$clk rst=$rst"
  puts "TROCA $mb: segs=$segs"
  # 3. troca
  delete_bd_objs $c
  set n [create_bd_cell -type ip -vlnv xilinx.com:ip:microblaze_riscv:1.0 $mb]
  set_property -dict $cfg $n
  foreach {bi peer} $intf { connect_bd_intf_net [get_bd_intf_pins $mb/$bi] [get_bd_intf_pins $peer] }
  connect_bd_net [get_bd_pins $clk] [get_bd_pins $mb/Clk]
  connect_bd_net [get_bd_pins $rst] [get_bd_pins $mb/Reset]
  # 4. mesmo mapa de enderecos
  foreach {sp slave off rng} $segs {
    assign_bd_address -target_address_space [get_bd_addr_spaces $mb/$sp] -offset $off -range $rng $slave
  }
  foreach sp {Data Instruction} {
    foreach s [get_bd_addr_segs -quiet -of [get_bd_addr_spaces $mb/$sp]] {
      puts "MAPA $mb/$sp: [get_bd_addr_segs -of $s] [get_property OFFSET $s] [get_property RANGE $s]"
    }
  }
}

# o MicroBlaze V exige o MDM V (mdm_riscv): troca o mdm_0 classico, mesmo nome, 2 portas
proc troca_mdm {} {
  # a net do Debug_SYS_Rst (para os 3 proc_sys_reset) continua existindo depois de apagar o MDM
  set rnet [get_bd_nets -quiet -of [get_bd_pins mdm_0/Debug_SYS_Rst]]
  delete_bd_objs [get_bd_cells mdm_0]
  set m [create_bd_cell -type ip -vlnv xilinx.com:ip:mdm_riscv:1.0 mdm_0]
  catch {set_property -dict {CONFIG.C_MB_DBG_PORTS 2 CONFIG.C_USE_UART 0} $m} e
  puts "MDM V: [list_property $m CONFIG.C_*]"
  foreach k {C_MB_DBG_PORTS C_USE_UART C_DBG_REG_ACCESS C_DBG_MEM_ACCESS} { catch {puts "MDM V $k=[get_property CONFIG.$k $m]"} }
  puts "MDM V pinos: [get_bd_pins -of $m]"
  puts "MDM V intf: [get_bd_intf_pins -of $m]"
  connect_bd_intf_net [get_bd_intf_pins mdm_0/MBDEBUG_0] [get_bd_intf_pins microblaze_0/DEBUG]
  connect_bd_intf_net [get_bd_intf_pins mdm_0/MBDEBUG_1] [get_bd_intf_pins microblaze_1/DEBUG]
  if {$rnet ne ""} { connect_bd_net -net $rnet [get_bd_pins mdm_0/Debug_SYS_Rst] }
  puts "MDM V reset: [get_bd_pins -of [get_bd_nets -of [get_bd_pins mdm_0/Debug_SYS_Rst]]]"
}

set csv $Q2/resultats/mbv_variants.csv
if {![file exists $csv]} {
  set fh [open $csv w]
  puts $fh "variante;LUT_total;FF_total;DSP_total;BRAM_total;LUT_mb0;FF_mb0;DSP_mb0;WNS_noc;WNS_mb0;WNS_mb1;Fmax_noc;Fmax_mb0;Fmax_mb1;timing_ok"
  close $fh
}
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
    troca_mb $mb $COMUM
    # em segundo passo: o F so e aceito com o M ligado (o IP restringe C_USE_FPU a 0 se C_USE_MULDIV = 0)
    set_property -dict $params [get_bd_cells $mb]
  }
  troca_mdm
  if {$FMB ne ""} {
    set_property -dict [list CONFIG.PCW_FPGA1_PERIPHERAL_FREQMHZ $FMB CONFIG.PCW_FPGA2_PERIPHERAL_FREQMHZ $FMB] [get_bd_cells processing_system7_0]
  }
  validate_bd_design
  save_bd_design
  set ps [get_bd_cells processing_system7_0]
  puts "CLOCKS $v: FCLK0=[get_property CONFIG.PCW_FPGA0_PERIPHERAL_FREQMHZ $ps] FCLK1=[get_property CONFIG.PCW_FPGA1_PERIPHERAL_FREQMHZ $ps] FCLK2=[get_property CONFIG.PCW_FPGA2_PERIPHERAL_FREQMHZ $ps]"
  foreach mb {microblaze_0 microblaze_1} {
    puts "CONFIG $v $mb: [get_property VLNV [get_bd_cells $mb]] FPU=[get_property CONFIG.C_USE_FPU [get_bd_cells $mb]]\
 MULDIV=[get_property CONFIG.C_USE_MULDIV [get_bd_cells $mb]] BARREL=[get_property CONFIG.C_USE_BARREL [get_bd_cells $mb]]"
  }
  if {$DRYRUN} { close_project; continue }

  # sintese global (evita a falha intermitente dos runs OOC em paralelo)
  set_property synth_checkpoint_mode None [get_files design_1.bd]
  generate_target all [get_files design_1.bd]
  reset_run synth_1
  for {set tent 1} {$tent <= 3} {incr tent} {
    if {[catch { launch_runs impl_1 -to_step write_bitstream -jobs $JOBS; wait_on_run impl_1 } err]} { puts "AVISO ($v, tentativa $tent): $err" }
    if {[get_property PROGRESS [get_runs impl_1]] eq "100%"} { break }
    catch {reset_run synth_1}
  }
  if {[get_property PROGRESS [get_runs impl_1]] ne "100%"} {
    puts "ERRO: $v nao terminou. Veja variantes/q2_$v/q2_$v.runs/impl_1/runme.log"
    close_project; continue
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
  set row [list $v [util_num $all "Slice LUTs"] [util_num $all "Slice Registers"] [util_num $all "DSPs"] [util_num $all "Block RAM Tile"] \
    [util_num $mb0 "Slice LUTs"] [util_num $mb0 "Slice Registers"] [util_num $mb0 "DSPs"]]
  set fh [open $csv a]; puts $fh [join [concat $row $wns $fm [list $ok]] ";"]; close $fh
  puts "RESULTADO $v: WNS(noc/mb0/mb1)=$wns  Fmax=$fm MHz  [expr {$ok ? {OK} : {VIOLACAO DE TIMING}}]"
  close_project
}
puts "\nFim. Resumo em $csv"
