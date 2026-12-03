/*
 * MT417 - Laboratorio 3-4 - Problema 10(c): codificador y decodificador IMA ADPCM (mono, 4 bits/muestra).
 *
 * Formato IMA ADPCM de Microsoft (WAV, wFormatTag = 0x0011), sin bibliotecas: solo <stdint.h> y <stddef.h>.
 * Se compila igual en la PC (gcc) y en el ESP32 (componente ESP-IDF).
 *
 * Bloque de nBlockAlign = 256 bytes (mono):
 *   bytes 0-1  muestra inicial x[0] (int16, little endian), sin cuantizar
 *   byte  2    indice del paso i (0..88) con el que se decodifica el resto del bloque
 *   byte  3    reservado (0)
 *   bytes 4-255  252 bytes = 504 codigos de 4 bits; en cada byte va primero el nibble BAJO
 *   => muestras por bloque = 1 + 504 = 505;  razon de compresion = 505*2/256 = 3.9453 (frente a PCM 16 bits)
 *
 * Ecuacion (11) del enunciado, con el signo corregido (advertencia A: sgn(c3) = 1 - 2*c3):
 *   d[n] = (1 - 2 c3) * D[n] * (c2 + c1/2 + c0/4 + 1/8),   xr[n] = sat16(xr[n-1] + d[n]),
 *   i[n+1] = sat_[0,88](i[n] + T[c]),   D = TABLA_PASO[i].
 * En enteros cada termino se trunca por separado (D>>1, D>>2, D>>3), igual que el estandar IMA:
 * codificador y decodificador hacen EXACTAMENTE la misma cuenta, por eso no se desincronizan.
 */
#ifndef MT417_IMA_ADPCM_H
#define MT417_IMA_ADPCM_H

#include <stdint.h>
#include <stddef.h>

#ifdef __cplusplus
extern "C" {
#endif

#define IMA_BLOQUE_BYTES      256                                   /* nBlockAlign */
#define IMA_CABECERA_BLOQUE   4                                     /* bytes de cabecera por bloque (mono) */
#define IMA_MUESTRAS_BLOQUE   (1 + 2 * (IMA_BLOQUE_BYTES - IMA_CABECERA_BLOQUE))   /* 505 = wSamplesPerBlock */

typedef struct {
    int32_t pred;     /* ultima muestra reconstruida xr[n-1] (rango int16) */
    int32_t indice;   /* indice del paso i[n], 0..88 */
} ima_estado_t;

extern const int16_t IMA_TABLA_PASO[89];   /* D: 7 ... 32767, crece ~10 % por indice */
extern const int8_t  IMA_TABLA_AJUSTE[16]; /* T: -1 -1 -1 -1 2 4 6 8 (y lo mismo con signo) */

void    ima_iniciar(ima_estado_t *st);
/* Una muestra: devuelve el codigo de 4 bits y actualiza el estado con la muestra RECONSTRUIDA. */
uint8_t ima_codificar_muestra(ima_estado_t *st, int16_t x);
int16_t ima_decodificar_muestra(ima_estado_t *st, uint8_t codigo);

/* Codifica n muestras (1 <= n <= 505) en un bloque de 256 bytes. Si n < 505 rellena repitiendo la ultima
 * muestra (sin clic al final; el numero real de muestras va en el chunk 'fact' del WAV).
 * El indice del paso pasa de un bloque al siguiente en st. Devuelve IMA_BLOQUE_BYTES o 0 si n no es valido. */
size_t  ima_codificar_bloque(ima_estado_t *st, const int16_t *x, size_t n, uint8_t *bloque);

/* Decodifica un bloque de nbytes (5..256; el ultimo de un archivo puede venir corto). Devuelve las muestras
 * escritas en y (como maximo 505) o 0 si la cabecera no es valida (indice > 88 o nbytes < 5). */
size_t  ima_decodificar_bloque(const uint8_t *bloque, size_t nbytes, int16_t *y);

/* Adler-32 (zlib): suma de verificacion para comparar la salida del C con la de MATLAB sin mover binarios. */
uint32_t mt417_adler32(const uint8_t *datos, size_t n, uint32_t previo);

#ifdef __cplusplus
}
#endif
#endif
