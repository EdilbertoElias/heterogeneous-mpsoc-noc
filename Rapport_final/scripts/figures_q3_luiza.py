# figures_q3.py -- graphiques de la Q3 (donnees mesurees sur la Zybo Z7-20, 14/12/2026)
import os, sys, math
import matplotlib
matplotlib.use("Agg")
import matplotlib.pyplot as plt
from mpl_toolkits.mplot3d import Axes3D  # noqa: F401

OUT = sys.argv[1] if len(sys.argv) > 1 else "figures"
os.makedirs(OUT, exist_ok=True)

BLEU, ORANGE, GRIS, VERT = "#2a6fdb", "#e8692c", "#a9a9a0", "#2e9d5b"
plt.rcParams.update({"font.size": 11, "axes.spines.top": False, "axes.spines.right": False,
                     "axes.titlesize": 13, "figure.dpi": 100})

T_SEQ = 316.0  # ARM seul, 1200 points (us)
# version: (LUT, puissance W, temps FJ prop us, temps FJ egal us, t MB/point us)
V = {
    "base (100 MHz)": (4060, 1.591, 327, 58680, 143.086),
    "mc 111/125/125": (3948, 1.598, 327, 47447, 115.180),
    "v2_mul":         (3956, 1.615, 332, 30699, 73.383),
    "v4_fpu":         (5158, 1.637, 482, 3196, 4.820),
    "v6_full":        (6125, 1.654, 476, 3142, 4.786),
    "mbv_base (RISC-V)":    (5194, 1.603, 334, 24055, 56.965),
    "mbv_fpu_111 (RISC-V)": (11218, 1.665, 461, 3441, 5.483),
}
names = list(V)
HORS = {"v6_full"}  # WNS < 0 a 125 MHz : mesuree, mais hors du front
ROUGE = "#d6312b"

def pareto(objs):
    ok = [n not in HORS for n in names]
    res = []
    for i, a in enumerate(objs):
        dom = any(all(b[k] <= a[k] for k in range(len(a))) and any(b[k] < a[k] for k in range(len(a)))
                  for j, b in enumerate(objs) if j != i and ok[j])
        res.append(ok[i] and not dom)
    return res

def save(fig, nom):
    fig.tight_layout()
    fig.savefig(os.path.join(OUT, nom), dpi=200)
    plt.close(fig)
    print("ok", nom)

def pareto2d(tidx, unit, factor, titre, nom, note, leg=0.33):
    lut = [V[n][0] for n in names]
    t = [V[n][tidx] for n in names]
    e = [V[n][1] * V[n][tidx] / factor for n in names]
    front = pareto(list(zip(t, lut, e)))
    fig, ax = plt.subplots(figsize=(8, 5))
    fp = sorted([(lut[i], e[i]) for i in range(len(names)) if front[i]])
    if len(fp) > 1:
        ax.plot([p[0] for p in fp], [p[1] for p in fp], color=BLEU, lw=2, zorder=1)
    for i, n in enumerate(names):
        if n in HORS:
            ax.scatter(lut[i], e[i], s=90, marker="x", color=ROUGE, linewidths=2.5, zorder=3)
        else:
            ax.scatter(lut[i], e[i], s=80, color=BLEU if front[i] else GRIS, zorder=3)
    ymin, ymax = min(e), max(e)
    span = ymax - ymin
    order = sorted(range(len(names)), key=lambda i: e[i])
    last = None
    xr = max(lut) + 0.12 * (max(lut) - min(lut))
    for i in order:
        y = e[i] if last is None else max(e[i], last + 0.18 * span)
        last = y
        ax.annotate(f"{names[i]}{' (timing non respecté)' if names[i] in HORS else ''}\n{e[i]:.{0 if unit=='µJ' else 2}f} {unit}, {t[i]:g} µs".replace(".", ","),
                    xy=(lut[i], e[i]), xytext=(xr, y), va="center", fontsize=10,
                    fontweight="bold" if front[i] else "normal", color="#222" if front[i] else "#666",
                    arrowprops=dict(arrowstyle="-", color="#ccc", lw=0.8))
    ax.set_xlim(min(lut) - 500, xr + 0.35 * (max(lut) - min(lut)))
    ax.set_ylim((0 if unit == 'mJ' else ymin - 0.15 * span), max(ymax, last) + 0.12 * span)
    ax.set_xlabel("LUT (moins = mieux)")
    ax.set_ylabel(f"Énergie par trame ({unit})")
    ax.set_title(titre, loc="left")
    ax.grid(axis="y", color="#eee")
    ax.scatter([], [], color=BLEU, label="Pareto (non dominée)")
    ax.scatter([], [], color=GRIS, label="dominée")
    ax.scatter([], [], marker="x", color=ROUGE, label="hors timing (exclue)")
    ax.legend(loc="center left", bbox_to_anchor=(0.30, leg), frameon=False)
    fig.text(0.01, 0.01, note, fontsize=8.5, color="#666")
    save(fig, nom)

pareto2d(2, "µJ", 1, "Pareto, fork-join proportionnel : LUT et énergie par trame",
         "q3_pareto_FJ_proportionnel.png",
         "E = P(report_power) × t(mesuré). MicroBlaze : 2 à 59 points sur 1200 ; répartition sans coût de communication.", leg=0.55)
pareto2d(3, "mJ", 1000, "Pareto, fork-join égal : LUT et énergie par trame",
         "q3_pareto_FJ_egal.png",
         "E = P(report_power) × t(mesuré). Parts égales (400/400/400) : les MicroBlaze travaillent vraiment.")

lut = [V[n][0] for n in names]
t = [V[n][3] / 1000 for n in names]
e = [V[n][1] * V[n][3] / 1000 for n in names]
front = pareto(list(zip(t, lut, e)))
fig = plt.figure(figsize=(8, 6.5))
ax = fig.add_subplot(projection="3d")
lt, le = [math.log10(x) for x in t], [math.log10(x) for x in e]
zmin = min(le) - 0.15
for i, n in enumerate(names):
    c = ROUGE if n in HORS else (BLEU if front[i] else GRIS)
    ax.plot([lut[i], lut[i]], [lt[i], lt[i]], [zmin, le[i]], color=c, lw=1, alpha=0.6)
    ax.scatter(lut[i], lt[i], le[i], s=70, color=c, depthshade=False, marker="x" if n in HORS else "o")
    ax.text(lut[i] + 60, lt[i], le[i] + 0.04, n, fontsize=9, fontweight="bold" if front[i] else "normal",
            color="#222" if front[i] else "#666")
ax.set_xlabel("LUT", labelpad=10)
tt = [3, 10, 30, 60]
ax.set_yticks([math.log10(x) for x in tt]); ax.set_yticklabels([f"{x}" for x in tt])
ax.set_ylabel("temps (ms, log)", labelpad=10)
ee = [5, 10, 30, 100]
ax.set_zticks([math.log10(x) for x in ee]); ax.set_zticklabels([f"{x}" for x in ee])
ax.set_zlabel("énergie (mJ, log)", labelpad=8)
ax.set_zlim(zmin, max(le) + 0.1)
ax.view_init(elev=22, azim=-55)
ax.set_title("Pareto 3D, fork-join égal : LUT, temps et énergie", loc="left")
ax.scatter([], [], [], color=BLEU, label="Pareto"); ax.scatter([], [], [], color=GRIS, label="dominée"); ax.scatter([], [], [], color=ROUGE, marker="x", label="hors timing")
ax.legend(loc="upper right", frameon=False)
save(fig, "q3_pareto_3D_FJ_egal.png")

M = [0, 8, 32, 128, 256]
seq = [295, 1240, 4121, 15392, 30389]
opt = [300, 1244, 3711, 12625, 24375]
egal = [3196, 5398, 11977, 38290, 73351]
tarm = [245, 1033, 3454, 12863, 25368]
tmb = [4839, 10384, 26855, 92658, 180358]
sp_opt = [a / b for a, b in zip(seq, opt)]
sp_egal = [a / b for a, b in zip(seq, egal)]
sp_max = [1 + 2 * a / b for a, b in zip(tarm, tmb)]
fig, ax = plt.subplots(figsize=(8, 5))
x = range(len(M))
ax.plot(x, sp_max, color=GRIS, lw=2, marker="o", ms=4, label="maximum théorique 1 + 2·t_ARM/t_MB")
ax.plot(x, sp_opt, color=BLEU, lw=2.5, marker="o", label="fork-join optimisé (avec coût de communication)")
ax.plot(x, sp_egal, color=ORANGE, lw=2, marker="o", label="fork-join parts égales")
ax.axhline(1, color="#888", lw=1.2)
ax.text(len(M) - 1, 1.02, "ARM seul = 1", ha="right", va="bottom", color="#666", fontsize=10)
for i in range(len(M)):
    ax.annotate(f"{sp_opt[i]:.2f}".replace(".", ","), (i, sp_opt[i]), textcoords="offset points",
                xytext=(0, -16), ha="center", color=BLEU, fontsize=9.5)
ax.set_xticks(list(x)); ax.set_xticklabels([str(m) for m in M])
ax.set_xlabel("Nombre de piétons M (calcul par point ∝ M, communication fixe)")
ax.set_ylabel("Speedup (ARM seul / fork-join)")
ax.set_ylim(0, 1.45)
ax.set_title("Speedup du fork-join selon le calcul par point (v4_fpu, 1200 points)", loc="left")
ax.grid(axis="y", color="#eee")
ax.legend(loc="center right", frameon=False, fontsize=9.5)
save(fig, "q3_speedup_vs_pietons.png")

tp = [V[n][4] for n in names]
fig, ax = plt.subplots(figsize=(8, 5.4))
ax.barh(range(len(names)), tp, color=[BLEU if v < 10 else GRIS for v in tp])
ax.axvline(0.263, color=VERT, lw=2)
ax.text(0.28, -0.6, "ARM : 0,263 µs", color=VERT, fontsize=10, va="bottom")
ax.set_xscale("log")
ax.set_yticks(range(len(names))); ax.set_yticklabels(names)
ax.set_ylim(len(names) - 0.5, -0.9)
for i, v in enumerate(tp):
    ax.text(v * 1.08, i, f"{v:.1f} µs  (ARM {v/0.2633:.0f}× plus rapide)".replace(".", ","), va="center", fontsize=9.5)
ax.set_xlim(0.15, 20000)
ax.set_xlabel("Temps par point d'un MicroBlaze (µs, échelle log)")
ax.set_title("Effet des options du MicroBlaze : la FPU divise le temps par 24", loc="left")
save(fig, "q3_temps_par_point_MicroBlaze.png")
