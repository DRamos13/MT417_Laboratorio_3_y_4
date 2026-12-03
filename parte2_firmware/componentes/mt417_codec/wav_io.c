/*
 * MT417 - Laboratorio 3-4 - Problema 10(a): WAV PCM 16 bits / IMA ADPCM. Ver wav_io.h.
 */
#include <string.h>
#include "wav_io.h"

/* ---------- utilidades little endian (independientes del procesador) ---------- */
static void pon16(uint8_t *p, uint16_t v) { p[0] = (uint8_t)v; p[1] = (uint8_t)(v >> 8); }
static void pon32(uint8_t *p, uint32_t v) { p[0] = (uint8_t)v; p[1] = (uint8_t)(v >> 8); p[2] = (uint8_t)(v >> 16); p[3] = (uint8_t)(v >> 24); }
static uint16_t lee16(const uint8_t *p) { return (uint16_t)(p[0] | (p[1] << 8)); }
static uint32_t lee32(const uint8_t *p) { return (uint32_t)p[0] | ((uint32_t)p[1] << 8) | ((uint32_t)p[2] << 16) | ((uint32_t)p[3] << 24); }

uint32_t wav_ima_bytes(uint32_t muestras)
{
    return ((muestras + IMA_MUESTRAS_BLOQUE - 1) / IMA_MUESTRAS_BLOQUE) * IMA_BLOQUE_BYTES;
}

/* RIFF (12) + chunks de formato en [12, p) + JUNK de relleno + cabecera de data, hasta 512 bytes. */
static void cerrar_cabecera(uint8_t h[WAV_CABECERA_BYTES], size_t p, uint32_t bytes_datos)
{
    const uint32_t junk = (uint32_t)(WAV_CABECERA_BYTES - 8 - p - 8);   /* cuerpo del JUNK */
    memcpy(h + p, "JUNK", 4); pon32(h + p + 4, junk); memset(h + p + 8, 0, junk);
    memcpy(h + WAV_CABECERA_BYTES - 8, "data", 4); pon32(h + WAV_CABECERA_BYTES - 4, bytes_datos);
    memcpy(h, "RIFF", 4); pon32(h + 4, WAV_CABECERA_BYTES - 8 + bytes_datos); memcpy(h + 8, "WAVE", 4);
}

void wav_cabecera_pcm16(uint8_t h[WAV_CABECERA_BYTES], uint32_t fs, uint32_t bytes_datos)
{
    uint8_t *p = h + 12;
    memcpy(p, "fmt ", 4); pon32(p + 4, 16);
    pon16(p + 8, WAV_FORMATO_PCM); pon16(p + 10, 1); pon32(p + 12, fs); pon32(p + 16, 2 * fs);
    pon16(p + 20, 2); pon16(p + 22, 16);
    cerrar_cabecera(h, 12 + 24, bytes_datos);                 /* JUNK de 460 bytes */
}

void wav_cabecera_ima(uint8_t h[WAV_CABECERA_BYTES], uint32_t fs, uint32_t bytes_datos, uint32_t muestras)
{
    uint8_t *p = h + 12;
    /* nAvgBytesPerSec = fs * 256 / 505, redondeado (solo informativo para los reproductores) */
    const uint32_t bps = (uint32_t)(((uint64_t)fs * IMA_BLOQUE_BYTES + IMA_MUESTRAS_BLOQUE / 2) / IMA_MUESTRAS_BLOQUE);
    memcpy(p, "fmt ", 4); pon32(p + 4, 20);
    pon16(p + 8, WAV_FORMATO_IMA); pon16(p + 10, 1); pon32(p + 12, fs); pon32(p + 16, bps);
    pon16(p + 20, IMA_BLOQUE_BYTES); pon16(p + 22, 4);
    pon16(p + 24, 2); pon16(p + 26, IMA_MUESTRAS_BLOQUE);    /* cbSize = 2, wSamplesPerBlock = 505 */
    p += 28;
    memcpy(p, "fact", 4); pon32(p + 4, 4); pon32(p + 8, muestras);
    cerrar_cabecera(h, 12 + 28 + 12, bytes_datos);            /* JUNK de 444 bytes */
}

int wav_analizar_cabecera(const uint8_t *buf, size_t n, wav_info_t *info)
{
    memset(info, 0, sizeof(*info));
    if (n < 12 || memcmp(buf, "RIFF", 4) != 0 || memcmp(buf + 8, "WAVE", 4) != 0) return -1;
    int fmt = 0, fact = 0;
    size_t p = 12;
    while (p + 8 <= n) {
        const uint32_t tam = lee32(buf + p + 4);
        if (memcmp(buf + p, "fmt ", 4) == 0 && p + 8 + 16 <= n) {
            const uint8_t *q = buf + p + 8;
            info->formato = lee16(q); info->canales = lee16(q + 2); info->fs = lee32(q + 4);
            info->block_align = lee16(q + 12); info->bits = lee16(q + 14);
            info->muestras_bloque = 1;
            if (info->formato == WAV_FORMATO_IMA && tam >= 20 && p + 8 + 20 <= n) info->muestras_bloque = lee16(q + 18);
            fmt = 1;
        } else if (memcmp(buf + p, "fact", 4) == 0 && p + 12 <= n) {
            info->muestras = lee32(buf + p + 8); fact = 1;
        } else if (memcmp(buf + p, "data", 4) == 0) {
            if (!fmt) return -2;
            info->offset_datos = (uint32_t)(p + 8); info->bytes_datos = tam;
            if (info->formato == WAV_FORMATO_PCM) {
                if (info->bits != 16 || info->canales < 1 || info->canales > 2) return -3;
                info->muestras = tam / info->block_align;
            } else if (info->formato == WAV_FORMATO_IMA) {
                if (info->canales != 1 || info->bits != 4 || info->block_align < 5 ||
                    info->muestras_bloque != 1 + 2 * (info->block_align - IMA_CABECERA_BLOQUE)) return -3;
                const uint32_t nb = (tam + info->block_align - 1) / info->block_align;
                const uint32_t maximo = nb * info->muestras_bloque;
                if (!fact || info->muestras > maximo) info->muestras = maximo;
            } else return -3;
            return 0;
        }
        p += 8 + tam + (tam & 1);                             /* los chunks se alinean a 2 bytes */
    }
    return -2;
}

/* ---------------------------------- escritor ---------------------------------- */
static int vaciar(wav_escritor_t *w, size_t n)
{
    if (n == 0) return 0;
    const uint32_t t0 = w->reloj_us ? w->reloj_us() : 0;
    const size_t k = fwrite(w->buf, 1, n, w->f);
    if (w->reloj_us) {
        const uint32_t dt = w->reloj_us() - t0;
        w->lat.escrituras++; w->lat.total_us += dt;
        if (dt > w->lat.peor_us) w->lat.peor_us = dt;
        int b = 0; uint32_t lim = 500;                        /* 0.5 ms, 1, 2, 4 ... 512 ms */
        while (b < WAV_HIST_N - 1 && dt >= lim) { b++; lim *= 2; }
        w->lat.hist[b]++;
    }
    if (k != n) { w->error = -5; return -5; }
    w->nbuf = 0;
    return 0;
}

static int poner_bytes(wav_escritor_t *w, const uint8_t *b, size_t n)
{
    while (n > 0) {
        size_t m = WAV_BUFFER_BYTES - w->nbuf; if (m > n) m = n;
        memcpy(w->buf + w->nbuf, b, m); w->nbuf += m; b += m; n -= m; w->bytes_datos += (uint32_t)m;
        if (w->nbuf == WAV_BUFFER_BYTES && vaciar(w, WAV_BUFFER_BYTES)) return w->error;
    }
    return 0;
}

int wav_escritor_abrir(wav_escritor_t *w, const char *ruta, uint16_t formato, uint32_t fs, uint32_t (*reloj_us)(void))
{
    memset(w, 0, sizeof(*w));
    if (formato != WAV_FORMATO_PCM && formato != WAV_FORMATO_IMA) return -3;
    w->f = fopen(ruta, "wb");
    if (!w->f) return -4;
    w->formato = formato; w->fs = fs; w->reloj_us = reloj_us;
    ima_iniciar(&w->ima);
    uint8_t h[WAV_CABECERA_BYTES];
    if (formato == WAV_FORMATO_PCM) wav_cabecera_pcm16(h, fs, 0); else wav_cabecera_ima(h, fs, 0, 0);
    if (fwrite(h, 1, sizeof h, w->f) != sizeof h) { fclose(w->f); w->f = NULL; return -5; }
    return 0;
}

int wav_escritor_muestras(wav_escritor_t *w, const int16_t *x, size_t n)
{
    if (!w->f || w->error) return w->error ? w->error : -4;
    if (w->formato == WAV_FORMATO_PCM) {
        uint8_t t[64];
        while (n > 0) {
            size_t m = n > 32 ? 32 : n;
            for (size_t i = 0; i < m; i++) pon16(t + 2 * i, (uint16_t)x[i]);
            if (poner_bytes(w, t, 2 * m)) return w->error;
            x += m; n -= m; w->muestras += (uint32_t)m;
        }
        return 0;
    }
    while (n > 0) {
        size_t m = IMA_MUESTRAS_BLOQUE - w->npend; if (m > n) m = n;
        memcpy(w->pend + w->npend, x, m * sizeof(int16_t)); w->npend += m; x += m; n -= m; w->muestras += (uint32_t)m;
        if (w->npend == IMA_MUESTRAS_BLOQUE) {
            uint8_t b[IMA_BLOQUE_BYTES];
            ima_codificar_bloque(&w->ima, w->pend, IMA_MUESTRAS_BLOQUE, b);
            w->npend = 0;
            if (poner_bytes(w, b, IMA_BLOQUE_BYTES)) return w->error;
        }
    }
    return 0;
}

int wav_escritor_cerrar(wav_escritor_t *w)
{
    if (!w->f) return -4;
    int r = w->error;
    if (!r && w->formato == WAV_FORMATO_IMA && w->npend > 0) {        /* ultimo bloque, relleno */
        uint8_t b[IMA_BLOQUE_BYTES];
        ima_codificar_bloque(&w->ima, w->pend, w->npend, b);
        w->npend = 0;
        r = poner_bytes(w, b, IMA_BLOQUE_BYTES);
    }
    if (!r) r = vaciar(w, w->nbuf);
    if (!r) {
        uint8_t h[WAV_CABECERA_BYTES];
        if (w->formato == WAV_FORMATO_PCM) wav_cabecera_pcm16(h, w->fs, w->bytes_datos);
        else wav_cabecera_ima(h, w->fs, w->bytes_datos, w->muestras);
        if (fseek(w->f, 0, SEEK_SET) != 0 || fwrite(h, 1, sizeof h, w->f) != sizeof h) r = -5;
    }
    if (fclose(w->f) != 0 && !r) r = -5;
    w->f = NULL;
    return r;
}

/* ----------------------------------- lector ----------------------------------- */
int wav_lector_abrir(wav_lector_t *r, const char *ruta)
{
    memset(r, 0, sizeof(*r));
    r->f = fopen(ruta, "rb");
    if (!r->f) return -4;
    /* Se leen los chunks uno por uno: la cabecera puede tener LIST, JUNK u otros de cualquier tamano. */
    /* Se copian a "mini" solo RIFF, fmt, fact y la cabecera de data, y se analiza eso. */
    uint8_t h[8];
    uint8_t mini[128]; size_t nm = 12;
    if (fread(mini, 1, 12, r->f) != 12) { wav_lector_cerrar(r); return -1; }
    for (;;) {
        if (fread(h, 1, 8, r->f) != 8) { wav_lector_cerrar(r); return -2; }
        const uint32_t tam = lee32(h + 4);
        const int es_data = memcmp(h, "data", 4) == 0;
        const int util = memcmp(h, "fmt ", 4) == 0 || memcmp(h, "fact", 4) == 0;
        if (util && nm + 8 + tam + 1 + 8 <= sizeof mini) {
            memcpy(mini + nm, h, 8); nm += 8;
            if (fread(mini + nm, 1, tam, r->f) != tam) { wav_lector_cerrar(r); return -2; }
            nm += tam;
            if (tam & 1) {                                         /* byte de alineacion: tambien en mini */
                if (fseek(r->f, 1, SEEK_CUR) != 0) { wav_lector_cerrar(r); return -2; }
                mini[nm++] = 0;
            }
        } else if (es_data) {
            memcpy(mini + nm, h, 8); nm += 8;
            break;
        } else if (util) {
            wav_lector_cerrar(r); return -3;                       /* fmt demasiado largo (WAVE_FORMAT_EXTENSIBLE) */
        } else if (fseek(r->f, (long)(tam + (tam & 1)), SEEK_CUR) != 0) { wav_lector_cerrar(r); return -2; }
    }
    const int e = wav_analizar_cabecera(mini, nm, &r->info);
    if (e) { wav_lector_cerrar(r); return e; }
    if (r->info.formato == WAV_FORMATO_IMA && r->info.block_align > IMA_BLOQUE_BYTES) {
        wav_lector_cerrar(r); return -3;                           /* solo bloques de hasta 256 bytes */
    }
    r->info.offset_datos = (uint32_t)ftell(r->f);                 /* posicion real en el archivo */
    r->restantes = r->info.muestras;
    return 0;
}

size_t wav_lector_muestras(wav_lector_t *r, int16_t *y, size_t nmax)
{
    size_t m = 0;
    if (!r->f) return 0;
    while (m < nmax && r->restantes > 0) {
        if (r->info.formato == WAV_FORMATO_PCM) {
            const size_t ba = r->info.block_align;               /* 2 (mono) o 4 (estereo) */
            size_t k = (nmax - m); if (k > r->restantes) k = r->restantes; if (k > sizeof r->bloque / ba) k = sizeof r->bloque / ba;
            const size_t lei = fread(r->bloque, ba, k, r->f);
            for (size_t i = 0; i < lei; i++) {
                const uint8_t *p = r->bloque + i * ba;
                if (ba == 2) y[m + i] = (int16_t)lee16(p);
                else y[m + i] = (int16_t)(((int32_t)(int16_t)lee16(p) + (int16_t)lee16(p + 2)) >> 1);
            }
            m += lei; r->restantes -= (uint32_t)lei;
            if (lei < k) { r->restantes = 0; break; }               /* archivo truncado */
        } else {
            if (r->idec == r->ndec) {
                const size_t lei = fread(r->bloque, 1, r->info.block_align, r->f);
                r->ndec = ima_decodificar_bloque(r->bloque, lei, r->dec); r->idec = 0;
                if (r->ndec == 0) { r->restantes = 0; break; }
            }
            size_t k = r->ndec - r->idec; if (k > nmax - m) k = nmax - m; if (k > r->restantes) k = r->restantes;
            memcpy(y + m, r->dec + r->idec, k * sizeof(int16_t));
            r->idec += k; m += k; r->restantes -= (uint32_t)k;
        }
    }
    return m;
}

void wav_lector_cerrar(wav_lector_t *r)
{
    if (r->f) fclose(r->f);
    r->f = NULL;
}
