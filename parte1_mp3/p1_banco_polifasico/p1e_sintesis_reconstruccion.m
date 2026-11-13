%% MT417 - Laboratorio 3-4 - Problema 1(e)
% Autor: Daniel Ramos
% Banco de sintesis de la norma, reconstruccion SIN cuantificar, retardo
% total analisis-sintesis por correlacion cruzada y SNR de reconstruccion.
% Compatible con MATLAB R2021a o superior. No usa toolboxes (la correlacion
% cruzada y el espectro se calculan con fft).
%
% Cadena: x -> mt417_polyphase_analysis (C ISO) -> S (18x32 por granulo)
%           -> mt417_polyphase_synthesis (D ISO) -> y
%
% Senales de prueba:
%   tono_1k.wav, tonos_3.wav  (de datos/audio/, generadas por p0_preparacion.m)
%   ruido blanco y barrido logaritmico 20 Hz - 20 kHz, generados EN MEMORIA
%   (no se escriben WAV) para excitar todas las frecuencias.
%
% Tratamiento del final de la senal (advertencia M): se rellena hasta un
% numero entero de tramas MAS una trama extra de ceros, para que las
% muestras finales salgan del banco a pesar del retardo.

clc; clear; close all;

%% 1. Rutas y ventanas validadas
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

archivoVal = fullfile(rutaRes,'mpeg_C512_validacion.mat');
if ~exist(archivoVal,'file')
    error('Falta datos/resultados/P1_banco_polifasico/mpeg_C512_validacion.mat. Ejecute p1b0_validar_ventana_iso.m.');
end
V = load(archivoVal,'C','D');
C = V.C(:);
D = V.D(:);

fs = 44100;

%% 2. Senales de prueba
senales = struct('nombre',{},'x',{});
for nombreWav = {'tono_1k.wav','tonos_3.wav'}
    ruta = fullfile(rutaAudio,nombreWav{1});
    if ~exist(ruta,'file')
        error('Falta datos/audio/%s. Ejecute p0_preparacion.m.', nombreWav{1});
    end
    [x, fsx] = audioread(ruta);
    assert(fsx == fs && size(x,2) == 1, 'Se requiere WAV mono a 44.1 kHz.');
    senales(end+1) = struct('nombre', erase(nombreWav{1},'.wav'), 'x', x); %#ok<SAGROW>
end
Nm = 2*fs;                          % 2 s, igual que los WAV
t  = (0:Nm-1)'/fs;
rng(417);
senales(end+1) = struct('nombre','ruido_blanco', 'x', 0.3*randn(Nm,1));
f1 = 20; f2 = 20000; T = Nm/fs; K = log(f2/f1);
senales(end+1) = struct('nombre','barrido_20Hz_20kHz', ...
    'x', 0.5*sin(2*pi*f1*T/K*(exp(t/T*K)-1)));

%% 3. Analisis + sintesis, retardo y SNR
nS = numel(senales);
retardo = zeros(nS,1);  snrdB = zeros(nS,1);
ganancia = zeros(nS,1); errMaxLSB = zeros(nS,1);
corrNorm = cell(nS,1);  yAlineada = cell(nS,1);
maxLag = 2000;

for s = 1:nS
    x = senales(s).x(:);
    N = numel(x);
    nTramas = ceil(N/1152) + 1;                 % +1 trama para vaciar el retardo
    xp = [x; zeros(nTramas*1152 - N,1)];

    y = zeros(size(xp));
    estA = []; estS = [];
    for g = 1:2*nTramas
        idx = (g-1)*576 + (1:576);
        [Sg, estA] = mt417_polyphase_analysis(xp(idx), C, estA);
        [y(idx), estS] = mt417_polyphase_synthesis(Sg, D, estS);
    end

    % Correlacion cruzada r[l] = sum_n y[n+l] x[n], l = 0..maxLag (via FFT)
    L = 2^nextpow2(numel(y) + N);
    r = real(ifft(fft(y,L) .* conj(fft(x,L))));
    r = r(1:maxLag+1);
    [~, iMax] = max(r);
    d = iMax - 1;                               % retardo en muestras
    corrNorm{s} = r / max(abs(r));

    ya = y(d+1 : d+N);                          % salida compensada
    e  = ya - x;
    retardo(s)   = d;
    snrdB(s)     = 10*log10(sum(x.^2) / sum(e.^2));
    ganancia(s)  = (x.'*ya) / (x.'*x);
    errMaxLSB(s) = max(abs(e)) * 32768;         % en LSB de 16 bits
    yAlineada{s} = ya;
end

assert(all(retardo == retardo(1)), 'El retardo depende de la senal.');
assert(all(snrdB > 70), 'SNR de reconstruccion menor que 70 dB.');
assert(all(abs(ganancia-1) < 1e-3), 'La ganancia de la cadena no es 1.');

%% 4. Espectro de senal y error para ruido blanco (Welch manual, Hann 4096)
iR = find(strcmp({senales.nombre},'ruido_blanco'));  % se usa tambien en las figuras
[Px, fW] = mt417_psd_welch(senales(iR).x(:), fs, 4096);
[Pe, ~ ] = mt417_psd_welch(yAlineada{iR} - senales(iR).x(:), fs, 4096);

%% 5. Figuras
d = retardo(1);
% Solo se grafican las senales de banda ancha: la correlacion
% de un tono puro es periodica (periodo fs/f0 muestras) y tiene muchos picos
% casi iguales, lo que hacia ilegible la figura. Para los tonos el retardo
% se reporta en la tabla de la consola.
iR = find(strcmp({senales.nombre},'ruido_blanco'));
iB = find(strcmp({senales.nombre},'barrido_20Hz_20kHz'));
fig1 = figure('Name','MT417 - P1(e) correlacion cruzada','Position',[60 60 1000 650]);
subplot(2,1,1);
plot(0:maxLag, corrNorm{iR}, 'b', 'LineWidth', 1); hold on;
plot(0:maxLag, corrNorm{iB}, 'm--', 'LineWidth', 1);
xline(d, 'g-', 'LineWidth', 1.2);
grid on; xlim([0 maxLag]);
xlabel('Retardo l (muestras)');
ylabel('r_{yx}[l] normalizada');
title(sprintf('Correlacion cruzada salida-entrada: maximo unico en l = %d muestras (%.3f ms)', ...
    d, 1000*d/fs));
legend({'Ruido blanco','Barrido 20 Hz - 20 kHz',sprintf('l = %d', d)}, 'Location','northeast');
subplot(2,1,2);
lz = (d-20):(d+20);
stem(lz, corrNorm{iR}(lz+1), 'b', 'filled', 'MarkerSize', 3); hold on;
stem(d, corrNorm{iR}(d+1), 'r', 'filled');
grid on; xlim([lz(1) lz(end)]);
xlabel('Retardo l (muestras)');
ylabel('r_{yx}[l] normalizada');
title('Detalle alrededor del maximo (ruido blanco)');
legend({'r_{yx}[l]', sprintf('Maximo: l = %d', d)}, 'Location','northeast');

nZ = round(0.5*fs) + (1:round(0.005*fs));     % 5 ms a partir de 0.5 s
fig2 = figure('Name','MT417 - P1(e) reconstruccion','Position',[90 90 1000 600]);
subplot(2,1,1);
plot(1000*nZ/fs, senales(iB).x(nZ), 'b', 'LineWidth', 1.5); hold on;
plot(1000*nZ/fs, yAlineada{iB}(nZ), 'r--', 'LineWidth', 1.2);
grid on; xlim(1000*[nZ(1) nZ(end)]/fs);
xlabel('Tiempo (ms)'); ylabel('Amplitud (escala completa = 1)');
title(sprintf('Barrido: entrada y salida compensada en %d muestras', d));
legend('x[n] entrada','y[n+d] salida','Location','southwest');
subplot(2,1,2);
eB = (yAlineada{iB} - senales(iB).x) * 32768;
plot((0:numel(eB)-1)/fs, eB, 'k');
grid on;
xlabel('Tiempo (s)'); ylabel('Error (LSB de 16 bits)');
title(sprintf('Error de reconstruccion del barrido: SNR = %.2f dB, max = %.2f LSB', ...
    snrdB(iB), errMaxLSB(iB)));
legend('y[n+d] - x[n]','Location','southwest');

fig3 = figure('Name','MT417 - P1(e) espectro del error','Position',[120 120 1000 450]);
semilogx(fW(2:end), 10*log10(Px(2:end)), 'b', 'LineWidth', 1.2); hold on;
semilogx(fW(2:end), 10*log10(Pe(2:end)), 'r', 'LineWidth', 1);
grid on; xlim([20 fs/2]);
xlabel('Frecuencia (Hz)');
ylabel('DEP (dB/Hz)');
title(sprintf('Ruido blanco: senal y error de reconstruccion (SNR = %.2f dB)', snrdB(iR)));
legend('Senal x[n]','Error y[n+d]-x[n]','Location','east');

saveas(fig1, fullfile(rutaRes,'p1e_correlacion_retardo.png'));
saveas(fig2, fullfile(rutaRes,'p1e_reconstruccion_barrido.png'));
saveas(fig3, fullfile(rutaRes,'p1e_espectro_error.png'));

nombres = {senales.nombre};
save(fullfile(rutaRes,'p1e_resultados.mat'), 'nombres','retardo','snrdB', ...
    'ganancia','errMaxLSB','fs');

%% 6. Reporte
fprintf('===== MT417 - PROBLEMA 1(e): ANALISIS + SINTESIS ISO SIN CUANTIFICAR =====\n');
fprintf('%-20s %10s %10s %12s %14s\n','Senal','Retardo','SNR (dB)','Ganancia','Error max (LSB)');
for s = 1:nS
    fprintf('%-20s %10d %10.2f %12.6f %14.2f\n', senales(s).nombre, ...
        retardo(s), snrdB(s), ganancia(s), errMaxLSB(s));
end
fprintf('\nRetardo total analisis-sintesis: %d muestras = %.3f ms a %d Hz\n', ...
    d, 1000*d/fs, fs);
fprintf('Ganancia de la cadena: 1 (la escala D = 32 C de la norma compensa el\n');
fprintf('diezmado por 32).\n');
fprintf('La reconstruccion NO es exacta (SNR finita): el banco es pseudo-QMF;\n');
fprintf('la cancelacion del alias entre subbandas vecinas es aproximada.\n');
fprintf('\nPROBLEMA 1(e): MEDICIONES COMPLETADAS\n');
