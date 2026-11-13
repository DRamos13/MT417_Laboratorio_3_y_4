%% MT417 - Laboratorio 3-4 - Problema 1(b): validacion de la ventana C[i]
% Autor: Daniel Ramos
% Validacion de la ventana de analisis C[i] de ISO/IEC 11172-3.
% Compatible con MATLAB R2021a o superior. No usa toolboxes.
%
% El PDF (Seccion 2) permite transcribir las tablas normativas a archivos
% de datos y cargarlas: "su transcripcion correcta forma parte de la
% validacion". Este script es esa validacion.
%
% Archivos (extraidos AUTOMATICAMENTE, sin copiar a mano, con
% extraer_ventana_iso.py del proyecto de referencia; ver datos/referencias/fuentes_ventana_iso.txt):
%   datos/referencias/mpeg_C512.txt        ventana de ANALISIS C[i], software de
%                              referencia ISO dist10 (tables/enwindow)
%   datos/referencias/mpeg_D512.txt        ventana de SINTESIS D[i], ISO dist10
%                              (tables/dewindow)
%   datos/referencias/mpeg_C512_shine.txt  C[i] de un codificador independiente
%                              (shine, 6 decimales), solo para cotejo
%   datos/referencias/mpeg_D512_pdmp3.txt  D[i] de un decodificador independiente
%                              (PDMP3, 9 decimales), solo para cotejo
% [2026-10-20] Fuente principal cambiada de PDMP3 a ISO dist10.
%
% Pruebas:
%   T1  512 valores reales y finitos en cada tabla
%   T2  D[i]*2^16 es entero (dentro del redondeo a 9 decimales): la
%       ventana de sintesis esta cuantizada a 16 bits. Un digito mal
%       copiado rompe esta propiedad casi con seguridad.
%   T3  C[i] = D[i]/32 dentro del redondeo a 9 decimales
%   T4  Valores ancla: C[0]=0, C[1]=-0.000000477, maximo en i=256
%   T5  Simetria del prototipo: h[i] = h[512-i], i=1..511,
%       con h[i] = (-1)^floor(i/64) C[i] (relacion del Problema 1(a))
%   T6  Coincidencia con la tabla independiente (shine) dentro de 5e-7
%   T7  Prototipo pasa-bajo pseudo-QMF: -3 dB en w = pi/64 (frontera de
%       la subbanda 0) y rechazo < -90 dB para w >= pi/32
%   T8  Coincidencia de D[i] con la tabla independiente (PDMP3) dentro de
%       una unidad en el 9.o decimal (1e-9)

clc; clear; close all;

%% 1. Rutas del proyecto
rutaScript = fileparts(mfilename('fullpath'));
if isempty(rutaScript), rutaScript = pwd; end
raiz = rutaScript;                      % sube hasta la carpeta que contiene datos/
while ~exist(fullfile(raiz,'datos'),'dir') && ~strcmp(raiz, fileparts(raiz))
    raiz = fileparts(raiz);
end
addpath(genpath(fullfile(raiz,'parte1_mp3','funciones')));   % incluye las subcarpetas por problema
rutaDatos = fullfile(raiz,'datos');
rutaAudio = fullfile(rutaDatos,'audio');
rutaRef   = fullfile(rutaDatos,'referencias');
rutaRes   = fullfile(rutaDatos,'resultados','P1_banco_polifasico');
if ~exist(rutaRes,'dir'), mkdir(rutaRes); end


archivos = {'mpeg_D512.txt','mpeg_C512.txt','mpeg_C512_shine.txt', ...
    'mpeg_D512_pdmp3.txt'};
for k = 1:numel(archivos)
    if ~exist(fullfile(rutaRef,archivos{k}),'file')
        error('Falta datos/referencias/%s',archivos{k});
    end
end

D  = load(fullfile(rutaRef,'mpeg_D512.txt'));       D  = D(:);
C  = load(fullfile(rutaRef,'mpeg_C512.txt'));       C  = C(:);
Cs = load(fullfile(rutaRef,'mpeg_C512_shine.txt')); Cs = Cs(:);
Dp = load(fullfile(rutaRef,'mpeg_D512_pdmp3.txt')); Dp = Dp(:);

fprintf('===== P1: VALIDACION DE LA VENTANA ISO C[i] =====\n');

%% T1. Tamano y validez
for v = {D, C, Cs, Dp}
    x = v{1};
    assert(numel(x)==512 && isreal(x) && all(isfinite(x)), ...
        'T1: cada tabla debe tener 512 valores reales finitos.');
end
fprintf('T1 Tamano (4 x 512 valores reales finitos) ......... OK\n');

%% T2. D[i] cuantizada a 16 bits
% Redondear a 9 decimales produce un error <= 5e-10, que equivale a
% 5e-10 * 2^16 = 3.3e-5 unidades de 2^-16.
q = D*2^16;
errT2 = max(abs(q - round(q)));
assert(errT2 < 4e-5, 'T2: D[i] no es multiplo de 2^-16 (error %.3g).',errT2);
fprintf('T2 D[i]*2^16 entero, error max = %.2e ............ OK\n',errT2);

%% T3. C = D/32
errT3 = max(abs(C - D/32));
assert(errT3 <= 5.01e-10, 'T3: C no coincide con D/32 (error %.3g).',errT3);
fprintf('T3 C[i] = D[i]/32, error max = %.2e ............. OK\n',errT3);

%% T4. Valores ancla (indice MATLAB = i+1)
[Cmax, iMax] = max(abs(C));
assert(C(1)==0, 'T4: C[0] debe ser 0.');
assert(abs(C(2)-(-0.000000477)) < 1e-15, 'T4: C[1] incorrecto.');
assert(iMax-1 == 256 && abs(Cmax-0.035780907) < 1e-15, ...
    'T4: el maximo debe ser C[256] = 0.035780907.');
fprintf('T4 C[0]=0, C[1]=%.9f, max C[%d]=%.9f ... OK\n', ...
    C(2), iMax-1, Cmax);

%% T5. Simetria del prototipo h
i = (0:511)';
h = C .* (-1).^floor(i/64);
errT5 = max(abs(h(2:512) - h(512:-1:2)));   % h[i] - h[512-i]
assert(errT5 == 0, 'T5: el prototipo no es simetrico (error %.3g).',errT5);
fprintf('T5 Simetria h[i] = h[512-i], error = %.1e ......... OK\n',errT5);

%% T6. Cotejo con tabla independiente (codificador shine, 6 decimales)
errT6 = max(abs(C - Cs));
assert(errT6 <= 5.01e-7, 'T6: discrepancia con shine (%.3g).',errT6);
fprintf('T6 |C - C_shine| max = %.2e (redondeo 5e-7) ..... OK\n',errT6);

%% T7. Respuesta del prototipo (sin toolbox: FFT con relleno de ceros)
fs = 44100;
Nfft = 65536;                        % resolucion fs/Nfft = 0.67 Hz
H = abs(fft(h, Nfft));
H = H(1:Nfft/2+1);
f = (0:Nfft/2)'*fs/Nfft;            % Hz
HdB = 20*log10(max(H/H(1), 1e-12));  % normalizado a la ganancia en DC

kBorde  = Nfft/128 + 1;              % w = pi/64  -> f = fs/128
kRechazo = Nfft/64 + 1;              % w = pi/32  -> f = fs/64
atBorde = HdB(kBorde);
rechazo = max(HdB(kRechazo:end));
assert(abs(atBorde + 3.0103) < 0.1, ...
    'T7: se esperaba -3 dB en pi/64 (obtenido %.3f dB).',atBorde);
assert(rechazo < -90, ...
    'T7: rechazo insuficiente para w >= pi/32 (%.1f dB).',rechazo);
fprintf('T7 |H(pi/64)| = %.3f dB; rechazo w>=pi/32 = %.1f dB  OK\n', ...
    atBorde, rechazo);
fprintf('   (ganancia en DC de h: %.6f)\n', H(1));

%% T8. Cotejo de D con tabla independiente (decodificador PDMP3)
errT8 = max(abs(D - Dp));
assert(errT8 <= 1.01e-9, 'T8: discrepancia de D con PDMP3 (%.3g).',errT8);
fprintf('T8 |D - D_pdmp3| max = %.2e (1 en el 9.o decimal)  OK\n',errT8);

%% Figuras
fig1 = figure('Name','MT417 - Ventana ISO C[i] y prototipo h[n]', ...
    'Position',[100 100 950 600]);
subplot(2,1,1);
plot(i, C, 'b', 'LineWidth', 1); grid on;
xlim([0 511]);
xlabel('Indice i'); ylabel('C[i] (adimensional)');
title('Ventana de analisis C[i] de ISO/IEC 11172-3 (512 coeficientes)');
subplot(2,1,2);
plot(i, h, 'r', 'LineWidth', 1); grid on;
xlim([0 511]);
xlabel('Indice n'); ylabel('h[n] (adimensional)');
title('Prototipo pasa-bajo h[n] = (-1)^{\lfloor n/64 \rfloor} C[n]');

fig2 = figure('Name','MT417 - Respuesta del prototipo', ...
    'Position',[150 150 950 480]);
semilogx(f(2:end), HdB(2:end), 'b', 'LineWidth', 1); hold on;
plot(fs/128, atBorde, 'ro', 'MarkerFaceColor', 'r');
xline(fs/64, 'k--');
grid on;
xlim([10 fs/2]); ylim([-140 5]);
xlabel('Frecuencia (Hz), f_s = 44.1 kHz');
ylabel('|H(f)| / |H(0)| (dB)');
title('Respuesta en magnitud del prototipo h[n] (vista previa de 1(c))');
legend('|H(f)|', sprintf('f_s/128 = %.1f Hz (%.2f dB)', fs/128, atBorde), ...
    sprintf('f_s/64 = %.1f Hz (inicio del rechazo)', fs/64), ...
    'Location','southwest');

saveas(fig1, fullfile(rutaRes,'p1c0_ventana_C_y_h.png'));
saveas(fig2, fullfile(rutaRes,'p1c0_respuesta_prototipo.png'));

%% Guardar resultado de la validacion
% p1b_analisis_tramas.m (siguiente paso) comprobara que exista este archivo antes de
% declarar que usa la ventana ISO validada.
fuente = ['C[i], D[i]: ISO dist10 (tables/enwindow, tables/dewindow); ' ...
    'cotejo: shine commit ab5e352 y PDMP3 commit 2a206a3'];
fechaValidacion = datestr(now, 'yyyy-mm-dd HH:MM');
save(fullfile(rutaRes,'mpeg_C512_validacion.mat'), ...
    'C','D','h','errT2','errT3','errT5','errT6','errT8','atBorde','rechazo', ...
    'fuente','fechaValidacion');

fprintf('\nVENTANA ISO C[i]: 8 PRUEBAS APROBADAS\n');
fprintf('Guardado: datos/resultados/P1_banco_polifasico/mpeg_C512_validacion.mat\n');
fprintf('Siguiente: p1b_analisis_tramas (usara la ventana ISO validada).\n');
