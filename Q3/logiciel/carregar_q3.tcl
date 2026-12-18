# carregar_q3.tcl -- programa a Zybo e carrega os 3 programas da Q3 (rodado pelo carregar_q3.bat)
set aqui [file dirname [file normalize [info script]]]
set ws ""
set t 0
foreach d [glob -nocomplain -type d [file join $aqui workspace*]] {
    if {[file exists [file join $d arm_app build arm_app.elf]] && [file mtime $d] > $t} { set ws $d; set t [file mtime $d] }
}
# opcional: 2o argumento = pasta do workspace com os .elf (ex.: ws_v4_fpu)
if {[llength $argv] > 1} { set ws [file normalize [file join $aqui [lindex $argv 1]]] }
if {$ws eq "" || ![file exists [file join $ws arm_app build arm_app.elf]]} { puts "ERRO: nao achei os .elf em '$ws'. Rode a compilacao antes."; exit 1 }
set hw  [file join $ws q3_plat export q3_plat hw sdt]
# opcional: pasta com outro bitstream + ps7_init.tcl (ex.: hw_multiclock)
if {[llength $argv] > 0 && [lindex $argv 0] ne "-"} { set hw [file normalize [file join $aqui [lindex $argv 0]]] }
set bit [lindex [glob -nocomplain [file join $hw *.bit]] 0]
set ps7 [file join $hw ps7_init.tcl]
if {$bit eq "" || ![file exists $ps7]} { puts "ERRO: faltam .bit ou ps7_init.tcl em $hw"; exit 1 }
puts "Hardware: $bit"
set arm [file join $ws arm_app build arm_app.elf]
set mb1 [file join $ws mb1_app build mb1_app.elf]
set mb2 [file join $ws mb2_app build mb2_app.elf]
puts "Workspace: $ws"

if {[catch {connect} e]} { puts "ERRO: nao conectei ao hw_server: $e"; exit 1 }
after 1000
puts "Alvos JTAG:\n[targets]"
if {[catch {targets -set -nocase -filter {name =~ "APU*"}}]} {
    puts "ERRO: a placa nao apareceu. Confira o cabo USB (PROG/UART), o jumper de alimentacao e se a placa esta ligada."
    exit 1
}
rst -system
after 1000
puts ">> 1/5 bitstream"
targets -set -nocase -filter {name =~ "xc7z*"}
fpga -file $bit
puts ">> 2/5 ps7_init (clocks, DDR, FCLK do PL)"
targets -set -nocase -filter {name =~ "APU*"}
source $ps7
ps7_init
ps7_post_config
after 500
puts "Alvos depois do bitstream:\n[targets]"
# MicroBlaze classico: "MicroBlaze #0/#1"; MicroBlaze V (RISC-V): "MicroBlaze V #0", "Hart #0" ou "RISC-V"
proc alvo_mb {k} {
    foreach f [list "MicroBlaze #$k*" "MicroBlaze V #$k*" "*MicroBlaze*#$k*" "Hart #$k*" "*RISC-V*#$k*"] {
        if {![catch {targets -set -nocase -filter "name =~ \"$f\""}]} { return 1 }
    }
    puts "ERRO: nao achei o processador $k do PL. Alvos:\n[targets]"; exit 1
}
puts ">> 3/5 MicroBlaze 1"
alvo_mb 0
rst -processor
dow $mb1
con
puts ">> 4/5 MicroBlaze 2"
alvo_mb 1
rst -processor
dow $mb2
con
after 500
puts ">> 5/5 ARM"
targets -set -nocase -filter {name =~ "*Cortex-A9*#0"}
rst -processor
dow $arm
con
puts "CARREGADO. A saida do programa aparece na UART (uart_log.txt)."
exit 0
