/*
 * MT417 - Laboratorio 3-4 - Parte II - extension: pantalla OLED I2C de 128x64 (SSD1306; SH1106 con desplazamiento 2).
 * Controlador minimo: bufer de 1 kB en RAM, fuente de 5x7 y barra de nivel. Usa el driver i2c_master de ESP-IDF 5.x.
 * Modo de direccionamiento por paginas: cada actualizacion envia 8 paginas de 128 bytes (~25 ms a 400 kHz).
 */
#ifndef MT417_OLED_H
#define MT417_OLED_H

#include <stdbool.h>

/* Devuelve 0 si la pantalla respondio (direccion 0x3C o 0x3D) y quedo encendida. */
int  oled_iniciar(int pin_sda, int pin_scl, int desplazamiento_col, bool rotar_180);
void oled_limpiar(void);                              /* borra el bufer (no la pantalla) */
void oled_texto(int x, int pagina, const char *s);    /* x en pixeles (0..127), pagina = renglon 0..7 */
void oled_barra(int pagina, int x0, int x1, float fraccion);   /* barra horizontal, fraccion 0..1 */
int  oled_actualizar(void);                           /* copia el bufer a la pantalla; 0 = bien */

#endif
