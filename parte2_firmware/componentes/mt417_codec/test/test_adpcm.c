/*
 * MT417 - Laboratorio 3-4 - Problema 10: pruebas unitarias del componente mt417_codec en la PC.
 *   gcc -O2 -Wall -Wextra -I.. ../ima_adpcm.c ../wav_io.c test_adpcm.c -lm -o test_adpcm && ./test_adpcm
 * Debe terminar con "Todas las pruebas pasaron (0 fallos)".
 */
#include <stdio.h>
#include <string.h>
#include <math.h>
#include "ima_adpcm.h"
#include "wav_io.h"

#ifndef M_PI
#define M_PI 3.14159265358979323846
#endif

static int fallos = 0;
#define PRUEBA(cond, ...) do { if (cond) { printf("  ok    "); } else { printf("  FALLA "); fallos++; } printf(__VA_ARGS__); printf("\n"); } while (0)

static double snr_db(const int16_t *x, const int16_t *y, size_t n)
{
    double s = 0, e = 0;
    for (size_t i = 0; i < n; i++) { s += (double)x[i] * x[i]; e += ((double)x[i] - y[i]) * ((double)x[i] - y[i]); }
    return 10 * log10(s / (e > 0 ? e : 1e-30));
}

int main(void)
{
    printf("== Tablas y formato\n");
    PRUEBA(IMA_MUESTRAS_BLOQUE == 505, "muestras por bloque = %d (1 de cabecera + 2*252)", IMA_MUESTRAS_BLOQUE);
    int crece = 1;
    for (int i = 1; i < 89; i++) if (IMA_TABLA_PASO[i] <= IMA_TABLA_PASO[i-1]) crece = 0;
    PRUEBA(crece && IMA_TABLA_PASO[0] == 7 && IMA_TABLA_PASO[88] == 32767, "tabla de pasos creciente de 7 a 32767");
    double r = pow((double)IMA_TABLA_PASO[88] / IMA_TABLA_PASO[0], 1.0 / 88);
    PRUEBA(fabs(r - 1.1) < 0.005, "razon geometrica media entre pasos = %.4f (~1.1)", r);

    printf("== Bloque: el decodificador reproduce EXACTAMENTE la reconstruccion del codificador\n");
    enum { N = 20 * IMA_MUESTRAS_BLOQUE + 123 };
    static int16_t x[N], y[N], xr[N];
    for (int n = 0; n < N; n++) {                       /* barrido + ruido + escalon fuerte: ejercita saturacion */
        double t = n / 44100.0;
        double v = 12000 * sin(2 * M_PI * (200 + 4000 * t) * t) + 3000 * sin(0.37 * n * n);
        if (n > N / 2 && n < N / 2 + 300) v = 32767;
        x[n] = (int16_t)(v > 32767 ? 32767 : (v < -32768 ? -32768 : v));
    }
    ima_estado_t ce; ima_iniciar(&ce);
    uint8_t b[IMA_BLOQUE_BYTES]; int iguales = 1; size_t m = 0;
    for (size_t k = 0; k < N; k += IMA_MUESTRAS_BLOQUE) {
        size_t nb = N - k < IMA_MUESTRAS_BLOQUE ? N - k : IMA_MUESTRAS_BLOQUE;
        /* reconstruccion del codificador, muestra a muestra, con el mismo estado */
        ima_estado_t c2 = ce; c2.pred = x[k]; xr[k] = x[k];
        for (size_t j = 1; j < nb; j++) { ima_codificar_muestra(&c2, x[k + j]); xr[k + j] = (int16_t)c2.pred; }
        size_t nbytes = ima_codificar_bloque(&ce, x + k, nb, b);
        int16_t yb[IMA_MUESTRAS_BLOQUE];
        size_t ny = ima_decodificar_bloque(b, nbytes, yb);
        if (ny != IMA_MUESTRAS_BLOQUE) iguales = 0;
        for (size_t j = 0; j < nb; j++) { y[m++] = yb[j]; if (yb[j] != xr[k + j]) iguales = 0; }
    }
    PRUEBA(iguales, "decodificado == reconstruido en el codificador (%d muestras, ultimo bloque parcial)", N);
    double s = snr_db(x, y, N);
    PRUEBA(s > 12, "SNR del barrido + ruido + escalon = %.1f dB (senal de estres, con mucha alta frecuencia)", s);
    {   /* tono de 1 kHz a -6 dBFS: senal muy predecible, la SNR debe ser alta */
        static int16_t t1[44100], t2[44100]; ima_estado_t c; ima_iniciar(&c); uint8_t bb[IMA_BLOQUE_BYTES]; size_t q = 0;
        for (int n = 0; n < 44100; n++) t1[n] = (int16_t)lrint(16384 * sin(2 * M_PI * 1000 * n / 44100.0));
        for (size_t k = 0; k + IMA_MUESTRAS_BLOQUE <= 44100; k += IMA_MUESTRAS_BLOQUE) {
            ima_codificar_bloque(&c, t1 + k, IMA_MUESTRAS_BLOQUE, bb); q += ima_decodificar_bloque(bb, IMA_BLOQUE_BYTES, t2 + q);
        }
        double s1 = snr_db(t1, t2, q);
        PRUEBA(s1 > 30, "SNR de un tono de 1 kHz a -6 dBFS = %.1f dB", s1);
    }

    printf("== Cabecera de 512 bytes y escritor/lector\n");
    uint8_t h[WAV_CABECERA_BYTES]; wav_info_t I;
    wav_cabecera_ima(h, 44100, wav_ima_bytes(N), N);
    PRUEBA(wav_analizar_cabecera(h, sizeof h, &I) == 0 && I.offset_datos == 512 && I.formato == 0x11 &&
           I.block_align == 256 && I.muestras_bloque == 505 && I.muestras == N, "IMA: datos en 512, fact = %u", (unsigned)I.muestras);
    wav_cabecera_pcm16(h, 16000, 2 * 1000);
    PRUEBA(wav_analizar_cabecera(h, sizeof h, &I) == 0 && I.offset_datos == 512 && I.muestras == 1000 && I.fs == 16000,
           "PCM: datos en 512, 1000 muestras a 16 kHz");

    wav_escritor_t w;
    PRUEBA(wav_escritor_abrir(&w, "prueba_ima.wav", WAV_FORMATO_IMA, 44100, NULL) == 0, "abrir escritor IMA");
    for (size_t k = 0; k < N; k += 777) wav_escritor_muestras(&w, x + k, N - k < 777 ? N - k : 777);   /* trozos irregulares */
    PRUEBA(wav_escritor_cerrar(&w) == 0, "cerrar escritor IMA");
    FILE *f = fopen("prueba_ima.wav", "rb"); fseek(f, 0, SEEK_END); long tam = ftell(f); fclose(f);
    PRUEBA(tam == 512 + (long)wav_ima_bytes(N), "tamano del archivo = %ld = 512 + %u", tam, (unsigned)wav_ima_bytes(N));
    wav_lector_t rd; static int16_t z[N + 600];
    PRUEBA(wav_lector_abrir(&rd, "prueba_ima.wav") == 0, "abrir lector IMA");
    size_t nz = 0, k2;
    while ((k2 = wav_lector_muestras(&rd, z + nz, 300)) > 0) nz += k2;
    wav_lector_cerrar(&rd);
    PRUEBA(nz == N && memcmp(z, y, sizeof(int16_t) * N) == 0, "el lector devuelve %zu muestras identicas a las del bloque", nz);

    PRUEBA(wav_escritor_abrir(&w, "prueba_pcm.wav", WAV_FORMATO_PCM, 44100, NULL) == 0, "abrir escritor PCM");
    wav_escritor_muestras(&w, x, N);
    PRUEBA(wav_escritor_cerrar(&w) == 0, "cerrar escritor PCM");
    PRUEBA(wav_lector_abrir(&rd, "prueba_pcm.wav") == 0, "abrir lector PCM");
    nz = 0; while ((k2 = wav_lector_muestras(&rd, z + nz, 1000)) > 0) nz += k2;
    wav_lector_cerrar(&rd);
    PRUEBA(nz == N && memcmp(z, x, sizeof(int16_t) * N) == 0, "PCM: ida y vuelta exacta");

    const uint8_t abc[] = "Wikipedia";
    PRUEBA(mt417_adler32(abc, 9, 1) == 0x11E60398u, "Adler-32(\"Wikipedia\") = 11E60398");
    remove("prueba_ima.wav"); remove("prueba_pcm.wav");
    printf("%s (%d fallos)\n", fallos ? "HAY FALLOS" : "Todas las pruebas pasaron", fallos);
    return fallos != 0;
}
