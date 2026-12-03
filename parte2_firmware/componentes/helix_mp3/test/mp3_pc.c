/*
 * MT417 - Laboratorio 3-4 - Problema 11(a): prueba en la PC del decodificador Helix MP3 (punto fijo).
 *   mp3_pc archivo.mp3 salida.raw     decodifica a PCM 16 bits intercalado (L R L R ... o mono)
 * Imprime: tramas, fs, canales, tasa, tiempo de decodificacion por trama y memoria que reserva el decodificador.
 * Compilar (desde componentes/helix_mp3/test):
 *   gcc -O2 -I../pub -I../real ../real/(todos los .c) ../mp3dec.c ../mp3tabs.c mp3_pc.c -o mp3_pc
 */
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <time.h>
#include "mp3dec.h"
#include "coder.h"          /* solo para medir el tamano de las estructuras internas */

int main(int argc, char **argv)
{
    if (argc != 3) { fprintf(stderr, "Uso: mp3_pc archivo.mp3 salida.raw\n"); return 2; }
    FILE *f = fopen(argv[1], "rb"); if (!f) { perror(argv[1]); return 1; }
    fseek(f, 0, SEEK_END); long n = ftell(f); fseek(f, 0, SEEK_SET);
    unsigned char *buf = malloc((size_t)n);
    if (fread(buf, 1, (size_t)n, f) != (size_t)n) { fclose(f); return 1; }
    fclose(f);
    FILE *o = fopen(argv[2], "wb"); if (!o) { perror(argv[2]); return 1; }
    HMP3Decoder dec = MP3InitDecoder();
    if (!dec) { fprintf(stderr, "MP3InitDecoder: sin memoria\n"); return 1; }
    const size_t mem = sizeof(MP3DecInfo) + sizeof(FrameHeader) + sizeof(SideInfo) + sizeof(ScaleFactorInfo) +
                       sizeof(HuffmanInfo) + sizeof(DequantInfo) + sizeof(IMDCTInfo) + sizeof(SubbandInfo);
    static short pcm[MAX_NCHAN * MAX_NGRAN * MAX_NSAMP];
    const unsigned char *p = buf; size_t quedan = (size_t)n;
    int tramas = 0, errores = 0; long muestras = 0; MP3FrameInfo fi; memset(&fi, 0, sizeof fi);
    double t = 0, tmax = 0;
    for (;;) {
        int off = MP3FindSyncWord(p, (int)quedan);
        if (off < 0) break;
        p += off; quedan -= (size_t)off;
        clock_t c0 = clock();
        int e = MP3Decode(dec, &p, &quedan, pcm, 0);
        double dt = (double)(clock() - c0) / CLOCKS_PER_SEC;
        if (e == ERR_MP3_INDATA_UNDERFLOW || e == ERR_MP3_MAINDATA_UNDERFLOW) {
            if (e == ERR_MP3_MAINDATA_UNDERFLOW && quedan > 0) continue;   /* primera trama sin reserva de bits */
            break;
        }
        if (e) { errores++; if (quedan > 0) { p++; quedan--; } continue; }
        MP3GetLastFrameInfo(dec, &fi);
        fwrite(pcm, sizeof(short), (size_t)fi.outputSamps, o);
        muestras += fi.outputSamps / fi.nChans; tramas++; t += dt; if (dt > tmax) tmax = dt;
    }
    fclose(o);
    printf("%s: %d tramas, %d Hz, %d canal(es), %d kbit/s, %ld muestras/canal, %d errores\n", argv[1], tramas, fi.samprate,
           fi.nChans, fi.bitrate / 1000, muestras, errores);
    printf("  PC: %.1f us por trama (peor %.1f us) para %.2f ms de audio; memoria del decodificador: %zu bytes\n",
           1e6 * t / (tramas ? tramas : 1), 1e6 * tmax, 1152000.0 / (fi.samprate ? fi.samprate : 44100), mem);
    MP3FreeDecoder(dec); free(buf);
    return 0;
}
