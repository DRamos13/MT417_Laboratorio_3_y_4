/*
 * MT417 - firmware "sistema": tarea de E/S (nucleo 0) para P10 y P11.
 *
 *   Reproducir:  microSD -> [WAV PCM | IMA ADPCM | MP3 Helix] -> mono int16 -> anillo_rep -> tarea de audio
 *                (filtro -> EQ -> limitador -> I2S1). La mezcla a mono va ANTES del procesamiento (11(b)).
 *   Grabar:      tarea de audio -> anillo_grab -> [WAV PCM | IMA ADPCM] -> microSD (latencia medida, 10(a))
 *   RAM (10(e)): tarea de audio -> anillo_grab -> bloques ADPCM (o PCM) en RAM -> anillo_rep -> filtro, EQ
 *
 * Una sola tarea hace todo eso, un trabajo por vez (lo que pide la UI llega por una cola).
 */
#ifndef MT417_REPRODUCTOR_H
#define MT417_REPRODUCTOR_H

#include <stdint.h>
#include <stdbool.h>
#include <stddef.h>
#include "config_sistema.h"
#include "wav_io.h"
#include "freertos/FreeRTOS.h"
#include "freertos/task.h"

typedef enum { REP_INACTIVO = 0, REP_PREPARANDO, REP_SONANDO } rep_estado_t;
typedef enum { GRAB_WAV = 0, GRAB_ADPCM } grab_formato_t;
typedef enum { GRAB_MIC = 0, GRAB_SALIDA } grab_fuente_t;   /* microfono tras el HPF, o la salida procesada */

typedef struct {
    volatile rep_estado_t estado;
    volatile bool     fin_archivo;     /* el decodificador ya entrego todo */
    volatile uint32_t fin_secuencia;   /* +1 cada vez que termina una reproduccion */
    char     nombre[SD_NOMBRE_MAX];
    char     tipo[24];                 /* "WAV PCM 16", "WAV IMA ADPCM", "MP3", "RAM ..." */
    uint32_t fs, canales, kbps;
    /* tarea de audio */
    volatile uint32_t subdesbordes;    /* bloques I2S en los que faltaron muestras */
    volatile uint32_t faltantes;       /* muestras que faltaron (se envio silencio) */
    volatile uint32_t sonadas;
    /* tarea de E/S */
    uint32_t tramas, errores;
    uint32_t muestras_trama;           /* 1152 (MP3, o fragmento WAV/ADPCM) */
    uint64_t t_dec_us, t_lec_us;       /* acumulados: decodificacion y lectura de la microSD */
    uint32_t t_dec_max_us, t_lec_max_us, t_trama_max_us;
} rep_info_t;

typedef struct {
    volatile bool     activa;          /* la tarea de audio manda muestras al anillo */
    volatile grab_fuente_t fuente;
    volatile uint32_t enviadas, perdidas;   /* muestras; perdidas = el anillo estaba lleno */
    uint32_t max_ocupado;              /* bytes */
} grab_info_t;

extern rep_info_t  g_rep;
extern grab_info_t g_grab;

void rep_iniciar(void);                /* crea los anillos, la cola y la tarea (despues de s_cap_buf) */
TaskHandle_t rep_tarea(void);

/* Desde la UI (no bloquean: encargan el trabajo a la tarea de E/S). 0 = aceptado. */
int  rep_reproducir(const char *ruta);
int  rep_ram(void);
int  grab_archivo(float segundos, grab_formato_t f, grab_fuente_t fu, const char *ruta);
int  grab_ram(float segundos, grab_formato_t f, grab_fuente_t fu);
void rep_parar(void);                  /* detiene la reproduccion o la grabacion en curso */
bool es_ocupado(void);                 /* hay un trabajo en curso */
bool grab_usa_cap(void);               /* el anillo de grabacion esta usando s_cap_buf */
void ram_liberar(void);
void ram_info(void);
void rep_imprimir_estado(void);

/* Desde la tarea de audio (nucleo 1): nunca bloquean. */
size_t rep_leer(int16_t *y, size_t n);           /* devuelve las muestras copiadas (el resto: silencio) */
void   grab_escribir(const int16_t *x, size_t n);

#endif
