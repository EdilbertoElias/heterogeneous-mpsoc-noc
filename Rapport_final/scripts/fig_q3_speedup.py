# Figure Q3 : speedup du fork-join optimise en fonction de M, 3 et 5 coeurs.
# Donnees : resultats_q3_extra_v4_fpu.csv (3 coeurs) et resultats_q3_5coeurs.csv (5 coeurs).
import csv, sys, pathlib
import matplotlib; matplotlib.use("Agg")
import matplotlib.pyplot as plt
D = pathlib.Path(sys.argv[1])            # Drive_Projet/Résultats/Q3_forkjoin
out = pathlib.Path(sys.argv[2])
def lire(f):
    with open(f, encoding="utf-8-sig") as fh:
        return list(csv.DictReader((l.replace(',', ';') if False else l for l in fh), delimiter=';'))
r5 = lire(D / "Q3_5cores" / "resultats_q3_5coeurs.csv")
Ms = [0, 8, 32, 128, 256]
def sp(rows, M, exp):
    seq = [float(r["total_us"]) for r in rows if r["M"] == str(M) and r["exp"] == "SEQ"][0]
    t = [float(r["total_us"]) for r in rows if r["M"] == str(M) and r["exp"] == exp][0]
    return seq / t
def tpp(rows, M, exp, n=300):
    return [float(r["F_us"]) for r in rows if r["M"] == str(M) and r["exp"] == exp][0] / n
s3 = [sp(r5, M, "FJ_OPT3") for M in Ms]
s5 = [sp(r5, M, "FJ_OPT5") for M in Ms]
smax = {K: [1 + K * tpp(r5, M, "SO_ARM") / tpp(r5, M, "SO_MB1") for M in Ms] for K in (2, 4)}
x = range(len(Ms))
fig, ax = plt.subplots(figsize=(6.4, 3.4))
ax.plot(x, smax[2], "--", color="#9aa0a6", lw=1.2, label="maximum 1 + 2 t$_{ARM}$/t$_{MB}$")
ax.plot(x, smax[4], ":", color="#9aa0a6", lw=1.6, label="maximum 1 + 4 t$_{ARM}$/t$_{MB}$")
ax.plot(x, s3, "o-", color="#2a6fdb", lw=2, label="3 c\u0153urs (ARM + 2 MicroBlaze)")
ax.plot(x, s5, "s-", color="#e8642c", lw=2, label="5 c\u0153urs (ARM + 4 MicroBlaze)")
for i in x:
    ax.annotate(f"{s3[i]:.2f}".replace(".", ","), (i, s3[i]), textcoords="offset points", xytext=(0, -13), ha="center", fontsize=8, color="#2a6fdb")
    ax.annotate(f"{s5[i]:.2f}".replace(".", ","), (i, s5[i]), textcoords="offset points", xytext=(0, 6), ha="center", fontsize=8, color="#e8642c")
ax.axhline(1, color="k", lw=0.6)
ax.set_xticks(list(x)); ax.set_xticklabels([str(m) for m in Ms])
ax.set_xlabel("Nombre de piétons M (calcul par point $\\propto$ M)")
ax.set_ylabel("Speedup (ARM seul / fork-join)")
ax.set_ylim(0.9, 1.65); ax.grid(alpha=0.25)
ax.legend(fontsize=7.5, loc="upper left", frameon=False)
for s in ("top", "right"): ax.spines[s].set_visible(False)
fig.tight_layout(); fig.savefig(out); print("ok", [round(v, 3) for v in s3], [round(v, 3) for v in s5], [round(v, 2) for v in smax[4]])
