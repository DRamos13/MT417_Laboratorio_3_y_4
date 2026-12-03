/*
 * MT417 - Laboratorio 3-4 - Problema 13(b): DWT e IDWT por lifting (Haar y db2), extension periodica.
 *
 * C99 portable, sin bibliotecas (solo <stddef.h>): se compila igual en la PC y en el ESP32.
 * Precision simple (float), que es la que la FPU del ESP32 hace en hardware.
 *
 * Tramas de n muestras (n divisible por 2^J; el enunciado pide n = 1024 y J = 5). Salida en el orden de Mallat,
 * igual que mt417_dwt.m y wavedec:  c = [a_J | d_J | d_(J-1) | ... | d_1],  con d_j de n/2^j coeficientes.
 *
 * Lifting (Daubechies y Sweldens, 1998), con e = x[2k], o = x[2k+1]:
 *   Haar:  d = o - e;  s = e + d/2;  a = sqrt2*s;  d = d/sqrt2
 *   db2:   s1 = e + sqrt3*o;  d1 = o - (sqrt3/4) s1[k] - ((sqrt3-2)/4) s1[k-1];  s2 = s1 - d1[k+1];
 *          a = (sqrt3-1)/sqrt2 * s2;  d = (sqrt3+1)/sqrt2 * d1
 * La inversa deshace cada paso en orden inverso: la reconstruccion es perfecta salvo redondeo de float.
 * Las funciones *_conv calculan lo mismo por convolucion y diezmado, para comparar costo (13(b)).
 */
#ifndef MT417_DWT_H
#define MT417_DWT_H

#include <stddef.h>

#ifdef __cplusplus
extern "C" {
#endif

typedef enum { DWT_HAAR = 0, DWT_DB2 = 1 } dwt_tipo_t;

/* Transformada directa EN EL LUGAR: x (n muestras) pasa a ser c. tmp: n/2 floats de trabajo.
 * Devuelve 0, o -1 si n no es divisible por 2^J o J < 1. */
int dwt_directa(float *x, size_t n, int J, dwt_tipo_t tipo, float *tmp);
/* Inversa EN EL LUGAR: c pasa a ser x. tmp: n/2 floats. */
int dwt_inversa(float *c, size_t n, int J, dwt_tipo_t tipo, float *tmp);

/* Lo mismo por convolucion (no en el lugar): y = W x  e  y = W' c. tmp: n floats. */
int dwt_directa_conv(const float *x, float *c, size_t n, int J, dwt_tipo_t tipo, float *tmp);
int dwt_inversa_conv(const float *c, float *x, size_t n, int J, dwt_tipo_t tipo, float *tmp);

/* Posicion y tamano del nivel en c: nivel = 0 -> a_J; nivel = j (1..J) -> d_j. */
void dwt_rango(size_t n, int J, int nivel, size_t *inicio, size_t *largo);

/* Operaciones de punto flotante por trama (multiplicaciones + sumas), para el informe. */
long dwt_flops(size_t n, int J, dwt_tipo_t tipo, int por_convolucion);

#ifdef __cplusplus
}
#endif
#endif
