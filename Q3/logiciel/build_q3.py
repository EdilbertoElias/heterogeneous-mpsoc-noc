# build_q3.py -- cria a plataforma e os 3 aplicativos da Q3 no Vitis (2024.x ou mais novo)
# e compila tudo. Rodado pelo compilar_q3.bat:  vitis -s build_q3.py
import os, sys, glob, shutil, zipfile, re, traceback

AQUI = os.path.dirname(os.path.abspath(__file__))
WS = os.path.join(AQUI, os.environ.get("Q3_WS", "workspace"))
LOG = []

def log(msg):
    print(msg, flush=True)

def acha_xsa():
    if os.environ.get("Q3_XSA"):                 # escolhido pelo compilar_todas.bat
        x = os.path.join(AQUI, os.environ["Q3_XSA"])
        if not os.path.exists(x):
            log("ERRO: falta o arquivo " + x); sys.exit(1)
        return x
    cand = glob.glob(os.path.join(AQUI, "*.xsa"))
    cand += glob.glob(os.path.join(os.path.expanduser("~"), "Downloads", "q2_base_100MHz*.xsa"))
    cand += glob.glob(os.path.join(os.path.expanduser("~"), "Downloads", "*", "q2_base_100MHz*.xsa"))
    if not cand:
        log("ERRO: nao achei o .xsa. Coloque o q2_base_100MHz.xsa nesta pasta e rode de novo.")
        sys.exit(1)
    pref = [c for c in cand if "q2_base_100MHz" in os.path.basename(c)]
    return (pref or cand)[0]

def processadores(xsa):
    """Le o .hwh dentro do .xsa e devolve (nome do ARM, [nomes dos MicroBlaze])."""
    arm, mbs = "ps7_cortexa9_0", []
    with zipfile.ZipFile(xsa) as z:
        for n in z.namelist():
            if n.endswith(".hwh"):
                txt = z.read(n).decode("utf-8", "ignore")
                for m in re.finditer(r'<MODULE[^>]*>', txt):
                    tag = m.group(0)
                    inst = re.search(r'INSTANCE="([^"]+)"', tag)
                    typ = re.search(r'MODTYPE="([^"]+)"', tag)
                    if inst and typ and typ.group(1).startswith("microblaze"):
                        if inst.group(1) not in mbs:
                            mbs.append(inst.group(1))
    mbs.sort()
    return arm, mbs

def main():
    import vitis
    xsa = acha_xsa()
    log("XSA: " + xsa)
    arm, mbs = processadores(xsa)
    log("Processadores: ARM=%s MicroBlaze=%s" % (arm, mbs))
    if len(mbs) < 2:
        log("ERRO: esperava 2 MicroBlaze no .xsa.")
        sys.exit(1)

    global WS
    if os.path.isdir(WS):
        shutil.rmtree(WS, ignore_errors=True)
    if os.path.exists(WS):                       # nao deu para apagar tudo: usa outra pasta
        import time
        WS = WS + "_" + time.strftime("%H%M%S")
    os.makedirs(WS, exist_ok=True)
    log("Workspace: " + WS)

    client = vitis.create_client()
    client.set_workspace(path=WS)

    dom = {"arm": "dom_arm", "mb1": "dom_mb1", "mb2": "dom_mb2"}
    log("\n== Plataforma q3_plat ==")
    plat = client.create_platform_component(name="q3_plat", hw_design=xsa, os="standalone",
                                            cpu=arm, domain_name=dom["arm"])
    plat = client.get_component(name="q3_plat")
    plat.add_domain(cpu=mbs[0], os="standalone", name=dom["mb1"], display_name=dom["mb1"])
    plat.add_domain(cpu=mbs[1], os="standalone", name=dom["mb2"], display_name=dom["mb2"])
    plat.build()
    xpfm = client.find_platform_in_repos("q3_plat")
    log("Plataforma: " + str(xpfm))

    erros = 0
    for app, d in (("arm_app", dom["arm"]), ("mb1_app", dom["mb1"]), ("mb2_app", dom["mb2"])):
        log("\n== Aplicativo %s (dominio %s) ==" % (app, d))
        try:
            comp = client.create_app_component(name=app, platform=xpfm, domain=d,
                                               template="empty_application")
            comp = client.get_component(name=app)
            comp.import_files(from_loc=os.path.join(AQUI, app),
                              files=["main.c", "q3_shared.h"], dest_dir_in_cmp="src")
            comp.build()
            elfs = glob.glob(os.path.join(WS, app, "**", "*.elf"), recursive=True)
            if elfs:
                log("OK: " + elfs[0])
            else:
                log("ERRO: %s compilou sem gerar .elf (veja as mensagens acima)" % app)
                erros += 1
        except Exception:
            log("ERRO em %s:\n%s" % (app, traceback.format_exc()))
            erros += 1

    vitis.dispose()
    log("\n==== RESUMO: %s ====" % ("TUDO COMPILADO" if erros == 0 else "%d aplicativo(s) com erro" % erros))
    log("MicroBlaze 1 (mb1_app) = %s, MicroBlaze 2 (mb2_app) = %s" % (mbs[0], mbs[1]))

try:
    main()
except SystemExit:
    raise
except Exception:
    log("ERRO GERAL:\n" + traceback.format_exc())
    sys.exit(1)
