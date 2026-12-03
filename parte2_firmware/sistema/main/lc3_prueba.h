/*
 * MT417 - firmware "sistema": Problema 10(f) (optativo), LC3 con el componente esp_audio_codec de Espressif.
 *   lc3_bench(kbps)          ciclos por muestra de codificar y decodificar, memoria y SNR (senal de prueba entera)
 *   lc3_archivo(ruta, kbps)  WAV de la microSD -> LC3 -> WAV decodificado (LC3_nnnn.WAV) para medirlo en MATLAB
 * Las dos corren en una tarea temporal con pila propia (el LC3 usa bastante pila) y devuelven al terminar.
 */
#ifndef MT417_LC3_PRUEBA_H
#define MT417_LC3_PRUEBA_H

void lc3_bench(int kbps);
void lc3_archivo(const char *ruta, int kbps);

#endif
