/*
 * MT417 - Laboratorio 3-4 - Parte II - Problema 7 (reutilizado en el firmware sistema)
 * dsp_basico: bloques de procesamiento sin dependencias del ESP32
 * (se compilan igual en la PC para las pruebas de test/test_dsp_basico.c).
 *
 *   - Conversion de la palabra I2S del INMP441 (24 bits justificados a la
 *     izquierda en 32) a punto flotante.
 *   - Filtro paso-alto de primer orden (transformacion bilineal) para quitar
 *     la componente continua, P7(b).
 *   - Generador de tono senoidal por acumulador de fase.
 *   - Medidor de nivel: valor medio, RMS y pico en dBFS.
 *   - Conversion de punto flotante a PCM de 16 bits con saturacion.
 *
 * Convencion de nivel: 0 dBFS = amplitud 1.0 en punto flotante = escala
 * completa de la palabra de 32 bits (2^31). Un seno de amplitud 1.0 tiene
 * RMS de -3.01 dBFS.
 */
#ifndef DSP_BASICO_H
#define DSP_BASICO_H

#include <stdint.h>
#include <stddef.h>

#ifdef __cplusplus
extern "C" {
#endif

/* ---------- Conversion de la palabra del INMP441 ---------- */

/* Palabra I2S de 32 bits -> valor de 24 bits con signo (rango +-2^23). */
static inline int32_t inmp441_a_24bits(int32_t palabra32)
{
    return palabra32 >> 8;          /* desplazamiento aritmetico: conserva el signo */
}

/* Palabra I2S de 32 bits -> flotante en [-1, 1). */
static inline float inmp441_a_float(int32_t palabra32)
{
    return (float)inmp441_a_24bits(palabra32) * (1.0f / 8388608.0f);   /* 2^23 */
}

/* ---------- Paso-alto de primer orden ---------- */
/*
 * H(z) = g (1 - z^-1) / (1 - a z^-1),  con  K = tan(pi fc / fs),
 *        a = (1 - K) / (1 + K),  g = (1 + a) / 2  =>  |H| = 1 en fs/2 y
 *        |H| = 1/sqrt(2) (-3.01 dB) exactamente en fc (bilineal con predistorsion).
 * Ecuacion en diferencias: y[n] = g (x[n] - x[n-1]) + a y[n-1].
 */
typedef struct {
    float a, g;
    float x1, y1;
} hpf1_t;

void  hpf1_init(hpf1_t *f, float fc_hz, float fs_hz);
void  hpf1_reset(hpf1_t *f);
void  hpf1_procesar(hpf1_t *f, const float *x, float *y, size_t n);
/* |H(e^jw)| teorico en f_hz (para comparar con mediciones). */
float hpf1_magnitud(const hpf1_t *f, float f_hz, float fs_hz);

/* ---------- Generador de tono ---------- */
typedef struct {
    double fase;        /* en ciclos, [0, 1) ; double para no acumular error */
    double incremento;  /* f / fs */
    float  amplitud;    /* lineal, 1.0 = 0 dBFS de pico */
} tono_t;

void tono_init(tono_t *t, float f_hz, float fs_hz, float nivel_dbfs_pico);
void tono_generar(tono_t *t, float *y, size_t n);

/* ---------- Medidor de nivel ---------- */
typedef struct {
    double suma, suma2;
    float  pico;
    uint32_t n;
} medidor_t;

typedef struct {
    float media_dbfs;   /* |valor medio| en dBFS (componente continua) */
    float rms_dbfs;
    float pico_dbfs;
    uint32_t n;
} nivel_t;

void    medidor_reset(medidor_t *m);
void    medidor_acumular(medidor_t *m, const float *x, size_t n);
nivel_t medidor_leer(const medidor_t *m);
float   a_dbfs(float lineal);           /* 20 log10(|x|), con piso en -200 dB */

/* ---------- Salida PCM de 16 bits ---------- */
/* y = round(x * 32767) saturado a [-32768, 32767]; devuelve cuantas muestras saturaron. */
size_t float_a_pcm16(const float *x, int16_t *y, size_t n, float ganancia_lineal);

float db_a_lineal(float db);

#ifdef __cplusplus
}
#endif
#endif /* DSP_BASICO_H */
