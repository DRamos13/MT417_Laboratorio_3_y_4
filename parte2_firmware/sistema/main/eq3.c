/*
 * MT417 - Laboratorio 3-4 - Parte II - Problemas 8 y 9: ver eq3.h
 */
#include <math.h>
#include <string.h>
#include "eq3.h"

#ifndef M_PI
#define M_PI 3.14159265358979323846
#endif

int bq_calcular(bq_tipo_t tipo, float f0, float fs, float Q, float dB, float coef[5])
{
    int desplazada = 0;
    double fz = f0;
    if (fz >= 0.45 * fs) { fz = 0.45 * fs; desplazada = 1; }
    if (fz < 1.0) fz = 1.0;
    const double A  = pow(10.0, dB / 40.0);
    const double w0 = 2.0 * M_PI * fz / fs;
    const double cs = cos(w0), sn = sin(w0);
    const double al = sn / (2.0 * Q);
    double b0, b1, b2, a0, a1, a2, sq;
    switch (tipo) {
    case BQ_LPF:
        b0 = (1 - cs) / 2; b1 = 1 - cs; b2 = (1 - cs) / 2; a0 = 1 + al; a1 = -2 * cs; a2 = 1 - al; break;
    case BQ_HPF:
        b0 = (1 + cs) / 2; b1 = -(1 + cs); b2 = (1 + cs) / 2; a0 = 1 + al; a1 = -2 * cs; a2 = 1 - al; break;
    case BQ_BPF:
        b0 = al; b1 = 0; b2 = -al; a0 = 1 + al; a1 = -2 * cs; a2 = 1 - al; break;
    case BQ_NOTCH:
        b0 = 1; b1 = -2 * cs; b2 = 1; a0 = 1 + al; a1 = -2 * cs; a2 = 1 - al; break;
    case BQ_PEAKING:
        b0 = 1 + al * A; b1 = -2 * cs; b2 = 1 - al * A; a0 = 1 + al / A; a1 = -2 * cs; a2 = 1 - al / A; break;
    case BQ_LOWSHELF:
        sq = 2 * sqrt(A) * al;
        b0 = A * ((A + 1) - (A - 1) * cs + sq);
        b1 = 2 * A * ((A - 1) - (A + 1) * cs);
        b2 = A * ((A + 1) - (A - 1) * cs - sq);
        a0 = (A + 1) + (A - 1) * cs + sq;
        a1 = -2 * ((A - 1) + (A + 1) * cs);
        a2 = (A + 1) + (A - 1) * cs - sq;
        break;
    case BQ_HIGHSHELF:
    default:
        sq = 2 * sqrt(A) * al;
        b0 = A * ((A + 1) + (A - 1) * cs + sq);
        b1 = -2 * A * ((A - 1) + (A + 1) * cs);
        b2 = A * ((A + 1) + (A - 1) * cs - sq);
        a0 = (A + 1) - (A - 1) * cs + sq;
        a1 = 2 * ((A - 1) - (A + 1) * cs);
        a2 = (A + 1) - (A - 1) * cs - sq;
        break;
    }
    coef[0] = (float)(b0 / a0);
    coef[1] = (float)(b1 / a0);
    coef[2] = (float)(b2 / a0);
    coef[3] = (float)(a1 / a0);
    coef[4] = (float)(a2 / a0);
    return desplazada;
}

void bq_hpf1(float fc, float fs, float coef[5])
{
    /* Igual que hpf1_init (dsp_basico.c): K = tan(pi fc/fs), a = (1-K)/(1+K), g = (1+a)/2,
     * H(z) = g (1 - z^-1) / (1 - a z^-1). En la convencion de esp-dsp a1 = -a. */
    const double K = tan(M_PI * fc / fs);
    const double a = (1.0 - K) / (1.0 + K);
    const double g = (1.0 + a) / 2.0;
    coef[0] = (float)g; coef[1] = (float)(-g); coef[2] = 0.0f;
    coef[3] = (float)(-a); coef[4] = 0.0f;
}

float bq_magnitud(const float coef[][5], int n, float f, float fs)
{
    const double w = 2.0 * M_PI * f / fs;
    const double c1 = cos(w), s1 = sin(w), c2 = cos(2 * w), s2 = sin(2 * w);
    double m = 1.0;
    for (int k = 0; k < n; k++) {
        const float *c = coef[k];
        /* B(e^jw) = b0 + b1 e^-jw + b2 e^-2jw */
        double br = c[0] + c[1] * c1 + c[2] * c2, bi = -(c[1] * s1 + c[2] * s2);
        double ar = 1.0 + c[3] * c1 + c[4] * c2,  ai = -(c[3] * s1 + c[4] * s2);
        m *= sqrt((br * br + bi * bi) / (ar * ar + ai * ai));
    }
    return (float)m;
}

int eq3_calcular(eq_bank_t *b, const float g_db[3], float fs)
{
    static const bq_tipo_t tipos[3] = { BQ_LOWSHELF, BQ_PEAKING, BQ_HIGHSHELF };
    static const float f0[3] = { EQ_F0_GRAVES, EQ_F0_MEDIOS, EQ_F0_AGUDOS };
    int desplazada = 0;
    for (int k = 0; k < 3; k++) {
        float g = g_db[k];
        if (g < EQ_G_MIN) g = EQ_G_MIN;
        if (g > EQ_G_MAX) g = EQ_G_MAX;
        b->g_db[k] = g;
        desplazada |= bq_calcular(tipos[k], f0[k], fs, EQ_Q, g, b->coef[k]);
    }
    /* Ganancia maxima sobre 96 frecuencias logaritmicas entre 20 Hz y 0.49 fs (P9(c)). */
    float mx = 0.0f;
    const double f1 = 20.0, f2 = 0.49 * fs;
    for (int i = 0; i < 96; i++) {
        float f = (float)(f1 * pow(f2 / f1, i / 95.0));
        float m = bq_magnitud((const float (*)[5])b->coef, 3, f, fs);
        if (m > mx) mx = m;
    }
    b->gmax_db = 20.0f * log10f(mx);
    b->gcomp = (mx > 1.0f) ? 1.0f / mx : 1.0f;
    b->fs = fs;
    return desplazada;
}

void limitador_init(limitador_t *l, float umbral_dbfs, float t_rel_s, float fs)
{
    l->umbral = powf(10.0f, umbral_dbfs / 20.0f);
    l->rel = expf(-1.0f / (t_rel_s * fs));
    l->g = 1.0f;
    l->activaciones = 0;
}

void limitador_procesar(limitador_t *l, float *x, size_t n)
{
    float g = l->g;
    for (size_t i = 0; i < n; i++) {
        float a = fabsf(x[i]);
        float gn = 1.0f;
        if (a > l->umbral) { gn = l->umbral / a; l->activaciones++; }
        if (gn < g) g = gn; else g = gn + (g - gn) * l->rel;
        x[i] *= g;
    }
    l->g = g;
}

void ruido_init(ruido_t *r, uint32_t semilla)
{
    r->s = semilla ? semilla : 0x12345678u;
}

void ruido_generar(ruido_t *r, float *y, size_t n, float amp)
{
    uint32_t s = r->s;
    for (size_t i = 0; i < n; i++) {
        s ^= s << 13; s ^= s >> 17; s ^= s << 5;
        y[i] = amp * ((float)(int32_t)s * (1.0f / 2147483648.0f));
    }
    r->s = s;
}
