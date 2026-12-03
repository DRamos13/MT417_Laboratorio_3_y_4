/*
 * MT417 - senal de prueba entera y reproducible (la misma en la PC y en el ESP32) para comparar bit a bit
 * el IMA ADPCM del ESP32 con el de la PC (bench adpcm, 10(c,d)).
 * Triangular de 220.5 Hz (a 44.1 kHz) + ruido paso-bajo, con la envolvente cambiando cada 4096 muestras
 * (x1 y x1/8) para que el paso adaptativo suba y baje. Solo aritmetica entera: no depende de la FPU.
 */
#ifndef MT417_SENAL_PRUEBA_H
#define MT417_SENAL_PRUEBA_H

#include <stdint.h>
#include <stddef.h>

static inline void senal_prueba(int16_t *x, size_t n)
{
    uint32_t s = 20261101u;
    int32_t lp = 0;
    for (size_t i = 0; i < n; i++) {
        s = s * 1664525u + 1013904223u;
        const int32_t r = (int32_t)(s >> 16) - 32768;
        lp += (r - lp) / 8;
        const int32_t t = (int32_t)(i % 200u);
        int32_t v = ((t < 100) ? (t * 400 - 20000) : (60000 - t * 400)) + lp;
        if ((i / 4096u) & 1u) v /= 8;
        if (v > 32767) v = 32767;
        if (v < -32768) v = -32768;
        x[i] = (int16_t)v;
    }
}

/* Valores de referencia calculados en la PC (gcc, x86-64) con ima_adpcm.c y 64 bloques de 505 muestras. */
#define SENAL_PRUEBA_BLOQUES   64
#define SENAL_PRUEBA_ADLER_PC  0xFB661277u   /* Adler-32 de los 64 bloques (igual en 64 y 32 bits) */
#define SENAL_PRUEBA_SNR_PC    30.93         /* dB, codificar -> decodificar */

#endif
