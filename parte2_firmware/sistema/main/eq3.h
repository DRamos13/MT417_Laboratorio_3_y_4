/*
 * MT417 - Laboratorio 3-4 - Parte II - Problemas 8 y 9
 * eq3: coeficientes de biquads (Bristow-Johnson), ecualizador de tres bandas con dos bancos de
 * coeficientes, ganancia compensada, limitador y ruido de prueba. Sin dependencias del ESP32:
 * se compila igual en la PC (test/test_eq3.c) para comprobarlo contra MATLAB.
 *
 * Convencion de coeficientes: la de esp-dsp (dsps_biquad_f32), forma directa II,
 *   coef = {b0, b1, b2, a1, a2},  H(z) = (b0 + b1 z^-1 + b2 z^-2) / (1 + a1 z^-1 + a2 z^-2)
 *   d = x - a1 w0 - a2 w1;  y = b0 d + b1 w0 + b2 w1;  w1 = w0; w0 = d.
 * (Comprobado en esp-dsp/modules/iir/biquad/dsps_biquad_f32_ansi.c.)
 */
#ifndef EQ3_H
#define EQ3_H

#include <stddef.h>
#include <stdint.h>

#ifdef __cplusplus
extern "C" {
#endif

typedef enum {
    BQ_LPF = 0, BQ_HPF, BQ_BPF, BQ_NOTCH, BQ_PEAKING, BQ_LOWSHELF, BQ_HIGHSHELF
} bq_tipo_t;

/* Calcula un biquad del cookbook (calculo en double, resultado en float).
 * Si f0 >= 0.45 fs (por ejemplo el high-shelf de 8 kHz con fs = 16 kHz, donde w0 = pi y el filtro
 * degenera en H = 1), f0 se baja a 0.45 fs y la funcion devuelve 1; si no, devuelve 0. */
int   bq_calcular(bq_tipo_t tipo, float f0, float fs, float Q, float dB, float coef[5]);

/* Paso-alto de primer orden del P7(b) escrito como biquad (b2 = a2 = 0), para esp-dsp. */
void  bq_hpf1(float fc, float fs, float coef[5]);

/* |H(e^jw)| de una cascada de 'n' secciones en f [Hz]. */
float bq_magnitud(const float coef[][5], int n, float f, float fs);

/* ---------------- Ecualizador de tres bandas ----------------
 * Estructura del Codigo 2 del enunciado: la interfaz calcula en el banco inactivo y la tarea de
 * audio conmuta el indice al inicio del siguiente bloque (copiando los estados w para no hacer
 * clics). gcomp: ganancia compensada lineal = 1 / max|H| (si max|H| > 1), P9(c). */
typedef struct {
    float coef[3][5];
    float w[3][2];
    float g_db[3];
    float gcomp;
    float gmax_db;
    float fs;
} eq_bank_t;

#define EQ_F0_GRAVES   200.0f
#define EQ_F0_MEDIOS  1000.0f
#define EQ_F0_AGUDOS  8000.0f
#define EQ_Q           0.70710678f   /* = pendiente S = 1 en los shelving */
#define EQ_G_MIN     (-12.0f)
#define EQ_G_MAX      (12.0f)

/* Llena el banco con low-shelf 200 Hz, peaking 1 kHz y high-shelf 8 kHz para las ganancias g[]
 * (se recortan a [-12, 12] dB). No toca w. Devuelve 1 si alguna banda se tuvo que desplazar. */
int   eq3_calcular(eq_bank_t *b, const float g_db[3], float fs);

/* ---------------- Limitador de picos (P9(c)) ----------------
 * Ataque instantaneo y liberacion exponencial, igual que mt417_limitador.m. */
typedef struct {
    float umbral;     /* lineal */
    float rel;        /* coeficiente de liberacion por muestra */
    float g;          /* ganancia actual */
    uint32_t activaciones;
} limitador_t;

void  limitador_init(limitador_t *l, float umbral_dbfs, float t_rel_s, float fs);
void  limitador_procesar(limitador_t *l, float *x, size_t n);

/* ---------------- Ruido de prueba ----------------
 * xorshift32: uniforme en [-amp, amp). Determinista para una semilla dada. */
typedef struct { uint32_t s; } ruido_t;
void  ruido_init(ruido_t *r, uint32_t semilla);
void  ruido_generar(ruido_t *r, float *y, size_t n, float amp);

#ifdef __cplusplus
}
#endif
#endif /* EQ3_H */
