/* MT417 - simulacion en la PC de reproductor.c (P10-P11): FreeRTOS simulado y una "tarea de audio" que consume
 * y produce en tiempo simulado. 5 pruebas: MP3 mono, grabar PCM, grabar+reproducir IMA, RAM 10(e), MP3 estereo con ID3v2.
 * Compilar y correr: ver LEEME.md. */
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <math.h>
#include "sistema.h"
volatile int s_fs = 44100, s_fs_pedida = 0; int32_t *s_cap_buf; TaskHandle_t s_h_audio, s_h_ui; dsp_estad_t g_dsp;
bool fs_admitida(int fs){return fs==16000||fs==22050||fs==24000||fs==32000||fs==44100||fs==48000;}
const char *nombre_reinicio(int m){(void)m;return "";}
int sd_nombre_nuevo(const char *p, char *r, size_t n){snprintf(r,n,"/tmp/sim_%s.wav",p);return 0;}
#include "reproductor.c"
/* ---- stream buffer ---- */
struct sb_s { uint8_t *d; size_t cap, r, w, n; };
static struct sb_s sbs[4]; static int nsb;
StreamBufferHandle_t xStreamBufferCreate(size_t n, size_t t){(void)t; struct sb_s*s=&sbs[nsb++]; s->d=malloc(n); s->cap=n; return s;}
StreamBufferHandle_t xStreamBufferCreateStatic(size_t n, size_t t, uint8_t*m, StaticStreamBuffer_t*e){(void)t;(void)e; struct sb_s*s=&sbs[nsb++]; s->d=m; s->cap=n-1; return s;}
size_t xStreamBufferSpacesAvailable(StreamBufferHandle_t s){return s->cap-s->n;}
size_t xStreamBufferBytesAvailable(StreamBufferHandle_t s){return s->n;}
int xStreamBufferReset(StreamBufferHandle_t s){s->r=s->w=s->n=0;return 1;}
size_t xStreamBufferSend(StreamBufferHandle_t s,const void*d,size_t n,TickType_t t){(void)t; if(n>s->cap-s->n)n=s->cap-s->n; for(size_t i=0;i<n;i++){s->d[s->w]=((const uint8_t*)d)[i]; s->w=(s->w+1)%s->cap;} s->n+=n; return n;}
static size_t rx(StreamBufferHandle_t s,void*d,size_t n){ if(n>s->n)n=s->n; for(size_t i=0;i<n;i++){((uint8_t*)d)[i]=s->d[s->r]; s->r=(s->r+1)%s->cap;} s->n-=n; return n;}
size_t xStreamBufferReceive(StreamBufferHandle_t s,void*d,size_t n,TickType_t t){ if(s->n==0&&t>0) vTaskDelay(t>20?20:t); return rx(s,d,n);}
QueueHandle_t xQueueCreate(int n,size_t sz){(void)n;(void)sz;return (void*)1;}
static orden_t s_ult; int xQueueSend(QueueHandle_t q,const void*x,TickType_t t){(void)q;(void)t;memcpy(&s_ult,x,sizeof s_ult);return 1;}
int xQueueReceive(QueueHandle_t q,void*x,TickType_t t){(void)q;(void)x;(void)t;return 0;}
/* ---- reloj y "tarea de audio" ---- */
static int64_t s_t_us; int64_t esp_timer_get_time(void){return s_t_us;}
uint32_t esp_cpu_get_cycle_count(void){return (uint32_t)(s_t_us*240);}
static FILE *s_sal; static const int16_t *s_fuente; static size_t s_nfuente, s_ifuente; static double s_frac;
void vTaskDelay(TickType_t ms){
  if (s_fs_pedida){ s_fs=s_fs_pedida; s_fs_pedida=0; }
  s_t_us += (int64_t)ms*1000; s_frac += ms*1e-3*s_fs; size_t n=(size_t)s_frac; s_frac-=n;
  int16_t b[256];
  while(n>0){ size_t k=n>256?256:n; n-=k;
    size_t m=rep_leer(b,k); if(s_sal&&g_rep.estado==REP_SONANDO){ for(size_t i=m;i<k;i++) b[i]=0; if(m||!g_rep.fin_archivo) fwrite(b,2,k,s_sal);}
    if(g_grab.activa&&s_fuente){ for(size_t i=0;i<k;i++) b[i]=s_ifuente<s_nfuente?s_fuente[s_ifuente++]:0; grab_escribir(b,k);} }
}
static int16_t *leer_raw(const char *p,size_t *n){FILE*f=fopen(p,"rb");fseek(f,0,2);long b=ftell(f);fseek(f,0,0);int16_t*x=malloc(b);*n=fread(x,2,b/2,f);fclose(f);return x;}
static int16_t *leer_wav(const char *p,size_t *n){wav_lector_t r; if(wav_lector_abrir(&r,p)){printf("no abre %s\n",p);exit(1);} int16_t*x=malloc(r.info.muestras*2); *n=wav_lector_muestras(&r,x,r.info.muestras); wav_lector_cerrar(&r); return x;}
static double comparar(const int16_t*a,const int16_t*b,size_t n,int*maxd){double e=0,s=0;*maxd=0;for(size_t i=0;i<n;i++){int d=a[i]-b[i];if(abs(d)>*maxd)*maxd=abs(d);e+=(double)d*d;s+=(double)a[i]*a[i];}return e? 10*log10(s/e):999;}
int main(int argc,char**argv){
  s_cap_buf=malloc(65536); rep_iniciar(); int fallos=0, md; size_t n1,n2;
  /* 1) MP3 propio (mono) arrancando a 16 kHz: debe pedir 44.1 kHz y entregar lo mismo que mp3_pc */
  s_fs=16000; s_sal=fopen("/tmp/sim_mp3.raw","wb"); trabajo_mp3(argv[1]); fclose(s_sal); s_sal=NULL;
  int16_t *a=leer_raw("/tmp/sim_mp3.raw",&n1), *b=leer_raw(argv[2],&n2);
  double snr1 = comparar(b,a,n1<n2?n1:n2,&md);
  printf("[1] MP3: fs final %d, muestras sim %zu ref %zu, SNR %.1f dB, max|d| %d\n", s_fs, n1, n2, snr1, md);
  fallos += !(s_fs==44100 && n1>=n2 && n1-n2<256 && md==0 && g_rep.subdesbordes==0);
  /* 2) grabar 5 s en PCM: el WAV escrito debe ser identico a la fuente */
  size_t nf; int16_t *src=leer_wav(argv[3],&nf); s_fuente=src; s_nfuente=nf; s_ifuente=0;
  orden_t o={.tipo=ORD_GRABAR,.formato=GRAB_WAV,.fuente=GRAB_MIC,.seg=5}; strcpy(o.ruta,"/tmp/sim_pcm.wav"); trabajo_grabar(&o);
  int16_t *g=leer_wav("/tmp/sim_pcm.wav",&n1); printf("[2] grabar PCM: %zu muestras (5 s = %d), max|d| vs fuente: ", n1, 5*44100);
  comparar(src,g,n1,&md); printf("%d, perdidas %lu\n", md,(unsigned long)g_grab.perdidas); fallos += !(n1==5*44100 && md==0 && g_grab.perdidas==0);
  /* 3) grabar 5 s en IMA y reproducirlo: igual al codificador de referencia */
  s_ifuente=0; o.formato=GRAB_ADPCM; strcpy(o.ruta,"/tmp/sim_ima.wav"); trabajo_grabar(&o);
  int16_t *ref=malloc(5*44100*2); { ima_estado_t st; ima_iniciar(&st); uint8_t bl[256]; for(size_t k=0;k*505<5*44100;k++){ size_t m=5*44100-k*505; if(m>505)m=505; int16_t tmp[505]; ima_codificar_bloque(&st,src+k*505,m,bl); ima_decodificar_bloque(bl,256,tmp); memcpy(ref+k*505,tmp,m*2);} }
  s_sal=fopen("/tmp/sim_ima.raw","wb"); trabajo_wav("/tmp/sim_ima.wav"); fclose(s_sal); s_sal=NULL;
  a=leer_raw("/tmp/sim_ima.raw",&n1); double snr3 = comparar(src,a,n1<220500?n1:220500,&md);
  comparar(ref,a,n1<220500?n1:220500,&md); printf("[3] grabar+reproducir IMA: %zu muestras, SNR vs fuente %.1f dB, max|d| vs referencia C %d\n", n1, snr3, md); fallos += !(n1>=220500 && n1-220500<256 && md==0);
  /* 4) RAM 10(e): 5 s ADPCM a 44.1 kHz */
  s_ifuente=0; grab_ram(5,GRAB_ADPCM,GRAB_MIC); trabajo_ram_grabar(&s_ult);
  s_sal=fopen("/tmp/sim_ram.raw","wb"); trabajo_ram_reproducir(); fclose(s_sal); s_sal=NULL;
  a=leer_raw("/tmp/sim_ram.raw",&n1); comparar(ref,a,n1<220500?n1:220500,&md); printf("[4] RAM: %zu muestras, %u B usados, max|d| vs referencia %d\n", n1,(unsigned)s_ram.usados, md);
  fallos += !(n1>=220500 && n1-220500<256 && md==0 && s_ram.usados==111872);
  /* 5) MP3 estereo 320 kbit/s con ID3v2: mezcla (L+R)>>1 identica a la de Helix en la PC */
  s_sal=fopen("/tmp/sim_st.raw","wb"); trabajo_mp3(argv[4]); fclose(s_sal); s_sal=NULL;
  a=leer_raw("/tmp/sim_st.raw",&n1); b=leer_raw(argv[5],&n2); n2/=2; for(size_t i=0;i<n2;i++) b[i]=(int16_t)(((int32_t)b[2*i]+b[2*i+1])>>1);
  comparar(b,a,n1<n2?n1:n2,&md); printf("[5] MP3 estereo: %zu muestras (ref %zu), max|d| %d, kbps %lu, canales %lu\n", n1, n2, md,(unsigned long)g_rep.kbps,(unsigned long)g_rep.canales);
  fallos += !(n1>=n2 && n1-n2<256 && md==0 && g_rep.canales==2);
  printf("%s (%d fallos)\n", fallos?"FALLA":"TODO BIEN", fallos); return fallos;
}
