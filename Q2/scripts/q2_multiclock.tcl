# Q2.4a - transforma o block design ABERTO (copia do base/mono) em multi-clock:
#   NoC (crossbar, BRAMs, conversores, ARM GP0) = FCLK_CLK0 + proc_sys_reset_0
#   microblaze_0 + memoria local                = FCLK_CLK1 + rst_mb0
#   microblaze_1 + memoria local                = FCLK_CLK2 + rst_mb1
#   microblaze_N/M_AXI_DP -> axi_clock_converter_N (assincrono) -> axi_protocol_convert_(N+1)
# Uso (Tcl Console, com o projeto COPIA aberto e o block design aberto):
#   source D:/Universidade/ENSTA/Robotique/MPSOC/Q2/scripts/q2_multiclock.tcl
# Frequencias: altere F1/F2 abaixo (MHz); comecar com 100.

set F1 100
set F2 100

set ps   [get_bd_cells processing_system7_0]
set rst0 proc_sys_reset_0
set_property -dict [list CONFIG.PCW_EN_CLK1_PORT 1 CONFIG.PCW_EN_CLK2_PORT 1 \
  CONFIG.PCW_FPGA1_PERIPHERAL_FREQMHZ $F1 CONFIG.PCW_FPGA2_PERIPHERAL_FREQMHZ $F2] $ps

set vrst [lindex [lsort [get_ipdefs -filter {NAME == proc_sys_reset}]] end]
set vcc  [lindex [lsort [get_ipdefs -filter {NAME == axi_clock_converter}]] end]

# pino -> desliga da rede atual (se houver)
proc solta {pin} {
  set p [get_bd_pins $pin]
  set n [get_bd_nets -quiet -of_objects $p]
  if {$n ne ""} { disconnect_bd_net $n $p }
}

foreach {i clk} {0 FCLK_CLK1 1 FCLK_CLK2} {
  set mb   microblaze_$i
  set lm   microblaze_${i}_local_memory
  set rst  rst_mb$i
  set cc   axi_clock_converter_$i
  set pc   axi_protocol_convert_[expr {$i + 1}]
  set c    [get_bd_pins processing_system7_0/$clk]

  # reset do dominio
  create_bd_cell -type ip -vlnv $vrst $rst
  connect_bd_net $c [get_bd_pins $rst/slowest_sync_clk]
  connect_bd_net [get_bd_pins processing_system7_0/FCLK_RESET0_N] [get_bd_pins $rst/ext_reset_in]
  connect_bd_net [get_bd_pins mdm_0/Debug_SYS_Rst] [get_bd_pins $rst/mb_debug_sys_rst]

  # MicroBlaze e memoria local no novo clock/reset
  foreach p [list $mb/Clk $lm/LMB_Clk $mb/Reset $lm/SYS_Rst] { solta $p }
  connect_bd_net $c [get_bd_pins $mb/Clk] [get_bd_pins $lm/LMB_Clk]
  connect_bd_net [get_bd_pins $rst/mb_reset] [get_bd_pins $mb/Reset]
  connect_bd_net [get_bd_pins $rst/bus_struct_reset] [get_bd_pins $lm/SYS_Rst]

  # eclusa entre o MicroBlaze (AXI4-Lite) e o conversor de protocolo
  delete_bd_objs [get_bd_intf_nets -of_objects [get_bd_intf_pins $mb/M_AXI_DP]]
  create_bd_cell -type ip -vlnv $vcc $cc
  set_property CONFIG.ACLK_ASYNC 1 [get_bd_cells $cc]
  connect_bd_intf_net [get_bd_intf_pins $mb/M_AXI_DP] [get_bd_intf_pins $cc/S_AXI]
  connect_bd_intf_net [get_bd_intf_pins $cc/M_AXI] [get_bd_intf_pins $pc/S_AXI]
  connect_bd_net $c [get_bd_pins $cc/s_axi_aclk]
  connect_bd_net [get_bd_pins $rst/peripheral_aresetn] [get_bd_pins $cc/s_axi_aresetn]
  connect_bd_net [get_bd_pins processing_system7_0/FCLK_CLK0] [get_bd_pins $cc/m_axi_aclk]
  connect_bd_net [get_bd_pins $rst0/interconnect_aresetn] [get_bd_pins $cc/m_axi_aresetn]
}

# mapa de enderecos (o mesmo do B6); so atribui o que ficou sem endereco
foreach m {microblaze_0 microblaze_1} {
  foreach {n off} {0 0x40000000 1 0x42000000 2 0x44000000} {
    catch {assign_bd_address -offset $off -range 8K \
      -target_address_space [get_bd_addr_spaces $m/Data] \
      [get_bd_addr_segs axi_bram_ctrl_$n/S_AXI/Mem0]}
  }
}

regenerate_bd_layout
validate_bd_design
save_bd_design
puts "Q2 multiclock: FCLK_CLK1 = $F1 MHz (microblaze_0), FCLK_CLK2 = $F2 MHz (microblaze_1). Confira o Address Editor (13 assigned)."
