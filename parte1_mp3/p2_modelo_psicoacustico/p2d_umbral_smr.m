%% MT417 - Problema 2(d): umbral, control de pre-eco y SMR por banda sfb
% Autor: Daniel Ramos
% Calcula nb, el umbral thr con control de pre-eco y la SMR de las 21 bandas de
% factores de escala. Dos pruebas:
%   (1) tono de 1 kHz (datos/audio/tono_1k.wav): umbral y SMR por banda, dos variantes
%   (2) ataque sintetico (ruido tenue -> ruido fuerte): el pre-eco limita el umbral
% Escala interna de dist10: qthr y thr son energias, no dB SPL. Para comparar con
% Tq(f) en dB SPL se necesitaria una calibracion de nivel que el codigo no define.
clc; clear; close all;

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
rutaRes   = fullfile(rutaDatos,'resultados','P2_modelo_psicoacustico');
if ~exist(rutaRes,'dir'), mkdir(rutaRes); end


P = mt417_cargar_psy_data(rutaRef);
fs = 44100;  escala = 32768;  nGr = 16;
nB = numel(P.largo.numlines);  nS = numel(P.sfb_l.bu);
fPart = ((P.largo.ini + P.largo.fin)/2 - 1) * fs/1024;

%% (1) Tono de 1 kHz: umbral y SMR, variantes dist10 y temporal
[x1k, fsx] = audioread(fullfile(rutaAudio,'tono_1k.wav'));
assert(fsx == fs && size(x1k,2) == 1);
x1k = x1k(1:nGr*576+768) * escala;
variantes = {'dist10','temporal'};
U1 = cell(1,2);  T1 = cell(1,2);
for v = 1:2
    savebuf = zeros(1344,1);  stC = [];  stU = [];
    for g = 1:nGr
        savebuf(1:768)    = savebuf(577:1344);
        savebuf(769:1344) = x1k((g-1)*576 + (1:576));
        [cw, info, stC] = mt417_impredictibilidad(savebuf, stC, variantes{v});
        T = mt417_tonalidad(info.energia, cw, P);
        [U, stU] = mt417_umbral(T, P, stU);
    end
    U1{v} = U;  T1{v} = T;
end
assert(numel(U1{1}.thr) == nB && numel(U1{1}.SMR) == nS, 'Dimensiones incorrectas.');
assert(all(U1{1}.thr >= P.largo.qthr(:)), 'thr debe ser >= qthr.');
bTono = P.largo.particion(round(1000/(fs/1024)) + 1);
sbTono = find(P.sfb_l.bu <= bTono & P.sfb_l.bo >= bTono);
[~, sbMax1] = max(U1{1}.SMR);  [~, sbMax2] = max(U1{2}.SMR);

fprintf('===== MT417 - PROBLEMA 2(d): UMBRAL Y SMR =====\n');
fprintf('Dimensiones: %d particiones -> %d bandas sfb\n', nB, nS);
fprintf('\nTono de 1 kHz (particion %d, banda sfb %d):\n', bTono, sbTono(1));
fprintf('  SMR en la banda del tono:  %6.2f dB (dist10)  %6.2f dB (temporal)\n', ...
    U1{1}.SMR(sbTono(1)), U1{2}.SMR(sbTono(1)));
fprintf('  Banda de mayor SMR:        sfb %d (%.2f dB) en dist10; sfb %d (%.2f dB) en temporal\n', ...
    sbMax1, U1{1}.SMR(sbMax1), sbMax2, U1{2}.SMR(sbMax2));
fprintf('  (con tb = 0 la SNR exigida es 6 dB; con tb = 1 es 29 dB: ver 2(c))\n');

%% (2) Ataque sintetico: ruido tenue y luego ruido fuerte
rng(417);
nAt = 14;  gAtaque = 8;
xA = [0.001*escala*randn(gAtaque*576,1); 0.3*escala*randn((nAt-gAtaque)*576+768,1)];
savebuf = zeros(1344,1);  stC = [];  stU = [];
limitadas = zeros(nAt,1);  maxdB = zeros(nAt,1);  thrA = zeros(nB,nAt);  nbA = zeros(nB,nAt);
for g = 1:nAt
    savebuf(1:768)    = savebuf(577:1344);
    savebuf(769:1344) = xA((g-1)*576 + (1:576));
    [cw, info, stC] = mt417_impredictibilidad(savebuf, stC, 'dist10');
    T = mt417_tonalidad(info.energia, cw, P);
    [U, stU] = mt417_umbral(T, P, stU);
    thrA(:,g) = U.thr;  nbA(:,g) = U.nb;
    limitadas(g) = sum(U.thr < U.nb);
    maxdB(g) = max(10*log10(U.nb ./ U.thr));
end
fprintf('\nAtaque sintetico (ruido a partir del granulo %d):\n', gAtaque+1);
fprintf('  granulo | particiones con thr < nb | max 10log10(nb/thr)\n');
for g = (gAtaque-1):(gAtaque+3)
    fprintf('  %7d | %24d | %10.1f dB\n', g, limitadas(g), maxdB(g));
end
fprintf('El control de pre-eco (thr <= 2 nb_1) limita el umbral cuando la energia sube de golpe.\n');

%% Figura
fig = figure('Name','P2(d) - umbral y SMR','Position',[60 60 1000 700]);
subplot(2,1,1);
semilogx(fPart(2:end), 10*log10(T1{1}.eb(2:end)+eps), 'Color', [0.5 0.5 0.5]); hold on;
semilogx(fPart(2:end), 10*log10(U1{1}.thr(2:end)), 'r', 'LineWidth', 1.2);
semilogx(fPart(2:end), 10*log10(U1{2}.thr(2:end)), 'b', 'LineWidth', 1.2);
semilogx(fPart(2:end), 10*log10(P.largo.qthr(2:end)), 'k--');
grid on; xlim([40 20000]);
xlabel('Frecuencia central de la particion (Hz)'); ylabel('Energia (dB, escala interna de dist10)');
title('Tono de 1 kHz: energia por particion, umbral y umbral en silencio');
legend({'Energia e_b','Umbral, dist10','Umbral, temporal','q_{thr} (silencio)'}, 'Location','northeast');
subplot(2,1,2);
bar(1:nS, [U1{1}.SMR U1{2}.SMR]);
grid on; xlim([0.3 nS+0.7]);
xlabel('Banda de factores de escala (1 a 21)'); ylabel('SMR (dB)');
title('Relacion senal a mascara por banda (tono de 1 kHz)');
legend({'dist10','temporal'}, 'Location','northeast');
saveas(fig, fullfile(rutaRes,'p2d_umbral_smr.png'));
save(fullfile(rutaRes,'p2d_resultados.mat'), 'U1','limitadas','maxdB','fPart','bTono','sbTono');
fprintf('\nP2(d) COMPLETADO (xmin pendiente de xr, Problema 3)\n');
