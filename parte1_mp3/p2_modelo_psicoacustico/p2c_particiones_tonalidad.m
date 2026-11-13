%% MT417 - Problema 2(c): particiones, dispersion, tonalidad y SNR requerida
% Autor: Daniel Ramos
% Agrupa energia e impredictibilidad en las 63 particiones, las convoluciona con
% la funcion de dispersion, calcula el indice de tonalidad tb y la SNR exigida.
% Senales: tono de 1 kHz (datos/audio/tono_1k.wav, con ruido bajo) y ruido blanco.
% Se comparan las dos variantes de impredictibilidad del 2(b).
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
variantes = {'dist10','temporal'};

%% Senales (escala de enteros de 16 bits)
[x1k, fsx] = audioread(fullfile(rutaAudio,'tono_1k.wav'));
assert(fsx == fs && size(x1k,2) == 1);
x1k = x1k(1:nGr*576+768) * escala;
rng(417);
xR  = 0.1*escala*randn(nGr*576+768,1);

senales = {x1k, xR};  nombres = {'Tono 1 kHz','Ruido blanco'};
nB = numel(P.largo.numlines);
tbb = zeros(nB,4);  SNR = zeros(nB,4);  cbbV = zeros(nB,4);  eb = zeros(nB,2);
col = 0;
for s = 1:2
    for v = 1:2
        col = col + 1;
        [cw, info] = correr_granulos(senales{s}, variantes{v}, nGr);
        T = mt417_tonalidad(info.energia, cw, P);
        tbb(:,col) = T.tbb;  SNR(:,col) = T.SNR;  cbbV(:,col) = T.cbb;
        if v == 1, eb(:,s) = T.eb; end
    end
end
% columnas: 1 = tono dist10, 2 = tono temporal, 3 = ruido dist10, 4 = ruido temporal

%% Particion del tono y verificacion
bTono = P.largo.particion(round(1000/(fs/1024)) + 1);
fPart = ((P.largo.ini + P.largo.fin)/2 - 1) * fs/1024;      % frecuencia central (Hz)
[~, bPico] = max(eb(:,1));
assert(bPico == bTono, 'La energia del tono no cae en la particion esperada.');

fprintf('===== MT417 - PROBLEMA 2(c): TONALIDAD Y SNR REQUERIDA =====\n');
fprintf('Tono de 1 kHz en la particion %d (base 1), centro %.0f Hz; minval = %.1f dB\n', ...
    bTono, fPart(bTono), P.largo.minval(bTono));
fprintf('\nEn la particion %d:\n', bTono);
fprintf('%-26s %8s %8s %10s\n', 'Caso', 'cbb', 'tbb', 'SNR (dB)');
etiq = {'Tono 1 kHz, dist10','Tono 1 kHz, temporal','Ruido blanco, dist10','Ruido blanco, temporal'};
for col = 1:4
    b = bTono;                                  % misma particion (la de 1 kHz) en los 4 casos
    fprintf('%-26s %8.4f %8.3f %10.2f\n', etiq{col}, cbbV(b,col), tbb(b,col), SNR(b,col));
end
fprintf('\nRuido blanco: mediana de tbb en las 63 particiones = %.3f (dist10), %.3f (temporal)\n', ...
    median(tbb(:,3)), median(tbb(:,4)));
fprintf('Valores: TMN = 29 dB (tono enmascara ruido), NMT = 6 dB (ruido enmascara tono).\n');
fprintf('Con tb = 1 -> SNR = 29 dB; con tb = 0 -> SNR = 6 dB (si minval no es mayor).\n');

%% Figura
fig = figure('Name','P2(c) - tonalidad y SNR','Position',[60 60 1000 650]);
subplot(2,1,1);
semilogx(fPart(2:end), tbb(2:end,1), 'r-o', 'MarkerSize', 3); hold on;
semilogx(fPart(2:end), tbb(2:end,2), 'b-o', 'MarkerSize', 3);
semilogx(fPart(2:end), tbb(2:end,3), 'Color', [0.5 0.5 0.5]);
grid on; ylim([-0.05 1.1]); xlim([40 20000]);
xlabel('Frecuencia central de la particion (Hz)'); ylabel('Indice de tonalidad t_b');
title('Tonalidad por particion');
legend({'Tono 1 kHz, dist10','Tono 1 kHz, temporal','Ruido blanco, dist10'}, 'Location','east');
subplot(2,1,2);
semilogx(fPart(2:end), SNR(2:end,1), 'r-o', 'MarkerSize', 3); hold on;
semilogx(fPart(2:end), SNR(2:end,2), 'b-o', 'MarkerSize', 3);
semilogx(fPart(2:end), P.largo.minval(2:end), 'k--');
grid on; xlim([40 20000]);
xlabel('Frecuencia central de la particion (Hz)'); ylabel('SNR requerida (dB)');
title('SNR requerida por particion (tono de 1 kHz)');
legend({'dist10','temporal','minval'}, 'Location','northwest');
saveas(fig, fullfile(rutaRes,'p2c_tonalidad.png'));
save(fullfile(rutaRes,'p2c_resultados.mat'), 'tbb','SNR','cbbV','fPart','bTono','etiq');
fprintf('\nP2(c) COMPLETADO\n');
