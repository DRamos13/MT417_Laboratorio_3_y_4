/*
 * MT417 - Laboratorio 3-4 - Problema 13(b): DWT por lifting. Ver dwt.h.
 */
#include "dwt.h"

#define R3      1.7320508075688772f      /* sqrt(3) */
#define RAIZ2   1.4142135623730951f
#define K_A     0.5176380902050415f      /* (sqrt3 - 1)/sqrt2 */
#define K_D     1.9318516525781366f      /* (sqrt3 + 1)/sqrt2 */
#define C1      0.4330127018922193f      /* sqrt3/4 */
#define C2     -0.0669872981077807f      /* (sqrt3 - 2)/4 */

static int valido(size_t n, int J) { return J >= 1 && J < 31 && n >= ((size_t)1 << J) && (n % ((size_t)1 << J)) == 0; }

/* Un nivel directo sobre x[0..m): al terminar, x[0..m/2) = a y x[m/2..m) = d. */
static void nivel_directo(float *x, size_t m, dwt_tipo_t tipo, float *t)
{
    const size_t h = m / 2;
    for (size_t k = 0; k < h; k++) { t[k] = x[2*k + 1]; x[k] = x[2*k]; }   /* separa: pares en x, impares en t */
    if (tipo == DWT_HAAR) {
        for (size_t k = 0; k < h; k++) {
            const float d = t[k] - x[k];
            const float s = x[k] + 0.5f * d;
            x[k] = RAIZ2 * s; t[k] = d / RAIZ2;
        }
    } else {
        for (size_t k = 0; k < h; k++) x[k] += R3 * t[k];                              /* s1 */
        const float s1_ult = x[h - 1];
        for (size_t k = h; k-- > 1; ) t[k] -= C1 * x[k] + C2 * x[k - 1];             /* d1 (usa solo s1) */
        t[0] -= C1 * x[0] + C2 * s1_ult;
        for (size_t k = 0; k + 1 < h; k++) x[k] -= t[k + 1];                          /* s2 */
        x[h - 1] -= t[0];
        for (size_t k = 0; k < h; k++) { x[k] *= K_A; t[k] *= K_D; }
    }
    for (size_t k = 0; k < h; k++) x[h + k] = t[k];
}

static void nivel_inverso(float *x, size_t m, dwt_tipo_t tipo, float *t)
{
    const size_t h = m / 2;
    for (size_t k = 0; k < h; k++) t[k] = x[h + k];                                   /* d en t, a en x[0..h) */
    if (tipo == DWT_HAAR) {
        for (size_t k = 0; k < h; k++) {
            const float s = x[k] / RAIZ2, d = t[k] * RAIZ2;
            const float e = s - 0.5f * d;
            x[k] = e; t[k] = d + e;                                                    /* e en x, o en t */
        }
    } else {
        for (size_t k = 0; k < h; k++) { x[k] /= K_A; t[k] /= K_D; }                  /* s2, d1 */
        for (size_t k = 0; k + 1 < h; k++) x[k] += t[k + 1];                          /* s1 */
        x[h - 1] += t[0];
        for (size_t k = 1; k < h; k++) t[k] += C1 * x[k] + C2 * x[k - 1];             /* o */
        t[0] += C1 * x[0] + C2 * x[h - 1];
        for (size_t k = 0; k < h; k++) x[k] -= R3 * t[k];                             /* e */
    }
    for (size_t k = h; k-- > 0; ) { x[2*k] = x[k]; }                                   /* intercala (hacia atras) */
    for (size_t k = 0; k < h; k++) x[2*k + 1] = t[k];
}

int dwt_directa(float *x, size_t n, int J, dwt_tipo_t tipo, float *tmp)
{
    if (!valido(n, J)) return -1;
    for (int j = 0; j < J; j++) nivel_directo(x, n >> j, tipo, tmp);
    return 0;
}

int dwt_inversa(float *c, size_t n, int J, dwt_tipo_t tipo, float *tmp)
{
    if (!valido(n, J)) return -1;
    for (int j = J - 1; j >= 0; j--) nivel_inverso(c, n >> j, tipo, tmp);
    return 0;
}

/* ------------------------------ por convolucion ------------------------------ */
static const float H_HAAR[2] = { 0.70710678118654752f, 0.70710678118654752f };
static const float G_HAAR[2] = { -0.70710678118654752f, 0.70710678118654752f };
static const float H_DB2[4]  = { 0.48296291314453414f, 0.83651630373780790f, 0.22414386804201339f, -0.12940952255126037f };
static const float G_DB2[4]  = { 0.12940952255126037f, 0.22414386804201339f, -0.83651630373780790f, 0.48296291314453414f };

static void filtros(dwt_tipo_t tipo, const float **h, const float **g, int *L, int *og)
{
    if (tipo == DWT_HAAR) { *h = H_HAAR; *g = G_HAAR; *L = 2; *og = 0; }
    else                  { *h = H_DB2;  *g = G_DB2;  *L = 4; *og = -2; }
}

int dwt_directa_conv(const float *x, float *c, size_t n, int J, dwt_tipo_t tipo, float *tmp)
{
    if (!valido(n, J)) return -1;
    const float *h, *g; int L, og; filtros(tipo, &h, &g, &L, &og);
    for (size_t i = 0; i < n; i++) tmp[i] = x[i];
    for (int j = 0; j < J; j++) {
        const size_t m = n >> j, hm = m / 2;
        for (size_t k = 0; k < hm; k++) {
            float a = 0, d = 0;
            for (int q = 0; q < L; q++) {
                a += h[q] * tmp[(2*k + (size_t)q) % m];
                d += g[q] * tmp[(2*k + m + (size_t)(og + q)) % m];
            }
            c[k] = a; c[hm + k] = d;
        }
        for (size_t k = 0; k < hm; k++) tmp[k] = c[k];          /* la aproximacion sigue al nivel siguiente */
    }
    return 0;
}

int dwt_inversa_conv(const float *c, float *x, size_t n, int J, dwt_tipo_t tipo, float *tmp)
{
    if (!valido(n, J)) return -1;
    const float *h, *g; int L, og; filtros(tipo, &h, &g, &L, &og);
    for (size_t i = 0; i < n; i++) x[i] = c[i];
    for (int j = J - 1; j >= 0; j--) {
        const size_t m = n >> j, hm = m / 2;
        for (size_t i = 0; i < m; i++) tmp[i] = 0;
        for (size_t k = 0; k < hm; k++)                         /* traspuesta del analisis */
            for (int q = 0; q < L; q++) {
                tmp[(2*k + (size_t)q) % m] += h[q] * x[k];
                tmp[(2*k + m + (size_t)(og + q)) % m] += g[q] * x[hm + k];
            }
        for (size_t i = 0; i < m; i++) x[i] = tmp[i];
    }
    return 0;
}

void dwt_rango(size_t n, int J, int nivel, size_t *inicio, size_t *largo)
{
    if (nivel <= 0) { *inicio = 0; *largo = n >> J; return; }
    *largo = n >> nivel; *inicio = *largo;                      /* d_j empieza en n/2^j y mide n/2^j */
}

long dwt_flops(size_t n, int J, dwt_tipo_t tipo, int por_convolucion)
{
    /* por cada par de muestras de entrada, en cada nivel */
    long por_par;
    if (por_convolucion) por_par = (tipo == DWT_HAAR) ? (2*2 + 2*1) : (2*4 + 2*3);   /* L mult + (L-1) sumas, 2 filtros */
    else                 por_par = (tipo == DWT_HAAR) ? (1 + 2 + 2) : (2 + 4 + 1 + 2); /* lifting y escalado */
    long total = 0;
    for (int j = 0; j < J; j++) total += por_par * (long)((n >> j) / 2);
    return total;
}
