# Evidencias propias de la Parte II (Illari) — índice
Actualizado: 29/11/2026. Todas las mediciones se hicieron con el montaje propio (ESP32-WROOM-32, INMP441, MAX98357A, microSD, 3 potenciómetros, 2 pulsadores + BOOT).

| Carpeta | Problema | Evidencias | Estado |
|---|---|---|---|
| P07 | Micrófono y adquisición | nivel en silencio/voz (16,5 cm), HPF de 20 Hz (teoría + validación), ruido de Welch con ponderación A (P7(d)) | Completo (P7(c): barrido de 7 tonos desde el parlante de la laptop, respuesta relativa a 1 kHz) |
| P08 | Filtros y formas de realización | P8(a)-(d) en MATLAB, forma DF-II de esp-dsp en el código fuente, ciclos ae32/ansi y respuesta medida en el ESP32 (P8(e)) | Completo |
| P09 | Ecualizador | aviso de Nyquist a 16 kHz, derivación y margen (MATLAB), EQ medido Sxy/Sxx, caracterización del ADC (7 puntos), estabilidad y ausencia de clics | Completo |
| P10 | Grabación y códecs | WAV/ADPCM 10 s, latencia de 60 s, benchmark ADPCM, RAM 5 s (44,1 y 16 kHz) con EQ, LC3 (benchmark y archivo de voz), análisis de las grabaciones en MATLAB; copia de la microSD en `microsd/` | Completo (LC3 sobre la voz: SNR 28,9 / 24,0 / 16,8 dB a 128/96/64 kbit/s; NMR requiere la Parte I) |
| P11 | Reproductor | MP3 128/320 kbit/s completos (P11(c)), cambio de fs sin clics (P11(d)) | P11(b) completo; P11(e) medido en el MAX98357A (con diagnóstico: cadena digital limpia, distorsión en parlante/amplificador). DAC interno: solo cálculo teórico (no hay cable para medirlo) |
| P12 | Integración | pulsadores, latencia, recursos en los 3 modos, estrés de 30 min (original con fallo de memoria y repetido con la corrección `ram_liberar()`) | Completo |
| P13 | Wavelets | benchmark DWT en el ESP32, P13(a)-(d) en MATLAB, energía por nivel en tiempo real con la canción | Completo (P13(e) con los resultados de la Parte I de Daniel) |

Herramienta para repetir pruebas: `..\herramientas_serie\` (guiones + `mt417_serie.py`; desde MATLAB en C:\MT417: `corre(n)`).
