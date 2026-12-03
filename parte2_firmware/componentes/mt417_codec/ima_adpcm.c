/*
 * MT417 - Laboratorio 3-4 - Problema 10(c): IMA ADPCM en C, sin bibliotecas. Ver ima_adpcm.h.
 * Referencia del algoritmo: IMA, "Recommended practices for enhancing digital audio compatibility in
 * multimedia systems", rev. 3.00, 1992 [29]; contenedor: Microsoft/IBM, Multimedia Programming Interface
 * and Data Specifications 1.0, 1991 [32].
 */
#include "ima_adpcm.h"

const int16_t IMA_TABLA_PASO[89] = {
        7,     8,     9,    10,    11,    12,    13,    14,    16,    17,
       19,    21,    23,    25,    28,    31,    34,    37,    41,    45,
       50,    55,    60,    66,    73,    80,    88,    97,   107,   118,
      130,   143,   157,   173,   190,   209,   230,   253,   279,   307,
      337,   371,   408,   449,   494,   544,   598,   658,   724,   796,
      876,   963,  1060,  1166,  1282,  1411,  1552,  1707,  1878,  2066,
     2272,  2499,  2749,  3024,  3327,  3660,  4026,  4428,  4871,  5358,
     5894,  6484,  7132,  7845,  8630,  9493, 10442, 11487, 12635, 13899,
    15289, 16818, 18500, 20350, 22385, 24623, 27086, 29794, 32767
};

const int8_t IMA_TABLA_AJUSTE[16] = { -1, -1, -1, -1, 2, 4, 6, 8,  -1, -1, -1, -1, 2, 4, 6, 8 };

static inline int32_t sat16(int32_t v)  { return v > 32767 ? 32767 : (v < -32768 ? -32768 : v); }
static inline int32_t sat_indice(int32_t i) { return i > 88 ? 88 : (i < 0 ? 0 : i); }

void ima_iniciar(ima_estado_t *st) { st->pred = 0; st->indice = 0; }

/* Paso comun: reconstruye con el codigo c y actualiza el estado (lo usan codificador y decodificador). */
static inline int16_t ima_reconstruir(ima_estado_t *st, uint8_t c)
{
    const int32_t D = IMA_TABLA_PASO[st->indice];
    int32_t d = D >> 3;                    /* 1/8 */
    if (c & 4) d += D;                     /* c2 */
    if (c & 2) d += D >> 1;                /* c1/2 */
    if (c & 1) d += D >> 2;                /* c0/4 */
    st->pred = sat16((c & 8) ? st->pred - d : st->pred + d);   /* c3 = 1: signo negativo */
    st->indice = sat_indice(st->indice + IMA_TABLA_AJUSTE[c & 15]);
    return (int16_t)st->pred;
}

uint8_t ima_codificar_muestra(ima_estado_t *st, int16_t x)
{
    const int32_t D = IMA_TABLA_PASO[st->indice];
    int32_t e = (int32_t)x - st->pred;     /* error de prediccion (predictor de primer orden, a = 1) */
    uint8_t c = 0;
    if (e < 0) { c = 8; e = -e; }
    /* Cuantizacion por aproximaciones sucesivas de |e| / D en 3 bits: umbrales D, D/2, D/4 (truncados
     * igual que en la reconstruccion para que el codigo elegido sea el de menor error). */
    if (e >= D)        { c |= 4; e -= D; }
    if (e >= (D >> 1)) { c |= 2; e -= D >> 1; }
    if (e >= (D >> 2)) { c |= 1; }
    ima_reconstruir(st, c);
    return c;
}

int16_t ima_decodificar_muestra(ima_estado_t *st, uint8_t codigo) { return ima_reconstruir(st, codigo & 15); }

size_t ima_codificar_bloque(ima_estado_t *st, const int16_t *x, size_t n, uint8_t *bloque)
{
    if (n < 1 || n > IMA_MUESTRAS_BLOQUE) return 0;
    st->pred = x[0];                                       /* la cabecera lleva x[0] exacta */
    bloque[0] = (uint8_t)(x[0] & 0xFF);
    bloque[1] = (uint8_t)(((uint16_t)x[0] >> 8) & 0xFF);
    bloque[2] = (uint8_t)st->indice;
    bloque[3] = 0;
    const int16_t relleno = x[n - 1];
    for (size_t k = 1; k < IMA_MUESTRAS_BLOQUE; k += 2) {
        const int16_t a = (k < n) ? x[k] : relleno;
        const int16_t b = (k + 1 < n) ? x[k + 1] : relleno;
        const uint8_t ca = ima_codificar_muestra(st, a);
        const uint8_t cb = ima_codificar_muestra(st, b);
        bloque[IMA_CABECERA_BLOQUE + (k - 1) / 2] = (uint8_t)(ca | (cb << 4));   /* nibble bajo primero */
    }
    return IMA_BLOQUE_BYTES;
}

size_t ima_decodificar_bloque(const uint8_t *bloque, size_t nbytes, int16_t *y)
{
    if (nbytes < IMA_CABECERA_BLOQUE + 1 || nbytes > IMA_BLOQUE_BYTES || bloque[2] > 88) return 0;
    ima_estado_t st;
    st.pred = (int16_t)(uint16_t)(bloque[0] | ((uint16_t)bloque[1] << 8));
    st.indice = bloque[2];
    size_t m = 0;
    y[m++] = (int16_t)st.pred;
    for (size_t j = IMA_CABECERA_BLOQUE; j < nbytes; j++) {
        y[m++] = ima_decodificar_muestra(&st, bloque[j] & 0x0F);
        y[m++] = ima_decodificar_muestra(&st, bloque[j] >> 4);
    }
    return m;
}

uint32_t mt417_adler32(const uint8_t *datos, size_t n, uint32_t previo)
{
    uint32_t a = previo & 0xFFFF, b = (previo >> 16) & 0xFFFF;
    for (size_t i = 0; i < n; i++) { a = (a + datos[i]) % 65521u; b = (b + a) % 65521u; }
    return (b << 16) | a;
}
