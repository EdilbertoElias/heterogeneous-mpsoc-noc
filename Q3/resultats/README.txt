Q3 - Resultats mesures sur la Zybo Z7-20 (14/12/2026)
=====================================================

uart_<version>.txt      sortie UART brute de chaque version materielle
                        (base 100 MHz, multiclock 111/125/125, v2_mul, v4_fpu, v6_full,
                         extension RISC-V : mbv_base, mbv_fpu_111, mbv_fpu*)
                        * mbv_fpu (125 MHz) ne respecte pas le timing : mesure sans garantie
uart_extra.txt          experience supplementaire (v4_fpu, M pietons)
resultats_q3_versions.csv       toutes les lignes CSV des 8 versions (separateur ;)
resultats_q3_extra_v4_fpu.csv   toutes les lignes CSV de l'experience supplementaire

Colonnes : temps en microsecondes (moyenne de 10 executions, 5 pour l'extra),
fork = envoi des parametres et des points, ARM = calcul de la tranche ARM,
F = du GO jusqu'au dernier DONE, join = relecture et fusion, total = tout.
speedup = temps(ARM seul, 1200 points) / temps(experience).
erreur_um = ecart maximal par rapport au resultat de l'ARM seul (0 partout).

Puissance et ressources : Resultats/Q2_multicore/<version>/power.rpt et util_hier.rpt
(la reference juste pour v2_mul, v4_fpu et v6_full est mc_111_125_125).
Energie par trame : E = P(report_power) x t(mesure) -- estimation, la Zybo
n'a pas de point de mesure de courant.

resultats_q3.xlsx       tableau complet (formules, Pareto) + graphiques
figures/                graphiques PNG + figures_q3.py qui les regenere
