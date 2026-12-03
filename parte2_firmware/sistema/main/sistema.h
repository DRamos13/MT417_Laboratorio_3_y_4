/*
 * MT417 - Laboratorio 3-4 - firmware "sistema": estado compartido entre main.c (tareas de audio y de UI)
 * y los modulos de P10-P13 (almacen.c, reproductor.c, mediciones.c).
 *
 * Reglas de concurrencia:
 *  - s_fs solo lo escribe la tarea de audio (nucleo 1). Cualquier tarea pide otra fs escribiendo s_fs_pedida.
 *  - Las memorias circulares (stream buffers) tienen un solo escritor y un solo lector, como exige FreeRTOS.
 *  - La tarea de audio nunca se bloquea en ellas (timeout 0): si falta o sobra algo, lo cuenta.
 */
#ifndef MT417_SISTEMA_H
#define MT417_SISTEMA_H

#include <stdint.h>
#include <stdbool.h>
#include "freertos/FreeRTOS.h"
#include "freertos/task.h"

/* main.c */
extern volatile int s_fs;              /* fs actual del I2S */
extern volatile int s_fs_pedida;       /* != 0: la tarea de audio cambia la fs al inicio del bloque siguiente */
extern int32_t *s_cap_buf;             /* 64 kB: captura, pruebas, latencia, THD y anillo de grabacion */
extern TaskHandle_t s_h_audio, s_h_ui;

/* Estadisticas de la tarea de audio (nucleo 1), para P11(c) y P12(c). */
typedef struct {
    volatile uint32_t bloques;
    volatile uint64_t ciclos_suma;
    volatile uint32_t ciclos_max;
    volatile uint32_t errores_i2s;
    volatile bool     reiniciar;       /* la pone otra tarea; la tarea de audio pone todo en cero */
} dsp_estad_t;
extern dsp_estad_t g_dsp;

bool fs_admitida(int fs);
const char *nombre_reinicio(int motivo);

#endif
