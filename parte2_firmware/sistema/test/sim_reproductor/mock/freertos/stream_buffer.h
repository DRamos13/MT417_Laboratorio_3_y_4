#pragma once
#include "FreeRTOS.h"
typedef struct sb_s *StreamBufferHandle_t; typedef struct { int x; } StaticStreamBuffer_t;
StreamBufferHandle_t xStreamBufferCreate(size_t n, size_t trig);
StreamBufferHandle_t xStreamBufferCreateStatic(size_t n, size_t trig, uint8_t *mem, StaticStreamBuffer_t *e);
size_t xStreamBufferSend(StreamBufferHandle_t s, const void *d, size_t n, TickType_t t);
size_t xStreamBufferReceive(StreamBufferHandle_t s, void *d, size_t n, TickType_t t);
size_t xStreamBufferSpacesAvailable(StreamBufferHandle_t s); size_t xStreamBufferBytesAvailable(StreamBufferHandle_t s);
int xStreamBufferReset(StreamBufferHandle_t s);
