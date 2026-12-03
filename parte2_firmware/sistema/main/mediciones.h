/*
 * MT417 - firmware "sistema": mediciones de P10(d), P11(e), P12(b,c) y P13(b,c).
 */
#ifndef MT417_MEDICIONES_H
#define MT417_MEDICIONES_H

#include <stddef.h>
#include <stdint.h>
#include <stdbool.h>
#include "dwt.h"

/* 10(d): ciclos por muestra de IMA ADPCM en el ESP32 y comparacion bit a bit con la PC. */
void bench_adpcm(void);
/* 13(b): DWT e IDWT de 1024 muestras, J = 5, Haar y db2, lifting contra convolucion. */
void bench_dwt(void);

/* 13(c): energia por nivel en tiempo real de la salida (lo que suena). */
int  wv_activar(bool on, dwt_tipo_t tipo);   /* 0 = bien */
bool wv_activo(void);
void wv_alimentar(const float *y, size_t n); /* tarea de audio: no bloquea */
void wv_procesar(void);                      /* tarea de UI: calcula e imprime */

/* 11(e): tono por el DAC interno de 8 bits (GPIO25), con un gptimer a DAC_FS_HZ. */
int  dac_tono(float f, float dbfs);
void dac_parar(void);
bool dac_activo(void);
/* 11(e): THD y THD+N de una captura del microfono (palabras de 24 bits en x, se sobrescribe). */
void thd_analizar(int32_t *x, size_t n, int fs, float f0);

/* 12(b): rafaga de prueba y retardo por correlacion cruzada (en muestras; -1 si no hay pico claro). */
void latencia_rafaga(float *r, size_t m, int fs);
int  latencia_retardo(const float *x, size_t n, const float *r, size_t m, float *calidad);

/* 12(c): memoria, pilas y CPU por tarea (CPU medida durante 'segundos'). */
void recursos_imprimir(float segundos);

#endif
