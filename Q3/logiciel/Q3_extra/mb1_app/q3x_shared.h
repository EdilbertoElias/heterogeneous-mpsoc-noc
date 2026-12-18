/*
 * q3x_shared.h -- Q3 EXTRA: transformacao + associacao ponto -> pedestre mais proximo
 * Mesmos enderecos e mesmo protocolo GO/DONE da Q2/Q3.
 *
 * BRAM0: R, t, quantos pontos por nucleo (como na Q3) + M pedestres (x,y) + raio^2
 * BRAM1/BRAM2: pontos do MicroBlaze (transformados no lugar) + resultado + DONE
 */
#ifndef Q3X_SHARED_H
#define Q3X_SHARED_H

#include "xil_types.h"
#include "xil_io.h"

#define BRAM0 0x40000000u
#define BRAM1 0x42000000u
#define BRAM2 0x44000000u
#define FLAG  0x1FFCu

#define P_R      0x0000u        /* 9 floats                          */
#define P_T      0x0024u        /* 3 floats                          */
#define P_COUNT  0x0030u        /* 3 words: pontos ARM, MB1, MB2     */
#define P_M      0x003Cu        /* numero de pedestres               */
#define P_RAIO2  0x0040u        /* float: raio^2 de "ponto perto de um pedestre" */
#define P_PED    0x0100u        /* M pares (x, y) em float           */
#define M_MAX    256u           /* 256 * 8 B = 2 KB                  */

#define MB_MAX_PTS 680u
#define R_MIN_D2   0x1FE0u      /* float: menor distancia^2 ponto-pedestre na fatia */
#define R_PERTO    0x1FE4u      /* quantos pontos da fatia estao a menos de raio de um pedestre */

static inline u32 f2u(float f) { union { float f; u32 u; } c; c.f = f; return c.u; }
static inline float u2f(u32 u) { union { float f; u32 u; } c; c.u = u; return c.f; }

#endif
