# Pareto 3D (FJ_IGUAL) pour les slides : v6_full exclue (timing), 5 coeurs en carre orange.
import sys, math
import matplotlib; matplotlib.use("Agg")
import matplotlib.pyplot as plt
BLEU, GRIS, ROUGE, ORANGE = "#2a6fdb", "#a9a9a0", "#d6312b", "#e8692c"
# nom: (LUT, P W, t FJ_IGUAL us)
V = {"base (100 MHz)": (4060, 1.591, 58680), "mc 111/125/125": (3948, 1.598, 47447),
     "v2_mul": (3956, 1.615, 30699), "v4_fpu": (5158, 1.637, 3196), "v6_full": (6125, 1.654, 3142),
     "mbv_base (RISC-V)": (5194, 1.603, 24055), "mbv_fpu_111 (RISC-V)": (11218, 1.665, 3441),
     "5 cœurs": (9973, 1.725, 2662)}
HORS = {"v6_full"}
n = list(V); lut = [V[k][0] for k in n]; t = [V[k][2] / 1000 for k in n]; e = [V[k][1] * V[k][2] / 1000 for k in n]
ok = [k not in HORS for k in n]
def dom(j, i): return all(a <= b for a, b in zip((t[j], lut[j], e[j]), (t[i], lut[i], e[i]))) and (t[j], lut[j], e[j]) != (t[i], lut[i], e[i])
front = [ok[i] and not any(ok[j] and dom(j, i) for j in range(len(n)) if j != i) for i in range(len(n))]
fig = plt.figure(figsize=(9, 6.2)); ax = fig.add_axes([0.0, 0.08, 0.86, 0.92], projection="3d")
lt, le = [math.log10(x) for x in t], [math.log10(x) for x in e]; zmin = min(le) - 0.15
for i, k in enumerate(n):
    c = ROUGE if k in HORS else (ORANGE if k == "5 cœurs" else (BLEU if front[i] else GRIS))
    m = "x" if k in HORS else ("s" if k == "5 cœurs" else "o")
    ax.plot([lut[i]] * 2, [lt[i]] * 2, [zmin, le[i]], color=c, lw=1, alpha=0.6)
    ax.scatter(lut[i], lt[i], le[i], s=70, color=c, marker=m, depthshade=False)
    dx, dz = {"5 cœurs": (-1300, 0.1), "v6_full": (150, -0.12)}.get(k, (80, 0.05))
    ax.text(lut[i] + dx, lt[i], le[i] + dz, k, fontsize=9, fontweight="bold" if front[i] else "normal", color="#222" if front[i] else "#666")
ax.set_xlabel("LUT", labelpad=10)
ax.set_yticks([math.log10(x) for x in [3, 10, 30, 60]]); ax.set_yticklabels(["3", "10", "30", "60"]); ax.set_ylabel("temps (ms, log)", labelpad=10)
ax.set_zticks([math.log10(x) for x in [5, 10, 30, 100]]); ax.set_zticklabels(["5", "10", "30", "100"]); ax.set_zlabel("énergie (mJ, log)", labelpad=8)
ax.set_zlim(zmin, max(le) + 0.1); ax.view_init(elev=22, azim=-55); ax.set_box_aspect(None, zoom=0.85)
for lab, c, m in [("front de Pareto (3 cœurs)", BLEU, "o"), ("dominée", GRIS, "o"), ("timing non respecté (exclue)", ROUGE, "x"), ("5 cœurs (non dominée)", ORANGE, "s")]:
    ax.scatter([], [], [], color=c, marker=m, label=lab)
fig.legend(loc="lower center", ncol=2, frameon=False, fontsize=9)
print("front:", [k for k, f in zip(n, front) if f])
fig.savefig(sys.argv[1], dpi=200, bbox_inches="tight", pad_inches=0.1)
