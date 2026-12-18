/*
 * main.c do ARM -- Q3: transformacao de nuvem de pontos em fork-join (ARM + 2 MicroBlaze)
 *
 * Grafo do slide 18:
 *   T0  gera uma varredura sintetica de lidar (N pontos, referencial do lidar)
 *   T1  monta R e t (sin/cos so aqui, no ARM) e faz o fork (pontos -> BRAM1/BRAM2, GO)
 *   F   cada nucleo transforma a sua fatia: p_robo = R * p_lidar + t
 *   F6  join: espera os DONE, le os pontos de volta, junta os minimos
 *   F7  decide: obstaculo mais perto que LIMIAR -> REDUZIR
 *   F8  imprime resultados e tempos (UART)
 *
 * Experimentos impressos (linhas "CSV," prontas para copiar numa planilha):
 *   SEQ        ARM sozinho, N pontos (referencia de tempo e de resultado)
 *   SO_ARM/SO_MB1/SO_MB2  cada nucleo sozinho com N_CAL pontos (slide 19)
 *   FJ_IGUAL   fork-join com divisao em partes iguais
 *   FJ_PROP    fork-join com divisao proporcional a velocidade medida
 */
#include "xil_printf.h"
#include "xiltimer.h"          /* Vitis 2024+: XTime_GetTime e COUNTS_PER_SECOND */
#include "xtimer_config.h"
#include "sleep.h"
#include "xpseudo_asm.h"
#include "q3_shared.h"

#define N_TOTAL 1200            /* pontos da varredura                          */
#define N_CAL   600             /* pontos da medida "cada nucleo sozinho"       */
#define REPS    10              /* repeticoes de cada medida (faz a media)      */
#define LIMIAR  1.0f            /* F7: obstaculo a menos de 1 m -> REDUZIR      */
#define TIMEOUT 50000000u       /* voltas de espera pelo DONE antes de desistir */

#define PI 3.14159265f

static float pin[N_TOTAL][3];   /* T0: nuvem no referencial do lidar   */
static float pref[N_TOTAL][3];  /* resultado do ARM sozinho (referencia) */
static float pout[N_TOTAL][3];  /* resultado do fork-join               */
static float R[9], T[3];

/* ---------- pequenas funcoes de matematica (evita depender da libm) ---------- */
static float my_sin(float x)
{
    while (x >  PI) x -= 2 * PI;
    while (x < -PI) x += 2 * PI;
    float x2 = x * x, termo = x, soma = x;
    for (int k = 1; k <= 8; k++) {               /* serie de Taylor */
        termo *= -x2 / ((2 * k) * (2 * k + 1));
        soma += termo;
    }
    return soma;
}
static float my_cos(float x) { return my_sin(x + PI / 2); }
static float my_fabs(float x) { return x < 0 ? -x : x; }
static float my_sqrt(float x)
{
    if (x <= 0) return 0;
    float r = x > 1 ? x : 1;
    for (int i = 0; i < 30; i++) r = 0.5f * (r + x / r);  /* Newton */
    return r;
}

static u32 semente = 12345u;                     /* gerador fixo: mesma nuvem sempre */
static float ruido(void)                         /* +-1 cm */
{
    semente = semente * 1664525u + 1013904223u;
    return ((float)(semente >> 8) / 16777216.0f - 0.5f) * 0.02f;
}

static u32 us(XTime ticks) { return (u32)((ticks * 1000000ull) / (COUNTS_PER_SECOND)); }

/* ---------- T0: varredura sintetica ----------
 * lidar no meio de uma sala 6 m x 4 m, 4 camadas de elevacao,
 * com um pilar (raio 0,15 m) a 0,8 m na frente-esquerda do lidar. */
static void T0_gera_nuvem(void)
{
    const float hx = 3.0f, hy = 2.0f;
    const float elev[4] = { -0.10f, 0.0f, 0.10f, 0.20f };
    const float px = 0.55f, py = 0.58f, pr = 0.15f;   /* pilar */
    for (u32 i = 0; i < N_TOTAL; i++) {
        float a = 2 * PI * (float)(i / 4) / (float)(N_TOTAL / 4) - PI;
        float e = elev[i % 4];
        float ca = my_cos(a), sa = my_sin(a);
        float rx = my_fabs(ca) > 1e-6f ? hx / my_fabs(ca) : 1e9f;
        float ry = my_fabs(sa) > 1e-6f ? hy / my_fabs(sa) : 1e9f;
        float r = rx < ry ? rx : ry;                  /* parede */
        float b = ca * px + sa * py;                  /* raio x pilar */
        float c = px * px + py * py - pr * pr;
        float disc = b * b - c;
        if (b > 0 && disc > 0) {
            float rp = b - my_sqrt(disc);
            if (rp < r) r = rp;
        }
        r += ruido();
        float ce = my_cos(e);
        pin[i][0] = r * ce * ca;
        pin[i][1] = r * ce * sa;
        pin[i][2] = r * my_sin(e);
    }
}

/* ---------- T1: R = Rz(yaw) * Ry(pitch), t = posicao do lidar no robo ---------- */
static void T1_monta_Rt(void)
{
    float yaw = 30.0f * PI / 180, pitch = 5.0f * PI / 180;
    float cy = my_cos(yaw), sy = my_sin(yaw), cp = my_cos(pitch), sp = my_sin(pitch);
    R[0] = cy * cp; R[1] = -sy; R[2] = cy * sp;
    R[3] = sy * cp; R[4] =  cy; R[5] = sy * sp;
    R[6] = -sp;     R[7] = 0;   R[8] = cp;
    T[0] = 0.20f; T[1] = 0.0f; T[2] = 0.35f;     /* lidar 20 cm a frente, 35 cm de altura */
}

/* ---------- F no ARM: mesma conta dos MicroBlaze ---------- */
static void F_transforma(float (*in)[3], float (*out)[3], u32 n, float *best, u32 *bi)
{
    float b = 1e30f; u32 ib = 0;
    for (u32 k = 0; k < n; k++) {
        float x = in[k][0], y = in[k][1], z = in[k][2];
        float xr = R[0] * x + R[1] * y + R[2] * z + T[0];
        float yr = R[3] * x + R[4] * y + R[5] * z + T[1];
        float zr = R[6] * x + R[7] * y + R[8] * z + T[2];
        out[k][0] = xr; out[k][1] = yr; out[k][2] = zr;
        float d2 = xr * xr + yr * yr;
        if (d2 < b) { b = d2; ib = k; }
    }
    *best = b; *bi = ib;
}

static void escreve_pontos(u32 base, float (*p)[3], u32 n)
{
    for (u32 k = 0; k < n; k++)
        for (u32 j = 0; j < 3; j++)
            Xil_Out32(base + 12 * k + 4 * j, f2u(p[k][j]));
}
static void le_pontos(u32 base, float (*p)[3], u32 n)
{
    for (u32 k = 0; k < n; k++)
        for (u32 j = 0; j < 3; j++)
            p[k][j] = u2f(Xil_In32(base + 12 * k + 4 * j));
}

/* ---------- uma rodada do grafo: fork (T1) -> F em paralelo -> join (F6) ---------- */
typedef struct {
    XTime fork, arm, espera, join, total;        /* em ticks do timer global */
    float dmin2; u32 imin; int ok;
} Medida;

static Medida rodada(u32 c0, u32 c1, u32 c2, float (*in)[3], float (*out)[3])
{
    Medida m; XTime a, b, c, d, e;
    m.ok = 1;
    XTime_GetTime(&a);

    /* fork: parametros na BRAM0, fatia de cada MicroBlaze na sua BRAM, depois o GO */
    for (u32 i = 0; i < 9; i++) Xil_Out32(BRAM0 + P_R + 4 * i, f2u(R[i]));
    for (u32 i = 0; i < 3; i++) Xil_Out32(BRAM0 + P_T + 4 * i, f2u(T[i]));
    Xil_Out32(BRAM0 + P_COUNT + 0, c0);
    Xil_Out32(BRAM0 + P_COUNT + 4, c1);
    Xil_Out32(BRAM0 + P_COUNT + 8, c2);
    escreve_pontos(BRAM1, in + c0, c1);
    escreve_pontos(BRAM2, in + c0 + c1, c2);
    dsb();                                       /* tudo escrito antes do GO */
    u32 go = Xil_In32(BRAM0 + FLAG) + 1;
    Xil_Out32(BRAM0 + FLAG, go);
    XTime_GetTime(&b);

    /* o ARM faz a sua fatia enquanto os MicroBlaze trabalham */
    float d0; u32 i0;
    F_transforma(in, out, c0, &d0, &i0);
    XTime_GetTime(&c);

    /* join: espera os dois DONE (o MicroBlaze sem pontos responde logo) */
    u32 voltas = 0;
    while (Xil_In32(BRAM1 + FLAG) != go || Xil_In32(BRAM2 + FLAG) != go) {
        if (++voltas == TIMEOUT) {
            xil_printf("TIMEOUT! GO=%d DONE1=%d DONE2=%d\r\n", (int)go,
                       (int)Xil_In32(BRAM1 + FLAG), (int)Xil_In32(BRAM2 + FLAG));
            m.ok = 0;
            break;
        }
    }
    XTime_GetTime(&d);

    /* F6: le os pontos transformados e junta os minimos */
    le_pontos(BRAM1, out + c0, c1);
    le_pontos(BRAM2, out + c0 + c1, c2);
    m.dmin2 = d0; m.imin = i0;
    if (c1) {
        float d1 = u2f(Xil_In32(BRAM1 + R_MIN_D2));
        if (d1 < m.dmin2) { m.dmin2 = d1; m.imin = c0 + Xil_In32(BRAM1 + R_MIN_IX); }
    }
    if (c2) {
        float d2 = u2f(Xil_In32(BRAM2 + R_MIN_D2));
        if (d2 < m.dmin2) { m.dmin2 = d2; m.imin = c0 + c1 + Xil_In32(BRAM2 + R_MIN_IX); }
    }
    XTime_GetTime(&e);

    m.fork = b - a; m.arm = c - b; m.espera = d - b; m.join = e - d; m.total = e - a;
    return m;
}

/* media de REPS rodadas */
static Medida mede(u32 c0, u32 c1, u32 c2, float (*in)[3], float (*out)[3])
{
    Medida s = { 0 }, m;
    s.ok = 1;
    for (int r = 0; r < REPS; r++) {
        m = rodada(c0, c1, c2, in, out);
        if (!m.ok) { s.ok = 0; return s; }
        s.fork += m.fork; s.arm += m.arm; s.espera += m.espera;
        s.join += m.join; s.total += m.total;
        s.dmin2 = m.dmin2; s.imin = m.imin;
    }
    s.fork /= REPS; s.arm /= REPS; s.espera /= REPS; s.join /= REPS; s.total /= REPS;
    return s;
}

/* maior diferenca entre o fork-join e a referencia, em micrometros */
static u32 erro_um(u32 n)
{
    float e = 0;
    for (u32 k = 0; k < n; k++)
        for (u32 j = 0; j < 3; j++) {
            float d = my_fabs(pout[k][j] - pref[k][j]);
            if (d > e) e = d;
        }
    return (u32)(e * 1e6f);
}

static void imprime(const char *nome, u32 c0, u32 c1, u32 c2, Medida m, u32 t_seq, int confere)
{
    /* speedup = T(ARM sozinho, N pontos) / T(experimento), com 4 casas decimais.
     * So faz sentido para quem processa os N pontos (SEQ e FJ_*); nos SO_* sai "-". */
    u32 tot = us(m.total);
    u32 n = c0 + c1 + c2;
    u32 dmm = (u32)(my_sqrt(m.dmin2) * 1000);
    xil_printf("CSV,%s,%d,%d,%d,%d,%d,%d,%d,%d,", nome,
               (int)c0, (int)c1, (int)c2,
               (int)us(m.fork), (int)us(m.arm), (int)us(m.espera), (int)us(m.join), (int)tot);
    if (n == N_TOTAL && tot) {
        u32 sp = (u32)((10000ull * t_seq) / tot);
        xil_printf("%d.%04d", (int)(sp / 10000), (int)(sp % 10000));
    } else {
        xil_printf("-");
    }
    xil_printf(",%d,%d\r\n", confere ? (int)erro_um(n) : -1, (int)dmm);
}

int main(void)
{
    XTime a, b, c;
    usleep(1);                                   /* inicializa o timer do xiltimer */
    xil_printf("\r\n=== Q3: nuvem de pontos em fork-join (1 ARM + 2 MicroBlaze) ===\r\n");
    xil_printf("N=%d pontos, N_CAL=%d, REPS=%d, timer=%d Hz\r\n",
               N_TOTAL, N_CAL, REPS, (int)(COUNTS_PER_SECOND));

    XTime_GetTime(&a); T0_gera_nuvem();  XTime_GetTime(&b);
    T1_monta_Rt();                       XTime_GetTime(&c);
    xil_printf("T0 (gerar nuvem) = %d us, T1 (montar R,t) = %d us\r\n", (int)us(b - a), (int)us(c - b));

    /* referencia: ARM sozinho com todos os pontos */
    Medida seq = { 0 };
    float dref; u32 iref;
    for (int r = 0; r < REPS; r++) {
        XTime_GetTime(&a);
        F_transforma(pin, pref, N_TOTAL, &dref, &iref);
        XTime_GetTime(&b);
        seq.total += b - a;
    }
    seq.total /= REPS; seq.arm = seq.total; seq.dmin2 = dref; seq.imin = iref;
    u32 t_seq = us(seq.total);
    if (t_seq == 0) t_seq = 1;

    xil_printf("\r\nCSV,exp,pts_ARM,pts_MB1,pts_MB2,fork_us,ARM_us,F_us,join_us,total_us,speedup,erro_um,dmin_mm\r\n");
    imprime("SEQ", N_TOTAL, 0, 0, seq, t_seq, 0);

    /* slide 19: cada nucleo sozinho com N_CAL pontos */
    Medida sa = mede(N_CAL, 0, 0, pin, pout);
    Medida s1 = mede(0, N_CAL, 0, pin, pout);
    Medida s2 = mede(0, 0, N_CAL, pin, pout);
    if (!sa.ok || !s1.ok || !s2.ok) {
        xil_printf("Os MicroBlaze nao responderam. Confira se os ELFs dos MB foram carregados ANTES do ARM.\r\n");
        return 1;
    }
    imprime("SO_ARM", N_CAL, 0, 0, sa, t_seq, 0);
    imprime("SO_MB1", 0, N_CAL, 0, s1, t_seq, 0);
    imprime("SO_MB2", 0, 0, N_CAL, s2, t_seq, 0);

    /* velocidade de cada nucleo = pontos por segundo na parte F (sem fork/join) */
    float v0 = (float)N_CAL / (float)(sa.arm ? sa.arm : 1);
    float v1 = (float)N_CAL / (float)(s1.espera ? s1.espera : 1);
    float v2 = (float)N_CAL / (float)(s2.espera ? s2.espera : 1);
    /* tempo por ponto (ns) e velocidade relativa ao ARM em partes por milhao */
    xil_printf("Tempo por ponto: ARM = %d ns, MB1 = %d ns, MB2 = %d ns\r\n",
               (int)((1000ull * us(sa.arm)) / N_CAL), (int)((1000ull * us(s1.espera)) / N_CAL),
               (int)((1000ull * us(s2.espera)) / N_CAL));
    u32 r1 = (u32)(1000000.0f * v1 / v0), r2 = (u32)(1000000.0f * v2 / v0);
    xil_printf("Velocidade relativa ao ARM: MB1 = %d.%04d pct, MB2 = %d.%04d pct (ARM %d x mais rapido)\r\n",
               (int)(r1 / 10000), (int)(r1 % 10000), (int)(r2 / 10000), (int)(r2 % 10000),
               (int)(v1 > 0 ? v0 / v1 : 0));

    /* fork-join, partes iguais (limitado a MB_MAX_PTS por MicroBlaze) */
    u32 e1 = N_TOTAL / 3; if (e1 > MB_MAX_PTS) e1 = MB_MAX_PTS;
    u32 e2 = e1, e0 = N_TOTAL - e1 - e2;
    Medida fi = mede(e0, e1, e2, pin, pout);
    if (fi.ok) imprime("FJ_IGUAL", e0, e1, e2, fi, t_seq, 1);

    /* fork-join, partes proporcionais a velocidade */
    /* fatia ideal c_k = N * v_k / soma(v), arredondada PARA BAIXO nos MicroBlaze;
     * depois tira pontos de um MicroBlaze enquanto ele terminaria DEPOIS do ARM
     * (o join espera o mais lento: nao vale dar a ele um ponto que atrasa tudo). */
    float vs = v0 + v1 + v2;
    u32 p1 = (u32)(N_TOTAL * v1 / vs); if (p1 > MB_MAX_PTS) p1 = MB_MAX_PTS;
    u32 p2 = (u32)(N_TOTAL * v2 / vs); if (p2 > MB_MAX_PTS) p2 = MB_MAX_PTS;
    u32 p0 = N_TOTAL - p1 - p2;
    while (p1 > 0 && (float)p1 / v1 > (float)p0 / v0) { p1--; p0++; }
    while (p2 > 0 && (float)p2 / v2 > (float)p0 / v0) { p2--; p0++; }
    Medida fp = mede(p0, p1, p2, pin, pout);
    if (fp.ok) imprime("FJ_PROP", p0, p1, p2, fp, t_seq, 1);

    /* F7: decisao com o resultado do fork-join proporcional */
    float dmin = my_sqrt(fp.dmin2);
    xil_printf("\r\nF7: obstaculo mais proximo a %d mm do robo (ponto %d) -> %s\r\n",
               (int)(dmin * 1000), (int)fp.imin, dmin < LIMIAR ? "REDUZIR VELOCIDADE" : "SEGUIR");
    xil_printf("Fim.\r\n");
    return 0;
}
