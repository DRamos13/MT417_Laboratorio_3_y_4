/*
 * MT417 - Laboratorio 3-4 - Problema 13(b): pruebas del componente mt417_wavelet en la PC.
 *   gcc -O2 -Wall -Wextra -I.. ../dwt.c test_dwt.c -lm -o test_dwt && ./test_dwt
 * Debe terminar con "Todas las pruebas pasaron (0 fallos)". Imprime ademas el costo por trama (13(b)).
 */
#include <stdio.h>
#include <math.h>
#include <time.h>
#include "dwt.h"

static int fallos = 0;
#define PRUEBA(cond, ...) do { if (cond) { printf("  ok    "); } else { printf("  FALLA "); fallos++; } printf(__VA_ARGS__); printf("\n"); } while (0)
#define N 1024
#define J 5

static double maxdif(const float *a, const float *b, size_t n) { double m = 0; for (size_t i = 0; i < n; i++) { double d = fabs((double)a[i] - (double)b[i]); if (d > m) m = d; } return m; }

int main(void)
{
    static float x[N], c[N], c2[N], y[N], tmp[N];
    unsigned s = 12345u;
    for (int i = 0; i < N; i++) { s = s * 1103515245u + 12345u; x[i] = (float)((int)(s >> 16) % 2001 - 1000) / 1000.0f; }   /* ruido en [-1, 1] */

    /* Vector de referencia: rampa 0..15, un nivel. Valores en doble precision de mt417_dwt.m (MATLAB/Octave). */
    const float ref_db2[16] = { 0.8965754722f, 3.7250025969f, 6.5534297217f, 9.3818568464f, 12.2102839712f, 15.0387110959f,
                                17.8671382206f, 19.1798158175f, 5.6568542495f, 0, 0, 0, 0, 0, 0, 0 };
    float r[16]; for (int i = 0; i < 16; i++) r[i] = (float)i;
    dwt_directa(r, 16, 1, DWT_DB2, tmp);
    PRUEBA(maxdif(r, ref_db2, 16) < 2e-5, "db2, rampa 0..15: igual a MATLAB (max dif %.2e); detalle nulo salvo el borde periodico", maxdif(r, ref_db2, 16));
    for (int i = 0; i < 16; i++) r[i] = (float)i;
    dwt_directa(r, 16, 1, DWT_HAAR, tmp);
    PRUEBA(fabs((double)r[8] - 0.7071068) < 1e-6 && fabs((double)r[15] - 0.7071068) < 1e-6, "Haar, rampa: detalle constante 1/sqrt2 (un solo momento nulo)");

    for (int t = 0; t < 2; t++) {
        const dwt_tipo_t tipo = t ? DWT_DB2 : DWT_HAAR; const char *nom = t ? "db2 " : "Haar";
        for (int i = 0; i < N; i++) c[i] = x[i];
        dwt_directa(c, N, J, tipo, tmp);
        dwt_directa_conv(x, c2, N, J, tipo, tmp);
        PRUEBA(maxdif(c, c2, N) < 1e-5, "%s: lifting == convolucion (max dif %.2e)", nom, maxdif(c, c2, N));
        double ex = 0, ec = 0; for (int i = 0; i < N; i++) { ex += (double)x[i]*(double)x[i]; ec += (double)c[i]*(double)c[i]; }
        PRUEBA(fabs(ec/ex - 1) < 1e-5, "%s: Parseval, energia c / energia x = %.7f", nom, ec/ex);
        for (int i = 0; i < N; i++) y[i] = c[i];
        dwt_inversa(y, N, J, tipo, tmp);
        PRUEBA(maxdif(y, x, N) < 1e-5, "%s: reconstruccion perfecta por lifting, J = %d, N = %d (max error %.2e)", nom, J, N, maxdif(y, x, N));
        dwt_inversa_conv(c2, y, N, J, tipo, tmp);
        PRUEBA(maxdif(y, x, N) < 1e-5, "%s: reconstruccion perfecta por convolucion (max error %.2e)", nom, maxdif(y, x, N));
        /* costo en la PC (orientativo; el que vale es el del ESP32) */
        const int R = 20000; clock_t t0 = clock();
        for (int k = 0; k < R; k++) { dwt_directa(c, N, J, tipo, tmp); dwt_inversa(c, N, J, tipo, tmp); }
        double tl = (double)(clock() - t0) / CLOCKS_PER_SEC / R;
        t0 = clock();
        for (int k = 0; k < R; k++) { dwt_directa_conv(x, c2, N, J, tipo, tmp); dwt_inversa_conv(c2, y, N, J, tipo, tmp); }
        double tc = (double)(clock() - t0) / CLOCKS_PER_SEC / R;
        printf("        %s: flops por trama (directa) lifting %ld, convolucion %ld (x%.2f); PC: ida+vuelta %.1f us lifting, %.1f us conv\n",
               nom, dwt_flops(N, J, tipo, 0), dwt_flops(N, J, tipo, 1), (double)dwt_flops(N, J, tipo, 1) / (double)dwt_flops(N, J, tipo, 0), 1e6*tl, 1e6*tc);
    }
    size_t i0, L;
    dwt_rango(N, J, 0, &i0, &L); int okr = (i0 == 0 && L == 32);
    dwt_rango(N, J, 5, &i0, &L); okr = okr && (i0 == 32 && L == 32);
    dwt_rango(N, J, 1, &i0, &L); okr = okr && (i0 == 512 && L == 512);
    PRUEBA(okr, "rangos de los niveles: a5 [0,32), d5 [32,64), d1 [512,1024)");
    PRUEBA(dwt_directa(c, 1000, 5, DWT_DB2, tmp) == -1, "rechaza N = 1000 (no divisible por 32)");
    printf("%s (%d fallos)\n", fallos ? "HAY FALLOS" : "Todas las pruebas pasaron", fallos);
    return fallos != 0;
}
