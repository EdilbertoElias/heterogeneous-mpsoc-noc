# Figure Q3 : front de Pareto (FJ_IGUAL) LUT x energie, avec la contrainte de timing.
# Temps : resultats_q3_versions.csv et Q3_5cores/resultats_q3_5coeurs.csv (M = 0).
# LUT et P : util_hier.rpt / power.rpt de Resultats/Q2_multicore/<version> (5cores_v4_fpu pour 5 coeurs).
import csv, sys, pathlib
import matplotlib; matplotlib.use("Agg")
import matplotlib.pyplot as plt
D = pathlib.Path(sys.argv[1]); out = sys.argv[2]
HW = {  # version: (LUT, P en W, timing respecte)
 "base": (4060, 1.591, True), "multiclock": (3948, 1.598, True), "v2_mul": (3956, 1.615, True),
 "v4_fpu": (5158, 1.637, True), "v6_full": (6125, 1.654, False), "mbv_base": (5194, 1.603, True),
 "mbv_fpu_111": (11218, 1.665, True), "5 c\u0153urs": (9973, 1.725, True)}
t = {}
for r in csv.DictReader(open(D / "resultats_q3_versions.csv", encoding="utf-8-sig"), delimiter=";"):
    if r["exp"] == "FJ_IGUAL": t[r["Version"] if "Version" in r else r["version"]] = float(r["total_us"])
for r in csv.DictReader(open(D / "Q3_5cores" / "resultats_q3_5coeurs.csv", encoding="utf-8-sig"), delimiter=";"):
    if r["M"] == "0" and r["exp"] == "FJ_IGUAL5": t["5 c\u0153urs"] = float(r["total_us"])
P = {v: dict(l=HW[v][0], t=t[v], e=HW[v][1] * t[v] / 1000, ok=HW[v][2]) for v in HW}  # e en mJ
def front(names):
    return [a for a in names if not any(b != a and all(P[b][k] <= P[a][k] for k in "lte") and any(P[b][k] < P[a][k] for k in "lte") for b in names)]
ok3 = [v for v in P if P[v]["ok"] and v != "5 c\u0153urs"]
f3 = front(ok3); f5 = front(ok3 + ["5 c\u0153urs"])
print("front 3 coeurs:", f3, "| avec 5 coeurs:", f5)
for v in P: print(v, P[v])
fig, ax = plt.subplots(figsize=(6.4, 3.6))
for v, p in P.items():
    if not p["ok"]: ax.scatter(p["l"], p["e"], marker="x", color="#c0392b", s=50, zorder=3)
    elif v == "5 c\u0153urs": ax.scatter(p["l"], p["e"], marker="s", color="#e8642c", s=45, zorder=3)
    else: ax.scatter(p["l"], p["e"], color="#2a6fdb" if v in f3 else "#9aa0a6", s=45, zorder=3)
    lab = f"{v} : {p['e']:.1f} mJ, {p['t']/1000:.1f} ms".replace(".", ",")
    dx, dy = {"multiclock": (8, -6), "base": (8, 2), "v2_mul": (8, -4), "v4_fpu": (-20, -14), "v6_full": (8, 4),
              "mbv_base": (8, -3), "mbv_fpu_111": (-80, 8), "5 c\u0153urs": (-90, -14)}[v]
    ax.annotate(lab, (p["l"], p["e"]), textcoords="offset points", xytext=(dx, dy), fontsize=7,
                color="#c0392b" if not p["ok"] else "#222")
fs = sorted(f3, key=lambda v: P[v]["l"])
ax.plot([P[v]["l"] for v in fs], [P[v]["e"] for v in fs], color="#2a6fdb", lw=1.5, zorder=2)
ax.set_yscale("log"); ax.set_xlim(3500, 12500); ax.set_ylim(3, 160)
ax.set_xlabel("LUT (moins = mieux)"); ax.set_ylabel("Énergie par trame (mJ, log)")
ax.scatter([], [], color="#2a6fdb", label="front de Pareto (3 cœurs)"); ax.scatter([], [], color="#9aa0a6", label="dominée")
ax.scatter([], [], marker="x", color="#c0392b", label="timing non respecté (exclue)")
ax.scatter([], [], marker="s", color="#e8642c", label="5 cœurs (non dominée)")
ax.legend(fontsize=7, loc="upper right", frameon=False); ax.grid(alpha=0.25, which="both")
for s in ("top", "right"): ax.spines[s].set_visible(False)
fig.tight_layout(); fig.savefig(out)
