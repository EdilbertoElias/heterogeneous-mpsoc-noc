# Q2 - multicore 1 ARM (Cortex-A9) + 2 MicroBlaze minimos no NoC 3x3 (Zybo Z7-20)
# Uso (PowerShell):
#   Remove-Item Env:NoDefaultCurrentDirectoryInExePath -ErrorAction SilentlyContinue
#   cmd /c "D:\Programas\AMD\2026.1\Vivado\bin\vivado.bat -mode batch -source q2_base.tcl -tclargs <pasta> [impl]"
# <pasta>: onde criar o projeto (use um caminho curto, ex. D:/mpsoc/q2). "impl" roda ate o bitstream.

set out  [expr {[llength $argv] > 0 ? [lindex $argv 0] : "D:/mpsoc/q2"}]
set impl [expr {[lindex $argv 1] eq "impl"}]
set dir  [file dirname [file normalize [info script]]]

create_project -force q2_multicore $out/q2_multicore -part xc7z020clg400-1
set board [lindex [get_board_parts -quiet *zybo-z7-20*] end]
if {$board ne ""} {
  set_property board_part $board [current_project]
} else {
  puts "AVISO: board file da Zybo Z7-20 nao instalado (guia A1). PS7 sem preset: serve para Q2.3, nao para a placa."
}
create_bd_design design_1

# ---------- ARM (Q2.1) ----------
create_bd_cell -type ip -vlnv xilinx.com:ip:processing_system7:5.5 processing_system7_0
apply_bd_automation -rule xilinx.com:bd_rule:processing_system7 \
  -config [list make_external "FIXED_IO, DDR" apply_board_preset [expr {$board ne "" ? 1 : 0}]] \
  [get_bd_cells processing_system7_0]
set_property -dict {CONFIG.PCW_USE_M_AXI_GP0 1 CONFIG.PCW_FPGA0_PERIPHERAL_FREQMHZ 100} \
  [get_bd_cells processing_system7_0]
set clk [get_bd_pins processing_system7_0/FCLK_CLK0]
connect_bd_net $clk [get_bd_pins processing_system7_0/M_AXI_GP0_ACLK]

# ---------- clock/reset ----------
create_bd_cell -type ip -vlnv xilinx.com:ip:proc_sys_reset:5.0 rst_ps7_0_100M
connect_bd_net $clk [get_bd_pins rst_ps7_0_100M/slowest_sync_clk]
connect_bd_net [get_bd_pins processing_system7_0/FCLK_RESET0_N] [get_bd_pins rst_ps7_0_100M/ext_reset_in]

# ---------- NoC 3x3 (igual a Q1) ----------
create_bd_cell -type ip -vlnv xilinx.com:ip:axi_crossbar:2.1 axi_crossbar_0
set_property -dict {CONFIG.NUM_SI 3 CONFIG.NUM_MI 3 CONFIG.CONNECTIVITY_MODE SAMD} [get_bd_cells axi_crossbar_0]
connect_bd_net $clk [get_bd_pins axi_crossbar_0/aclk]
connect_bd_net [get_bd_pins rst_ps7_0_100M/interconnect_aresetn] [get_bd_pins axi_crossbar_0/aresetn]
for {set i 0} {$i < 3} {incr i} {
  create_bd_cell -type ip -vlnv xilinx.com:ip:axi_bram_ctrl:4.1 axi_bram_ctrl_$i
  set_property CONFIG.SINGLE_PORT_BRAM 1 [get_bd_cells axi_bram_ctrl_$i]
  create_bd_cell -type ip -vlnv xilinx.com:ip:blk_mem_gen:8.4 blk_mem_gen_$i
  connect_bd_intf_net [get_bd_intf_pins axi_bram_ctrl_$i/BRAM_PORTA] [get_bd_intf_pins blk_mem_gen_$i/BRAM_PORTA]
  connect_bd_intf_net [get_bd_intf_pins axi_crossbar_0/M0${i}_AXI] [get_bd_intf_pins axi_bram_ctrl_$i/S_AXI]
  connect_bd_net $clk [get_bd_pins axi_bram_ctrl_$i/s_axi_aclk]
  connect_bd_net [get_bd_pins rst_ps7_0_100M/peripheral_aresetn] [get_bd_pins axi_bram_ctrl_$i/s_axi_aresetn]
}

# conversor de protocolo: mestre -> conversor -> entrada do crossbar
proc conv {i src} {
  global clk
  set c axi_protocol_convert_$i
  create_bd_cell -type ip -vlnv xilinx.com:ip:axi_protocol_converter:2.1 $c
  connect_bd_intf_net [get_bd_intf_pins $src] [get_bd_intf_pins $c/S_AXI]
  connect_bd_intf_net [get_bd_intf_pins $c/M_AXI] [get_bd_intf_pins axi_crossbar_0/S0${i}_AXI]
  connect_bd_net $clk [get_bd_pins $c/aclk]
  connect_bd_net [get_bd_pins rst_ps7_0_100M/interconnect_aresetn] [get_bd_pins $c/aresetn]
}
conv 0 processing_system7_0/M_AXI_GP0

# ---------- 2 MicroBlaze sem opcoes (Q2.2) ----------
create_bd_cell -type ip -vlnv xilinx.com:ip:mdm:3.2 mdm_1
set_property CONFIG.C_MB_DBG_PORTS 2 [get_bd_cells mdm_1]
connect_bd_net [get_bd_pins mdm_1/Debug_SYS_Rst] [get_bd_pins rst_ps7_0_100M/mb_debug_sys_rst]

for {set k 0} {$k < 2} {incr k} {
  set mb microblaze_$k
  create_bd_cell -type ip -vlnv xilinx.com:ip:microblaze:11.0 $mb
  apply_bd_automation -rule xilinx.com:bd_rule:microblaze \
    -config {local_mem "32KB" ecc "None" cache "None" debug_module "None" axi_periph "Enabled" axi_intc "0" clk "None"} \
    [get_bd_cells $mb]
  set_property -dict [list CONFIG.C_USE_BARREL 0 CONFIG.C_USE_HW_MUL 0 CONFIG.C_USE_DIV 0 \
    CONFIG.C_USE_FPU 0 CONFIG.C_USE_BRANCH_TARGET_CACHE 0 CONFIG.C_USE_MMU 0 \
    CONFIG.C_USE_ICACHE 0 CONFIG.C_USE_DCACHE 0 CONFIG.C_D_AXI 1 CONFIG.C_DEBUG_ENABLED 1] [get_bd_cells $mb]
  connect_bd_net $clk [get_bd_pins $mb/Clk]
  connect_bd_net [get_bd_pins rst_ps7_0_100M/mb_reset] [get_bd_pins $mb/Reset]
  connect_bd_intf_net [get_bd_intf_pins mdm_1/MBDEBUG_$k] [get_bd_intf_pins $mb/DEBUG]
  # o clock da memoria local ja vem ligado pela automacao; o reset nao (o bloco hierarquico nao tem pino de reset)
  # a rede interna <mb>_LMB_Rst existe mas nao tem fonte: cria o pino SYS_Rst no bloco e liga ao bus_struct_reset
  set h ${mb}_local_memory
  create_bd_pin -dir I -type rst $h/SYS_Rst
  connect_bd_net -net [get_bd_nets $h/${mb}_LMB_Rst] [get_bd_pins $h/SYS_Rst]
  connect_bd_net [get_bd_pins rst_ps7_0_100M/bus_struct_reset] [get_bd_pins $h/SYS_Rst]
  conv [expr {$k + 1}] $mb/M_AXI_DP
}

# ---------- enderecos: janela do M_AXI_GP0 (0x4000_0000 - 0x7FFF_FFFF) ----------
assign_bd_address
foreach {i base} {0 0x40000000 1 0x42000000 2 0x44000000} {
  foreach seg [get_bd_addr_segs -of_objects [get_bd_addr_segs axi_bram_ctrl_$i/S_AXI/Mem0]] {
    set_property offset $base $seg
    set_property range 8K $seg
  }
}

validate_bd_design
save_bd_design
make_wrapper -files [get_files design_1.bd] -top -import
set_property top design_1_wrapper [current_fileset]
# sintese global (um processo so): evita runs paralelos por IP disputando a pasta tclapp do AppData
set_property synth_checkpoint_mode None [get_files design_1.bd]

if {$impl} {
  launch_runs impl_1 -to_step write_bitstream -jobs 6
  wait_on_run impl_1
  open_run impl_1
  set r $out/resultats_base
  file mkdir $r
  report_utilization -hierarchical -hierarchical_depth 2 -file $r/util_hier.rpt
  report_timing_summary -max_paths 10 -file $r/timing.rpt
  report_clock_utilization -file $r/clocks.rpt
  report_power -file $r/power.rpt
  set wns [get_property SLACK [get_timing_paths]]
  set t   [get_property PERIOD [get_clocks clk_fpga_0]]
  puts [format "Q2 BASE: WNS = %.3f ns, Fmax ~ %.1f MHz" $wns [expr {1000.0 / ($t - $wns)}]]
  write_hw_platform -fixed -include_bit -force $out/design_1_wrapper.xsa
}
