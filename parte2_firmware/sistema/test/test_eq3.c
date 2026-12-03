/*
 * MT417 Lab 3-4 - prueba en la PC de eq3.c con las funciones en C generico de esp-dsp
 * (dsps_biquad_f32_ansi, dsps_fir_f32_ansi). Escribe test/salida_test_eq3.txt, que
 * test/verificar_test_eq3.m compara contra MATLAB/Octave (mt417_rbj, mt417_ecualizador, filter).
 *
 * Compilar (desde parte2_firmware/sistema, con esp-dsp clonado en ../esp-dsp o donde indique ESPDSP):
 *   gcc -O2 -I main -I $ESPDSP/modules/common/include -I $ESPDSP/modules/iir/include \
 *       -I $ESPDSP/modules/fir/include test/test_eq3.c main/eq3.c \
 *       $ESPDSP/modules/iir/biquad/dsps_biquad_f32_ansi.c $ESPDSP/modules/fir/float/dsps_fir_f32_ansi.c \
 *       $ESPDSP/modules/fir/float/dsps_fir_init_f32.c -lm -o test_eq3
 */
#include <stdio.h>
#include <string.h>
#include <math.h>
#include "eq3.h"
#include "coef_p8.h"
#include "dsps_biquad.h"
#include "dsps_fir.h"

#define N 4096

static void imprimir(FILE *f, const char *nombre, const float *v, int n)
{
    fprintf(f, "%s", nombre);
    for (int i = 0; i < n; i++) fprintf(f, " %.9g", v[i]);
    fprintf(f, "\n");
}

int main(void)
{
    FILE *f = fopen("test/salida_test_eq3.txt", "w");
    if (!f) { perror("salida"); return 1; }
    const float fs = 44100.0f;
    float c[5];

    /* Biquads individuales del cookbook */
    bq_calcular(BQ_LPF, 4000, fs, 0.70710678f, 0, c);       imprimir(f, "lpf", c, 5);
    bq_calcular(BQ_HPF, 100, fs, 0.70710678f, 0, c);        imprimir(f, "hpf", c, 5);
    bq_calcular(BQ_NOTCH, 60, fs, 10, 0, c);                imprimir(f, "notch", c, 5);
    bq_calcular(BQ_BPF, 1000, fs, 2, 0, c);                 imprimir(f, "bpf", c, 5);
    bq_hpf1(20, fs, c);                                     imprimir(f, "hpf1", c, 5);
    int d = bq_calcular(BQ_HIGHSHELF, 8000, 16000, 0.70710678f, 12, c);
    fprintf(f, "desplazada16k %d\n", d);

    /* EQ [9 -6 6] y su ganancia maxima */
    eq_bank_t b;
    const float g[3] = { 9, -6, 6 };
    eq3_calcular(&b, g, fs);
    imprimir(f, "eq1", b.coef[0], 5); imprimir(f, "eq2", b.coef[1], 5); imprimir(f, "eq3", b.coef[2], 5);
    fprintf(f, "gmax_db %.6f\ngcomp %.9g\n", b.gmax_db, b.gcomp);
    const float g12[3] = { 12, 12, 12 };
    eq_bank_t b12; eq3_calcular(&b12, g12, fs);
    fprintf(f, "gmax12_db %.6f\n", b12.gmax_db);

    /* Ruido -> EQ con dsps_biquad_f32_ansi en bloques de 256, como en el firmware */
    static float x[N], y[N], t1[256], t2[256];
    ruido_t r; ruido_init(&r, 20261031u);
    ruido_generar(&r, x, N, 0.15f);
    memset(b.w, 0, sizeof(b.w));
    for (int i0 = 0; i0 < N; i0 += 256) {
        dsps_biquad_f32_ansi(x + i0, t1, 256, b.coef[0], b.w[0]);
        dsps_biquad_f32_ansi(t1, t2, 256, b.coef[1], b.w[1]);
        dsps_biquad_f32_ansi(t2, y + i0, 256, b.coef[2], b.w[2]);
    }
    imprimir(f, "x", x, N);
    imprimir(f, "y_eq", y, N);

    /* Biquad y FIR del P8(d) con esp-dsp */
    float w[2] = { 0, 0 };
    dsps_biquad_f32_ansi(x, y, N, (float *)p8_biquad_lp4k, w);
    imprimir(f, "y_bq", y, N);
    static float coef[P8_FIR_NCOEF], delay[P8_FIR_NCOEF + 4];
    memcpy(coef, p8_fir_lp4k, sizeof(coef));
    fir_f32_t fir;
    dsps_fir_init_f32(&fir, coef, delay, P8_FIR_NCOEF);
    for (int i0 = 0; i0 < N; i0 += 256) dsps_fir_f32_ansi(&fir, x + i0, y + i0, 256);
    imprimir(f, "y_fir", y, N);

    /* Limitador: senal que sube de 0.5 a 2.0 */
    static float z[N];
    for (int i = 0; i < N; i++) z[i] = (0.5f + 1.5f * i / N) * sinf(2 * 3.14159265f * 440 * i / fs);
    imprimir(f, "z", z, N);
    limitador_t l; limitador_init(&l, -1.0f, 0.05f, fs);
    limitador_procesar(&l, z, N);
    imprimir(f, "z_lim", z, N);
    fclose(f);
    printf("test_eq3: escrito test/salida_test_eq3.txt\n");
    return 0;
}
