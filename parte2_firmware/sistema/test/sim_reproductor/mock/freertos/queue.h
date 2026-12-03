#pragma once
#include "FreeRTOS.h"
QueueHandle_t xQueueCreate(int n, size_t sz); int xQueueSend(QueueHandle_t q, const void *x, TickType_t t); int xQueueReceive(QueueHandle_t q, void *x, TickType_t t);
