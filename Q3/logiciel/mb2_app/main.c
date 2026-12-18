/*
 * main.c dos MicroBlaze -- Q3, funcoes F (transformacao da nuvem de pontos)
 *
 * O MESMO arquivo serve para os dois MicroBlaze: so muda a linha CORE.
 *   mb1_app: #define CORE 1
 *   mb2_app: #define CORE 2
 *
 * Laco igual ao da Q2: espera o GO mudar, faz o trabalho da rodada, responde DONE = go.
 * Trabalho da rodada: p_robo = R * p_lidar + t para cada ponto da sua BRAM,
 * guardando o ponto mais proximo do robo (distancia no plano xy).
 */
#include "q3_shared.h"

#ifndef CORE
#define CORE 2                  /* mb2_app */
#endif

#if CORE == 1
#define MINHA_BRAM BRAM1
#else
#define MINHA_BRAM BRAM2
#endif

#define GO   (BRAM0 + FLAG)
#define DONE (MINHA_BRAM + FLAG)

static void atende(u32 go)
{
    float R[9], t[3];
    for (u32 i = 0; i < 9; i++) R[i] = u2f(Xil_In32(BRAM0 + P_R + 4 * i));
    for (u32 i = 0; i < 3; i++) t[i] = u2f(Xil_In32(BRAM0 + P_T + 4 * i));
    u32 n = Xil_In32(BRAM0 + P_COUNT + 4 * CORE);
    if (n > MB_MAX_PTS) n = MB_MAX_PTS;

    float best = 1e30f;
    u32 bi = 0;
    for (u32 k = 0; k < n; k++) {
        u32 a = MINHA_BRAM + 12 * k;
        float x = u2f(Xil_In32(a));
        float y = u2f(Xil_In32(a + 4));
        float z = u2f(Xil_In32(a + 8));

        float xr = R[0] * x + R[1] * y + R[2] * z + t[0];
        float yr = R[3] * x + R[4] * y + R[5] * z + t[1];
        float zr = R[6] * x + R[7] * y + R[8] * z + t[2];

        Xil_Out32(a,     f2u(xr));
        Xil_Out32(a + 4, f2u(yr));
        Xil_Out32(a + 8, f2u(zr));

        float d2 = xr * xr + yr * yr;
        if (d2 < best) { best = d2; bi = k; }
    }
    Xil_Out32(MINHA_BRAM + R_MIN_D2, f2u(best));
    Xil_Out32(MINHA_BRAM + R_MIN_IX, bi);
    Xil_Out32(DONE, go);                         /* "terminei a rodada go" */
}

int main(void)
{
    u32 antes = Xil_In32(GO);
    while (1) {
        u32 go;
        while ((go = Xil_In32(GO)) == antes)     /* espera o ARM dar a largada */
            ;
        atende(go);
        antes = go;
    }
}
