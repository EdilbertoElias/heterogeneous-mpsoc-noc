Q3 - Programmation fork-join sur le multicoeur de la Q2 (ARM + 2 MicroBlaze)
============================================================================

Application (parcours robotique) : transformation d'un nuage de points lidar
dans le repere du robot (p_robot = R * p_lidar + t) et recherche de l'obstacle
le plus proche. Graphe du slide 18 :
  T0  generation d'un scan lidar synthetique (1200 points)          ARM
  T1  construction de R, t et repartition des points (fork)          ARM
  F   transformation de chaque tranche de points                    ARM + MB1 + MB2
  F6  attente des DONE, relecture, fusion des minima (join)          ARM
  F7  decision : obstacle a moins de 1 m -> reduire la vitesse       ARM
  F8  affichage des resultats et des temps (UART 115200)             ARM

Memoire partagee et protocole : identiques a la Q2.
  BRAM0 0x4000_0000 : parametres (R, t, nb de points par coeur) + GO (0x1FFC)
  BRAM1 0x4200_0000 : points du MicroBlaze 1, transformes sur place + DONE1
  BRAM2 0x4400_0000 : points du MicroBlaze 2, transformes sur place + DONE2

Contenu
  arm_app/, mb1_app/, mb2_app/   sources C (main.c + q3_shared.h)
  build_q3.py                    script Vitis 2026.1 (vitis -s) : plateforme + 3 applications
  compilar_q3.bat                compile pour le .xsa present dans ce dossier
  compilar_todas.bat             compile une version par .xsa (ws_base, ws_v2_mul, ws_v4_fpu, ws_v6_full)
  carregar_q3.tcl                xsdb : bitstream, ps7_init, chargement MB1, MB2 puis ARM
  carregar_q3.bat                charge la derniere compilation + lit l'UART
  carregar_todas.bat / .ps1      execute les 5 versions a la suite -> uart_<version>.txt
  ler_uart.ps1                   lecture de l'UART (port COM de la Zybo)
  Q3_extra/                      experience supplementaire (voir plus bas)

Utilisation (Zybo Z7-20, Vitis 2026.1, Windows)
  1. Copier dans ce dossier les .xsa de projets Vivado/Q2_multicore/bitstreams
  2. compilar_todas.bat
  3. Carte : boot JTAG, alimentation USB, cable sur PROG/UART, puis carregar_todas.bat

Experiences produites par l'ARM (lignes "CSV,")
  SEQ        ARM seul, 1200 points (reference de temps et de resultat)
  SO_*       chaque coeur seul avec 600 points (slide 19)
  FJ_IGUAL   fork-join, parts egales (400/400/400)
  FJ_PROP    fork-join, parts proportionnelles a la vitesse de calcul mesuree

Q3_extra : transformation + association de chaque point au pieton le plus proche
(M pietons, M = 0, 8, 32, 128, 256), sur la version v4_fpu. Le calcul par point
augmente avec M alors que la communication par point reste fixe. La repartition
FJ_OPT minimise T(c) = 2c(t_envoi + t_relecture) + max((N-2c) t_ARM, c t_MB).
  compilar_extra.bat (lit ..\q2_v4_fpu_111_125_125MHz.xsa), puis rodar_extra.bat

Resultats : Resultats/Q3_forkjoin (sorties UART et CSV consolides).

Extension RISC-V (MicroBlaze V) : compilar_mbv.bat puis carregar_mbv.bat
(.xsa q2_mbv_base_111_125_125MHz, q2_mbv_fpu_111_125_125MHz, q2_mbv_fpu_111_111_111MHz).
Le code C est le meme : seul le compilateur change (rv32i / rv32imf).
