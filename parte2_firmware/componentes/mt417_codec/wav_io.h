/*
 * MT417 - Laboratorio 3-4 - Problema 10(a): escritura y lectura de WAV PCM de 16 bits e IMA ADPCM.
 *
 * Portable: usa solo <stdio.h> (FILE*). En el ESP32 la microSD se monta con esp_vfs_fat_sdspi_mount y
 * fopen/fwrite/fseek funcionan igual que en la PC, asi que el mismo codigo se prueba en la PC.
 *
 * Decisiones de diseno (10(a)):
 *  - La cabecera ocupa EXACTAMENTE 512 bytes: RIFF + fmt (+ fact en ADPCM) + un chunk JUNK de relleno + la
 *    cabecera del chunk data. Asi los datos empiezan en el byte 512 y cada escritura de WAV_BUFFER_BYTES
 *    (multiplo de 512) cae alineada con los sectores de la tarjeta: FATFS escribe sectores completos sin
 *    leer-modificar-escribir. Los reproductores ignoran JUNK (es un chunk estandar de RIFF).
 *  - Al abrir se escribe la cabecera con tamanos 0; al cerrar se completa el ultimo buffer, se vuelve al
 *    inicio (fseek) y se reescribe con los tamanos reales (RIFF, data y, en ADPCM, fact).
 *  - Latencia (10(a)): si se da una funcion reloj_us, cada fwrite se cronometra y se guardan el peor caso,
 *    la media y un histograma; con el peor caso se dimensiona la memoria circular de entrada.
 */
#ifndef MT417_WAV_IO_H
#define MT417_WAV_IO_H

#include <stdint.h>
#include <stddef.h>
#include <stdio.h>
#include "ima_adpcm.h"

#ifdef __cplusplus
extern "C" {
#endif

#define WAV_CABECERA_BYTES  512u
#define WAV_SECTOR_BYTES    512u
#ifndef WAV_BUFFER_BYTES
#define WAV_BUFFER_BYTES    4096u      /* 8 sectores por fwrite; multiplo de 512 y de 256 (bloque ADPCM) */
#endif
#define WAV_FORMATO_PCM     0x0001u
#define WAV_FORMATO_IMA     0x0011u
#define WAV_HIST_N          12          /* histograma de latencias: [0,0.5) [0.5,1) [1,2) ... [512,inf) ms */

typedef struct {
    uint16_t formato;          /* 0x0001 PCM o 0x0011 IMA ADPCM */
    uint16_t canales;
    uint32_t fs;
    uint16_t bits;             /* 16 (PCM) o 4 (IMA) */
    uint16_t block_align;      /* 2*canales (PCM) o 256 (IMA) */
    uint16_t muestras_bloque;  /* IMA: wSamplesPerBlock (505); PCM: 1 */
    uint32_t muestras;         /* muestras por canal: fact (IMA) o bytes_datos / block_align (PCM) */
    uint32_t offset_datos;     /* posicion del primer byte de audio */
    uint32_t bytes_datos;
} wav_info_t;

typedef struct {
    uint32_t escrituras;
    uint32_t peor_us;
    uint64_t total_us;
    uint32_t hist[WAV_HIST_N];
} wav_latencia_t;

typedef struct {
    FILE    *f;
    uint16_t formato;
    uint32_t fs;
    uint32_t muestras;                 /* muestras recibidas */
    uint32_t bytes_datos;              /* bytes de audio ya pasados al buffer */
    uint8_t  buf[WAV_BUFFER_BYTES];
    size_t   nbuf;
    int16_t  pend[IMA_MUESTRAS_BLOQUE];/* IMA: muestras que esperan completar un bloque */
    size_t   npend;
    ima_estado_t ima;
    uint32_t (*reloj_us)(void);        /* opcional: para medir la latencia de cada fwrite */
    wav_latencia_t lat;
    int      error;
} wav_escritor_t;

typedef struct {
    FILE    *f;
    wav_info_t info;
    uint32_t restantes;                /* muestras por canal que faltan entregar */
    uint8_t  bloque[IMA_BLOQUE_BYTES];
    int16_t  dec[IMA_MUESTRAS_BLOQUE];
    size_t   ndec, idec;
} wav_lector_t;

/* Cabeceras de 512 bytes (los tamanos se pueden dar en 0 y completar al cerrar). */
void wav_cabecera_pcm16(uint8_t h[WAV_CABECERA_BYTES], uint32_t fs, uint32_t bytes_datos);
void wav_cabecera_ima(uint8_t h[WAV_CABECERA_BYTES], uint32_t fs, uint32_t bytes_datos, uint32_t muestras);
/* Analiza una cabecera RIFF/WAVE cualquiera (no solo la nuestra) ya cargada en memoria.
 * 0 = bien; -1 no es RIFF/WAVE; -2 falta el chunk fmt o data dentro de n bytes; -3 formato no soportado. */
int  wav_analizar_cabecera(const uint8_t *buf, size_t n, wav_info_t *info);
/* Bytes que ocupan "muestras" en IMA mono con bloques de 256 (siempre bloques completos). */
uint32_t wav_ima_bytes(uint32_t muestras);

/* Escritor: formato = WAV_FORMATO_PCM o WAV_FORMATO_IMA (mono). Devuelven 0 si todo fue bien. */
int  wav_escritor_abrir(wav_escritor_t *w, const char *ruta, uint16_t formato, uint32_t fs, uint32_t (*reloj_us)(void));
int  wav_escritor_muestras(wav_escritor_t *w, const int16_t *x, size_t n);
int  wav_escritor_cerrar(wav_escritor_t *w);

/* Lector: PCM 16 bits (mono o estereo, el estereo se mezcla a mono (L+R)/2) o IMA mono. */
int    wav_lector_abrir(wav_lector_t *r, const char *ruta);
size_t wav_lector_muestras(wav_lector_t *r, int16_t *y, size_t nmax);   /* devuelve 0 al terminar */
void   wav_lector_cerrar(wav_lector_t *r);

#ifdef __cplusplus
}
#endif
#endif
