# Heterogeneous Multicore System with a Network-on-Chip on Zynq

Course project for ECE_5RO07_TA (Multiprocessor Systems-on-Chip), ENSTA Paris, 2026. Target: Zynq XC7Z020 on a Zybo Z7-20 board. The report is in French.

## What was done

**Q1. 3x3 NoC.** An AXI crossbar connects three traffic generators to three BRAMs. The example project was migrated from Vivado 2018.3 to 2026.1 and validated in simulation and on the board. Three masters on three different memories reach 751 MB/s in total; three masters on the same memory are limited to 347 MB/s. SASD mode divides the crossbar LUTs by 3 but caps throughput at 299 MB/s, so we kept single-thread SAMD.

**Q2. ARM + two MicroBlaze on the NoC.** The system uses 4,060 LUTs. The critical path (ARM to crossbar arbiter) limits the fabric to 112 MHz; with three clock domains the MicroBlaze cores run at 125 MHz and the NoC at 111.1 MHz. Among the MicroBlaze options, the FPU costs the most (+58 % LUTs per core). MicroBlaze V (RISC-V) variants were also built.

**Q3. Fork-join.** Transformation of a 1,200-point lidar cloud to the robot frame, on seven hardware versions. Results are exact on every version. No fork-join version beats the ARM alone (316 µs), because sending and reading back one point through the NoC costs 1.6 µs. A timing model predicts the measurements within 1 %. With 256 pedestrians to associate, fork-join reaches a speedup of 1.25 on three cores and 1.48 on five. An HLS accelerator gives 2.87 on the simple transformation.

## Repository layout

```
Q1/scripts, Q1/resultats        TCL scripts for the crossbar variants and simulation, CSV results
Q2/scripts, Q2/resultats        Vivado TCL flows (base, variants, multiclock, 5 cores, frequency sweep), utilization and power reports
Q3/logiciel                     C code for ARM and MicroBlaze (fork-join), build and load scripts
Q3/resultats                    UART outputs, CSV and spreadsheet of the measurements
Rapport_final                   report and slides (LaTeX + PDF), figure scripts
```

Vivado projects and bitstreams are not included; the TCL scripts rebuild them.

## Authors

Edilberto ELIAS XAVIER JUNIOR, João Victor FERRO AMOROSINI, Luiza GONCALVES SOARES
