/*
 * MT417 - Laboratorio 3-4 - Problema 10: programa de PC para el componente mt417_codec.
 *
 *   adpcm_pc cod  entrada.wav  salida_ima.wav   PCM 16 bits (mono o estereo) -> IMA ADPCM mono
 *   adpcm_pc dec  entrada.wav  salida_pcm.wav   IMA ADPCM (o PCM) -> PCM 16 bits mono
 *   adpcm_pc info archivo.wav                   cabecera, Adler-32 de los datos y del audio decodificado
 *
 * Usa exactamente el mismo codigo que el ESP32 (ima_adpcm.c, wav_io.c): lo que se prueba aqui es lo que
 * corre en la placa. Compilar (Linux, MSYS2 o el gcc de cualquier PC):
 *   gcc -O2 -Wall -Wextra -I.. ../ima_adpcm.c ../wav_io.c adpcm_pc.c -o adpcm_pc
 */
#include <stdio.h>
#include <string.h>
#include <time.h>
#include "ima_adpcm.h"
#include "wav_io.h"

static uint32_t reloj_us(void)
{
    struct timespec t; clock_gettime(CLOCK_MONOTONIC, &t);
    return (uint32_t)((uint64_t)t.tv_sec * 1000000u + (uint64_t)t.tv_nsec / 1000u);
}

static int convertir(const char *ent, const char *sal, uint16_t formato)
{
    wav_lector_t r; wav_escritor_t w; int16_t y[1024];
    int e = wav_lector_abrir(&r, ent);
    if (e) { fprintf(stderr, "No se pudo leer %s (codigo %d)\n", ent, e); return 1; }
    e = wav_escritor_abrir(&w, sal, formato, r.info.fs, reloj_us);
    if (e) { fprintf(stderr, "No se pudo crear %s (codigo %d)\n", sal, e); wav_lector_cerrar(&r); return 1; }
    const clock_t c0 = clock();
    size_t n;
    while ((n = wav_lector_muestras(&r, y, 1024)) > 0)
        if (wav_escritor_muestras(&w, y, n)) break;
    const double cpu = (double)(clock() - c0) / CLOCKS_PER_SEC;
    const uint32_t muestras = w.muestras;
    e = wav_escritor_cerrar(&w); wav_lector_cerrar(&r);
    if (e) { fprintf(stderr, "Error al escribir %s (codigo %d)\n", sal, e); return 1; }
    printf("%s -> %s: %u muestras a %u Hz, %u bytes de audio, %.1f ns/muestra en la PC\n", ent, sal,
           (unsigned)muestras, (unsigned)r.info.fs, (unsigned)w.bytes_datos, 1e9 * cpu / (muestras ? muestras : 1));
    printf("  escrituras de %u bytes: %u, peor %u us, media %.1f us\n", WAV_BUFFER_BYTES, (unsigned)w.lat.escrituras,
           (unsigned)w.lat.peor_us, w.lat.escrituras ? (double)w.lat.total_us / w.lat.escrituras : 0.0);
    return 0;
}

static int info(const char *ruta)
{
    wav_lector_t r;
    int e = wav_lector_abrir(&r, ruta);
    if (e) { fprintf(stderr, "No se pudo leer %s (codigo %d)\n", ruta, e); return 1; }
    const wav_info_t *I = &r.info;
    printf("archivo        %s\n", ruta);
    printf("formato        0x%04X (%s), %u canal(es), %u Hz, %u bits, nBlockAlign %u, muestras/bloque %u\n",
           I->formato, I->formato == WAV_FORMATO_IMA ? "IMA ADPCM" : "PCM", I->canales, (unsigned)I->fs, I->bits,
           I->block_align, I->muestras_bloque);
    printf("datos          desde el byte %u, %u bytes, %u muestras (%.3f s)\n", (unsigned)I->offset_datos,
           (unsigned)I->bytes_datos, (unsigned)I->muestras, (double)I->muestras / I->fs);
    /* Adler-32 de los bytes de audio tal como estan en el archivo */
    uint8_t b[4096]; uint32_t a = 1, faltan = I->bytes_datos; size_t n;
    while (faltan > 0 && (n = fread(b, 1, faltan < sizeof b ? faltan : sizeof b, r.f)) > 0) { a = mt417_adler32(b, n, a); faltan -= (uint32_t)n; }
    printf("adler32_datos  %08X\n", (unsigned)a);
    wav_lector_cerrar(&r);
    /* Adler-32 del audio decodificado (int16 little endian) */
    wav_lector_abrir(&r, ruta);
    int16_t y[1024]; uint32_t ad = 1, tot = 0;
    while ((n = wav_lector_muestras(&r, y, 1024)) > 0) {
        for (size_t i = 0; i < n; i++) { b[2*i] = (uint8_t)y[i]; b[2*i+1] = (uint8_t)((uint16_t)y[i] >> 8); }
        ad = mt417_adler32(b, 2 * n, ad); tot += (uint32_t)n;
    }
    printf("adler32_pcm    %08X  (%u muestras decodificadas)\n", (unsigned)ad, (unsigned)tot);
    wav_lector_cerrar(&r);
    return 0;
}

int main(int argc, char **argv)
{
    if (argc == 4 && strcmp(argv[1], "cod") == 0) return convertir(argv[2], argv[3], WAV_FORMATO_IMA);
    if (argc == 4 && strcmp(argv[1], "dec") == 0) return convertir(argv[2], argv[3], WAV_FORMATO_PCM);
    if (argc == 3 && strcmp(argv[1], "info") == 0) return info(argv[2]);
    fprintf(stderr, "Uso: adpcm_pc cod|dec entrada.wav salida.wav   |   adpcm_pc info archivo.wav\n");
    return 2;
}
