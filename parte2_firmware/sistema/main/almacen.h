/*
 * MT417 - firmware "sistema": microSD (P10 y P11). SPI + FATFS montada en SD_PUNTO ("/sd").
 */
#ifndef MT417_ALMACEN_H
#define MT417_ALMACEN_H

#include <stddef.h>
#include <stdint.h>
#include <stdbool.h>
#include "config_sistema.h"

typedef enum { ARCH_WAV = 0, ARCH_MP3 } arch_tipo_t;

typedef struct {
    char        nombre[SD_NOMBRE_MAX];
    uint32_t    bytes;
    arch_tipo_t tipo;
} arch_t;

int  sd_montar(void);                  /* 0 = montada (tambien si ya lo estaba) */
void sd_desmontar(void);
bool sd_montada(void);
void sd_info(void);                    /* tarjeta, capacidad, espacio libre */
int  sd_escanear(bool imprimir);       /* lista los .WAV y .MP3 de la raiz; devuelve cuantos hay */
int  sd_cantidad(void);
const arch_t *sd_archivo(int i);       /* 0..cantidad-1, o NULL */
/* Ruta de un archivo por numero de la lista ("3") o por nombre ("TEMA1.MP3"); 0 = encontrado. */
int  sd_ruta(const char *arg, char *ruta, size_t n);
/* Primer nombre libre: prefijo de 4 letras + 4 cifras + ".WAV" (8.3, sirve con o sin LFN). */
int  sd_nombre_nuevo(const char *prefijo, char *ruta, size_t n);

#endif
