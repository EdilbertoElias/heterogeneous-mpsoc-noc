# Q1.4: relatorios de posicionamento/roteamento a partir de um checkpoint roteado.
# Uso: vivado -mode batch -source q1_4_analise.tcl -tclargs <design_1_wrapper_routed.dcp> <pasta_saida>
lassign $argv dcp out
file mkdir $out
open_checkpoint $dcp
report_design_analysis -congestion -complexity -file $out/design_analysis.rpt
report_design_analysis -timing -max_paths 10 -logic_level_distribution -file $out/design_analysis_timing.rpt
report_route_status -file $out/route_status.rpt
report_clock_utilization -file $out/clock_utilization.rpt
# report_qor_suggestions exige licenca paga (BASIC nao cobre)
report_methodology -file $out/methodology.rpt
# onde cada bloco ficou: caixa envolvente (min/max X,Y das slices) por bloco do BD
set f [open $out/posicao_blocos.csv w]
puts $f "bloco,celulas,slices,x_min,x_max,y_min,y_max"
foreach b {axi_crossbar_0 myipAxi4_0 myipAxi4_1 myipAxi4_2 axi_bram_ctrl_0 axi_bram_ctrl_1 axi_bram_ctrl_2 blk_mem_gen_0 blk_mem_gen_1 blk_mem_gen_2} {
    set cells [get_cells -hier -filter "NAME =~ design_1_i/$b/* && IS_PRIMITIVE && LOC != \"\""]
    set xs {}; set ys {}
    set sites [lsort -unique [get_property LOC $cells]]
    foreach s $sites { if {[regexp {_X(\d+)Y(\d+)$} $s -> x y]} { lappend xs $x; lappend ys $y } }
    if {[llength $xs]} {
        puts $f "$b,[llength $cells],[llength $sites],[tcl::mathfunc::min {*}$xs],[tcl::mathfunc::max {*}$xs],[tcl::mathfunc::min {*}$ys],[tcl::mathfunc::max {*}$ys]"
    }
}
close $f
# imagem do chip com o caminho critico destacado nao e possivel em batch (precisa do GUI)
close_design
