/*
 * q3_shared.h -- Q3 (nuvem de pontos em fork-join): mapa da memoria compartilhada
 *
 * Mesmos enderecos e mesmo protocolo GO/DONE da Q2:
 *   BRAM0 0x4000_0000 : parametros (R, t, quantos pontos cada nucleo faz) + GO
 *   BRAM1 0x4200_0000 : pontos do MicroBlaze 1 (transformados no lugar) + DONE1
 *   BRAM2 0x4400_0000 : pontos do MicroBlaze 2 (transformados no lugar) + DONE2
 *   A ultima palavra de cada BRAM (+0x1FFC) e o sinalizador, como na Q2.
 *
 * Copiar este arquivo para o src/ dos tres aplicativos (arm_app, mb1_app, mb2_app).
 */
#ifndef Q3_SHARED_H
#define Q3_SHARED_H

#include "xil_types.h"
#include "xil_io.h"

#define BRAM0 0x40000000u
#define BRAM1 0x42000000u
#define BRAM2 0x44000000u
#define FLAG  0x1FFCu           /* GO na BRAM0, DONE na BRAM1/BRAM2 */

/* BRAM0: parametros escritos pelo ARM antes do GO */
#define P_R      0x0000u        /* 9 floats: R00 R01 R02 R10 ... R22   */
#define P_T      0x0024u        /* 3 floats: tx ty tz                  */
#define P_COUNT  0x0030u        /* 3 words : pontos do ARM, MB1, MB2   */

/* BRAM1/BRAM2: ponto k ocupa 12 bytes a partir de 12*k (x, y, z em float);
 * o MicroBlaze sobrescreve cada ponto com o ponto transformado.
 * 680 pontos * 12 B = 8160 B = 0x1FE0: o resultado fica logo depois. */
#define MB_MAX_PTS 680u
#define R_MIN_D2   0x1FE0u      /* float: menor distancia^2 (plano xy) na fatia */
#define R_MIN_IX   0x1FE4u      /* indice (local) do ponto mais proximo         */

/* float <-> palavra de 32 bits, para passar pelo Xil_In32/Xil_Out32 */
static inline u32 f2u(float f) { union { float f; u32 u; } c; c.f = f; return c.u; }
static inline float u2f(u32 u) { union { float f; u32 u; } c; c.u = u; return c.f; }

#endif
