/*
 * main.c do ARM -- Q3 EXTRA: quanto calculo por ponto e preciso para o fork-join compensar?
 *
 * Cada nucleo, para cada ponto: transforma (p_robo = R p_lidar + t) e procura o pedestre
 * mais proximo entre M pedestres (associacao lidar -> pedestres, navegacao social).
 * O calculo por ponto cresce com M; a comunicacao por ponto (enviar/buscar o ponto
 * pelo NoC) NAO muda. O experimento varre M e mede onde o fork-join passa a ganhar.
 *
 * A divisao do trabalho (FJ_OPT) agora considera o custo de comunicacao:
 *   T(c) = 2c*(t_envio + t_busca) + max((N-2c)*t_ARM, c*t_MB)
 * e escolhe o c (pontos por MicroBlaze) que minimiza T, com os tempos medidos.
 *
 * Saida: linhas "CSV," com uma coluna M a mais.
 */
#include "xil_printf.h"
#include "xiltimer.h"
#include "xtimer_config.h"
#include "sleep.h"
#include "xpseudo_asm.h"
#include "q3x_shared.h"

#define N_TOTAL 1200
#define N_CAL   300             /* pontos da calibracao (cada nucleo sozinho) */
#define REPS    5
#define RAIO    0.5f            /* "ponto perto de um pedestre": menos de 50 cm */
#define TIMEOUT 200000000u
#define PI 3.14159265f

static const u32 LISTA_M[] = { 0, 8, 32, 128, 256 };

static float pin[N_TOTAL][3], pref[N_TOTAL][3], pout[N_TOTAL][3];
static float R[9], T[3];
static float ped[2 * M_MAX];
static u32 M;

static float my_sin(float x)
{
    while (x >  PI) x -= 2 * PI;
    while (x < -PI) x += 2 * PI;
    float x2 = x * x, termo = x, soma = x;
    for (int k = 1; k <= 8; k++) { termo *= -x2 / ((2 * k) * (2 * k + 1)); soma += termo; }
    return soma;
}
static float my_cos(float x) { return my_sin(x + PI / 2); }
static float my_fabs(float x) { return x < 0 ? -x : x; }
static float my_sqrt(float x)
{
    if (x <= 0) return 0;
    float r = x > 1 ? x : 1;
    for (int i = 0; i < 30; i++) r = 0.5f * (r + x / r);
    return r;
}
static u32 semente = 12345u;
static float aleat(void) { semente = semente * 1664525u + 1013904223u; return (float)(semente >> 8) / 16777216.0f; }
static u32 us(XTime t) { return (u32)((t * 1000000ull) / (COUNTS_PER_SECOND)); }

/* T0: mesma varredura sintetica da Q3 (sala 6 x 4 m, 4 camadas, um pilar) */
static void T0_gera_nuvem(void)
{
    const float hx = 3.0f, hy = 2.0f, elev[4] = { -0.10f, 0.0f, 0.10f, 0.20f };
    const float px = 0.55f, py = 0.58f, pr = 0.15f;
    for (u32 i = 0; i < N_TOTAL; i++) {
        float a = 2 * PI * (float)(i / 4) / (float)(N_TOTAL / 4) - PI, e = elev[i % 4];
        float ca = my_cos(a), sa = my_sin(a);
        float rx = my_fabs(ca) > 1e-6f ? hx / my_fabs(ca) : 1e9f;
        float ry = my_fabs(sa) > 1e-6f ? hy / my_fabs(sa) : 1e9f;
        float r = rx < ry ? rx : ry;
        float b = ca * px + sa * py, c = px * px + py * py - pr * pr, disc = b * b - c;
        if (b > 0 && disc > 0) { float rp = b - my_sqrt(disc); if (rp < r) r = rp; }
        r += (aleat() - 0.5f) * 0.02f;
        float ce = my_cos(e);
        pin[i][0] = r * ce * ca; pin[i][1] = r * ce * sa; pin[i][2] = r * my_sin(e);
    }
}
static void T1_monta_Rt(void)
{
    float yaw = 30.0f * PI / 180, pitch = 5.0f * PI / 180;
    float cy = my_cos(yaw), sy = my_sin(yaw), cp = my_cos(pitch), sp = my_sin(pitch);
    R[0] = cy * cp; R[1] = -sy; R[2] = cy * sp;
    R[3] = sy * cp; R[4] =  cy; R[5] = sy * sp;
    R[6] = -sp;     R[7] = 0;   R[8] = cp;
    T[0] = 0.20f; T[1] = 0.0f; T[2] = 0.35f;
}
/* pedestres em posicoes fixas (mesma semente sempre), dentro da sala, no referencial do robo */
static void gera_pedestres(void)
{
    u32 s = semente; semente = 777u;
    for (u32 j = 0; j < M_MAX; j++) { ped[2 * j] = (aleat() - 0.5f) * 6.0f; ped[2 * j + 1] = (aleat() - 0.5f) * 4.0f; }
    semente = s;
}

/* F no ARM: mesma conta dos MicroBlaze */
static void F(float (*in)[3], float (*out)[3], u32 n, float *best, u32 *perto)
{
    float b = 1e30f, raio2 = RAIO * RAIO; u32 p = 0;
    for (u32 k = 0; k < n; k++) {
        float x = in[k][0], y = in[k][1], z = in[k][2];
        float xr = R[0] * x + R[1] * y + R[2] * z + T[0];
        float yr = R[3] * x + R[4] * y + R[5] * z + T[1];
        float zr = R[6] * x + R[7] * y + R[8] * z + T[2];
        out[k][0] = xr; out[k][1] = yr; out[k][2] = zr;
        float dmin = 1e30f;
        for (u32 j = 0; j < M; j++) {
            float dx = xr - ped[2 * j], dy = yr - ped[2 * j + 1];
            float d2 = dx * dx + dy * dy;
            if (d2 < dmin) dmin = d2;
        }
        if (dmin < raio2) p++;
        if (dmin < b) b = dmin;
    }
    *best = b; *perto = p;
}

static void escreve_pontos(u32 base, float (*p)[3], u32 n)
{ for (u32 k = 0; k < n; k++) for (u32 j = 0; j < 3; j++) Xil_Out32(base + 12 * k + 4 * j, f2u(p[k][j])); }
static void le_pontos(u32 base, float (*p)[3], u32 n)
{ for (u32 k = 0; k < n; k++) for (u32 j = 0; j < 3; j++) p[k][j] = u2f(Xil_In32(base + 12 * k + 4 * j)); }

typedef struct { XTime fork, arm, espera, join, total; float dmin2; u32 perto; int ok; } Medida;

static Medida rodada(u32 c0, u32 c1, u32 c2, float (*in)[3], float (*out)[3])
{
    Medida m; XTime a, b, c, d, e; m.ok = 1;
    XTime_GetTime(&a);
    for (u32 i = 0; i < 9; i++) Xil_Out32(BRAM0 + P_R + 4 * i, f2u(R[i]));
    for (u32 i = 0; i < 3; i++) Xil_Out32(BRAM0 + P_T + 4 * i, f2u(T[i]));
    Xil_Out32(BRAM0 + P_COUNT + 0, c0);
    Xil_Out32(BRAM0 + P_COUNT + 4, c1);
    Xil_Out32(BRAM0 + P_COUNT + 8, c2);
    Xil_Out32(BRAM0 + P_M, M);
    Xil_Out32(BRAM0 + P_RAIO2, f2u(RAIO * RAIO));
    if (c1 || c2) for (u32 j = 0; j < 2 * M; j++) Xil_Out32(BRAM0 + P_PED + 4 * j, f2u(ped[j]));
    escreve_pontos(BRAM1, in + c0, c1);
    escreve_pontos(BRAM2, in + c0 + c1, c2);
    dsb();
    u32 go = Xil_In32(BRAM0 + FLAG) + 1;
    Xil_Out32(BRAM0 + FLAG, go);
    XTime_GetTime(&b);
    float d0; u32 p0;
    F(in, out, c0, &d0, &p0);
    XTime_GetTime(&c);
    u32 voltas = 0;
    while (Xil_In32(BRAM1 + FLAG) != go || Xil_In32(BRAM2 + FLAG) != go)
        if (++voltas == TIMEOUT) { xil_printf("TIMEOUT! GO=%d\r\n", (int)go); m.ok = 0; break; }
    XTime_GetTime(&d);
    le_pontos(BRAM1, out + c0, c1);
    le_pontos(BRAM2, out + c0 + c1, c2);
    m.dmin2 = d0; m.perto = p0;
    if (c1) { float x = u2f(Xil_In32(BRAM1 + R_MIN_D2)); if (x < m.dmin2) m.dmin2 = x; m.perto += Xil_In32(BRAM1 + R_PERTO); }
    if (c2) { float x = u2f(Xil_In32(BRAM2 + R_MIN_D2)); if (x < m.dmin2) m.dmin2 = x; m.perto += Xil_In32(BRAM2 + R_PERTO); }
    XTime_GetTime(&e);
    m.fork = b - a; m.arm = c - b; m.espera = d - b; m.join = e - d; m.total = e - a;
    return m;
}

static Medida mede(u32 c0, u32 c1, u32 c2, float (*in)[3], float (*out)[3])
{
    Medida s = { 0 }, m; s.ok = 1;
    for (int r = 0; r < REPS; r++) {
        m = rodada(c0, c1, c2, in, out);
        if (!m.ok) { s.ok = 0; return s; }
        s.fork += m.fork; s.arm += m.arm; s.espera += m.espera; s.join += m.join; s.total += m.total;
        s.dmin2 = m.dmin2; s.perto = m.perto;
    }
    s.fork /= REPS; s.arm /= REPS; s.espera /= REPS; s.join /= REPS; s.total /= REPS;
    return s;
}

static u32 erro_um(u32 n)
{
    float e = 0;
    for (u32 k = 0; k < n; k++) for (u32 j = 0; j < 3; j++) { float d = my_fabs(pout[k][j] - pref[k][j]); if (d > e) e = d; }
    return (u32)(e * 1e6f);
}

static void imprime(const char *nome, u32 c0, u32 c1, u32 c2, Medida m, u32 t_seq, u32 perto_ref, int confere)
{
    u32 tot = us(m.total), n = c0 + c1 + c2;
    xil_printf("CSV,%d,%s,%d,%d,%d,%d,%d,%d,%d,%d,", (int)M, nome, (int)c0, (int)c1, (int)c2,
               (int)us(m.fork), (int)us(m.arm), (int)us(m.espera), (int)us(m.join), (int)tot);
    if (n == N_TOTAL && tot) { u32 sp = (u32)((10000ull * t_seq) / tot); xil_printf("%d.%04d", (int)(sp / 10000), (int)(sp % 10000)); }
    else xil_printf("-");
    if (confere) xil_printf(",%d,%d,%s\r\n", (int)erro_um(n), (int)m.perto, m.perto == perto_ref ? "ok" : "DIFERENTE");
    else xil_printf(",-1,%d,-\r\n", (int)m.perto);
}

int main(void)
{
    XTime a, b;
    usleep(1);
    xil_printf("\r\n=== Q3 EXTRA: transformacao + pedestre mais proximo, M variavel ===\r\n");
    xil_printf("N=%d, N_CAL=%d, REPS=%d\r\n", N_TOTAL, N_CAL, REPS);
    T0_gera_nuvem(); T1_monta_Rt(); gera_pedestres();
    xil_printf("CSV,M,exp,pts_ARM,pts_MB1,pts_MB2,fork_us,ARM_us,F_us,join_us,total_us,speedup,erro_um,pts_perto,confere\r\n");

    for (u32 im = 0; im < sizeof(LISTA_M) / sizeof(LISTA_M[0]); im++) {
        M = LISTA_M[im];

        /* referencia: ARM sozinho, N pontos */
        XTime soma = 0; float dref; u32 pref_perto = 0;
        for (int r = 0; r < REPS; r++) {
            XTime_GetTime(&a); F(pin, pref, N_TOTAL, &dref, &pref_perto); XTime_GetTime(&b); soma += b - a;
        }
        Medida seq = { 0 }; seq.total = soma / REPS; seq.arm = seq.total; seq.perto = pref_perto;
        u32 t_seq = us(seq.total); if (!t_seq) t_seq = 1;
        imprime("SEQ", N_TOTAL, 0, 0, seq, t_seq, pref_perto, 0);

        /* calibracao: cada nucleo sozinho */
        Medida sa = mede(N_CAL, 0, 0, pin, pout);
        Medida s1 = mede(0, N_CAL, 0, pin, pout);
        Medida s2 = mede(0, 0, N_CAL, pin, pout);
        if (!sa.ok || !s1.ok || !s2.ok) { xil_printf("Os MicroBlaze nao responderam.\r\n"); return 1; }
        imprime("SO_ARM", N_CAL, 0, 0, sa, t_seq, 0, 0);
        imprime("SO_MB1", 0, N_CAL, 0, s1, t_seq, 0, 0);
        imprime("SO_MB2", 0, 0, N_CAL, s2, t_seq, 0, 0);

        /* custos por ponto, em ticks (float) */
        float t0 = (float)sa.arm / N_CAL;
        float tm = (float)(s1.espera > s2.espera ? s1.espera : s2.espera) / N_CAL;
        float tc = (float)((s1.fork + s1.join) > (s2.fork + s2.join) ? (s1.fork + s1.join) : (s2.fork + s2.join)) / N_CAL;

        /* melhor c (pontos por MicroBlaze) pelo modelo com comunicacao */
        u32 cbest = 0; float tbest = (float)N_TOTAL * t0;
        for (u32 c = 1; c <= MB_MAX_PTS && 2 * c <= N_TOTAL; c++) {
            float ta = (float)(N_TOTAL - 2 * c) * t0, tb = (float)c * tm;
            float tt = 2 * c * tc + (ta > tb ? ta : tb);
            if (tt < tbest) { tbest = tt; cbest = c; }
        }
        xil_printf("M=%d: por ponto ARM=%d ns, MB=%d ns, comunicacao=%d ns -> modelo: %d pontos por MB, %d us previstos\r\n",
                   (int)M, (int)(t0 * 1e9f / (COUNTS_PER_SECOND)), (int)(tm * 1e9f / (COUNTS_PER_SECOND)),
                   (int)(tc * 1e9f / (COUNTS_PER_SECOND)), (int)cbest, (int)(tbest * 1e6f / (COUNTS_PER_SECOND)));

        u32 e1 = N_TOTAL / 3; if (e1 > MB_MAX_PTS) e1 = MB_MAX_PTS;
        Medida fi = mede(N_TOTAL - 2 * e1, e1, e1, pin, pout);
        if (fi.ok) imprime("FJ_IGUAL", N_TOTAL - 2 * e1, e1, e1, fi, t_seq, pref_perto, 1);
        Medida fo = mede(N_TOTAL - 2 * cbest, cbest, cbest, pin, pout);
        if (fo.ok) imprime("FJ_OPT", N_TOTAL - 2 * cbest, cbest, cbest, fo, t_seq, pref_perto, 1);
    }
    xil_printf("Fim.\r\n");
    return 0;
}
