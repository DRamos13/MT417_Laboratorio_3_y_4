/*
 * MT417 - Laboratorio 3-4 - Parte II - Problema 7
 * dsp_basico.c: ver dsp_basico.h
 */
#include "dsp_basico.h"
#include <math.h>

#ifndef M_PI
#define M_PI 3.14159265358979323846
#endif

/* ---------- Paso-alto de primer orden ---------- */

void hpf1_init(hpf1_t *f, float fc_hz, float fs_hz)
{
    double K = tan(M_PI * (double)fc_hz / (double)fs_hz);
    f->a = (float)((1.0 - K) / (1.0 + K));
    f->g = (float)((1.0 + (double)f->a) / 2.0);
    hpf1_reset(f);
}

void hpf1_reset(hpf1_t *f)
{
    f->x1 = 0.0f;
    f->y1 = 0.0f;
}

void hpf1_procesar(hpf1_t *f, const float *x, float *y, size_t n)
{
    float x1 = f->x1, y1 = f->y1;
    const float a = f->a, g = f->g;
    for (size_t i = 0; i < n; i++) {
        float xn = x[i];
        float yn = g * (xn - x1) + a * y1;
        x1 = xn;
        y1 = yn;
        y[i] = yn;
    }
    f->x1 = x1;
    f->y1 = y1;
}

float hpf1_magnitud(const hpf1_t *f, float f_hz, float fs_hz)
{
    double w = 2.0 * M_PI * (double)f_hz / (double)fs_hz;
    /* |1 - e^-jw| / |1 - a e^-jw| */
    double num = sqrt(2.0 - 2.0 * cos(w));
    double a = f->a;
    double den = sqrt(1.0 - 2.0 * a * cos(w) + a * a);
    return (float)(f->g * num / den);
}

/* ---------- Generador de tono ---------- */

void tono_init(tono_t *t, float f_hz, float fs_hz, float nivel_dbfs_pico)
{
    t->fase = 0.0;
    t->incremento = (double)f_hz / (double)fs_hz;
    t->amplitud = db_a_lineal(nivel_dbfs_pico);
}

void tono_generar(tono_t *t, float *y, size_t n)
{
    double fase = t->fase;
    const double inc = t->incremento;
    const float A = t->amplitud;
    for (size_t i = 0; i < n; i++) {
        y[i] = A * (float)sin(2.0 * M_PI * fase);
        fase += inc;
        if (fase >= 1.0) fase -= 1.0;
    }
    t->fase = fase;
}

/* ---------- Medidor de nivel ---------- */

void medidor_reset(medidor_t *m)
{
    m->suma = 0.0;
    m->suma2 = 0.0;
    m->pico = 0.0f;
    m->n = 0;
}

void medidor_acumular(medidor_t *m, const float *x, size_t n)
{
    double s = 0.0, s2 = 0.0;
    float p = m->pico;
    for (size_t i = 0; i < n; i++) {
        float v = x[i];
        s += v;
        s2 += (double)v * v;
        float av = fabsf(v);
        if (av > p) p = av;
    }
    m->suma += s;
    m->suma2 += s2;
    m->pico = p;
    m->n += (uint32_t)n;
}

float a_dbfs(float lineal)
{
    float v = fabsf(lineal);
    if (v < 1e-10f) return -200.0f;
    return 20.0f * log10f(v);
}

nivel_t medidor_leer(const medidor_t *m)
{
    nivel_t r;
    r.n = m->n;
    if (m->n == 0) {
        r.media_dbfs = r.rms_dbfs = r.pico_dbfs = -200.0f;
        return r;
    }
    double media = m->suma / m->n;
    double rms = sqrt(m->suma2 / m->n);
    r.media_dbfs = a_dbfs((float)media);
    r.rms_dbfs = a_dbfs((float)rms);
    r.pico_dbfs = a_dbfs(m->pico);
    return r;
}

/* ---------- Salida PCM ---------- */

float db_a_lineal(float db)
{
    return powf(10.0f, db / 20.0f);
}

size_t float_a_pcm16(const float *x, int16_t *y, size_t n, float ganancia_lineal)
{
    size_t sat = 0;
    for (size_t i = 0; i < n; i++) {
        float v = x[i] * ganancia_lineal * 32767.0f;
        if (v > 32767.0f) { v = 32767.0f; sat++; }
        else if (v < -32768.0f) { v = -32768.0f; sat++; }
        y[i] = (int16_t)lrintf(v);
    }
    return sat;
}
