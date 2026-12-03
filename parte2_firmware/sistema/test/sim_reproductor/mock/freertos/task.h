#pragma once
#include "FreeRTOS.h"
static inline int xTaskCreatePinnedToCore(void (*f)(void*), const char*n, int s, void*a, int p, TaskHandle_t*h, int c){(void)f;(void)n;(void)s;(void)a;(void)p;(void)h;(void)c;return 1;}
