/*
 * main.c dos MicroBlaze -- Q3 EXTRA
 * Por ponto: p_robo = R * p_lidar + t, depois procura o pedestre mais proximo (M pedestres).
 * O trabalho por ponto cresce com M: e isso que o experimento varia.
 * mb1_app: CORE 1, mb2_app: CORE 2
 */
#include "q3x_shared.h"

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

static float ped[2 * M_MAX];    /* copia local dos pedestres (memoria local do MicroBlaze) */

static void atende(u32 go)
{
    float R[9], t[3];
    for (u32 i = 0; i < 9; i++) R[i] = u2f(Xil_In32(BRAM0 + P_R + 4 * i));
    for (u32 i = 0; i < 3; i++) t[i] = u2f(Xil_In32(BRAM0 + P_T + 4 * i));
    u32 n = Xil_In32(BRAM0 + P_COUNT + 4 * CORE);
    u32 m = Xil_In32(BRAM0 + P_M);
    float raio2 = u2f(Xil_In32(BRAM0 + P_RAIO2));
    if (n > MB_MAX_PTS) n = MB_MAX_PTS;
    if (m > M_MAX) m = M_MAX;
    for (u32 j = 0; j < 2 * m; j++) ped[j] = u2f(Xil_In32(BRAM0 + P_PED + 4 * j));

    float best = 1e30f;
    u32 perto = 0;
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

        float dmin = 1e30f;                      /* pedestre mais proximo deste ponto */
        for (u32 j = 0; j < m; j++) {
            float dx = xr - ped[2 * j], dy = yr - ped[2 * j + 1];
            float d2 = dx * dx + dy * dy;
            if (d2 < dmin) dmin = d2;
        }
        if (dmin < raio2) perto++;
        if (dmin < best) best = dmin;
    }
    Xil_Out32(MINHA_BRAM + R_MIN_D2, f2u(best));
    Xil_Out32(MINHA_BRAM + R_PERTO, perto);
    Xil_Out32(DONE, go);
}

int main(void)
{
    u32 antes = Xil_In32(GO);
    while (1) {
        u32 go;
        while ((go = Xil_In32(GO)) == antes)
            ;
        atende(go);
        antes = go;
    }
}
