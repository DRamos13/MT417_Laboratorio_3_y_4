%% MT417 - Problema 2(b): FFT con ventana de Hann e impredictibilidad
% Autor: Daniel Ramos
% Usa mt417_impredictibilidad (ecuacion (4); esquema de Layer III de dist10).
% Compara dos variantes de la prediccion en las lineas 6..205:
%   'dist10'   : predice el bloque corto 1 con los bloques 0 y 2 (como el codigo)
%   'temporal' : predice el bloque 2 con los bloques 1 y 0 (orden temporal)
% Pruebas: (1) tono estacionario; (2) barrido de frecuencia; (3) ruido blanco.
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


fs = 44100;
escala = 32768;                          % dist10 trabaja con enteros de 16 bits
nGr = 16;                                % granulos por prueba (calentamiento incluido)
variantes = {'dist10','temporal'};
lineaHz = fs/1024;                       % separacion de lineas de la FFT larga

%% Auxiliar: pasa una senal por los granulos y devuelve cw del ultimo (correr_granulos)
correr = @(x, v) correr_granulos(x, v, nGr);

%% 1. Tono estacionario de 1 kHz
f0 = 1000;
n  = (0:(nGr*576+768)-1)';
xT = 0.5*escala*sin(2*pi*f0*n/fs);
lineaPico = round(f0/lineaHz);           % linea larga del pico (base 0)
cTono = zeros(513,2);
for v = 1:2
    cTono(:,v) = correr(xT, variantes{v});
end

%% 2. Barrido de frecuencia: c en la linea del pico, ambas variantes
fBarrido = (300:25:3000)';
cBarrido = zeros(numel(fBarrido),2);
for q = 1:numel(fBarrido)
    xq = 0.5*escala*sin(2*pi*fBarrido(q)*n/fs);
    lp = round(fBarrido(q)/lineaHz);
    for v = 1:2
        c = correr(xq, variantes{v});
        cBarrido(q,v) = c(lp+1);
    end
end
teoria = abs(sin(3*pi*fBarrido*128/fs));     % |sin(3 pi f 128/fs)|

%% 3. Ruido blanco (componentes de fase aleatoria)
rng(417);
xR = 0.1*escala*randn(nGr*576+768,1);
cRuido = zeros(513,2);
for v = 1:2
    cRuido(:,v) = correr(xR, variantes{v});
end
lineas = (0:512)';
rango  = lineas >= 6 & lineas <= 205;

%% Reporte
fprintf('===== MT417 - PROBLEMA 2(b): IMPREDICTIBILIDAD =====\n');
fprintf('Separacion de lineas: FFT larga %.2f Hz, FFT corta %.2f Hz\n', lineaHz, fs/256);
fprintf('Rangos (Layer III): lineas 0-5 (0-%.0f Hz) FFT larga; 6-205 (%.0f-%.0f Hz) FFT corta;\n', ...
    5*lineaHz, 6*lineaHz, 205*lineaHz);
fprintf('                    lineas >= 206 (>= %.0f Hz): c = 0.4\n\n', 206*lineaHz);
fprintf('Tono de %d Hz (linea %d): c en el pico\n', f0, lineaPico);
fprintf('   dist10   : %.3f   (teoria |sin(3 pi f 128/fs)| = %.3f)\n', ...
    cTono(lineaPico+1,1), abs(sin(3*pi*f0*128/fs)));
fprintf('   temporal : %.4f\n\n', cTono(lineaPico+1,2));
fprintf('Barrido 300-3000 Hz, c en el pico:\n');
fprintf('   dist10   : de %.3f a %.3f; max |c - teoria| = %.3f\n', ...
    min(cBarrido(:,1)), max(cBarrido(:,1)), max(abs(cBarrido(:,1)-teoria)));
fprintf('   temporal : de %.4f a %.4f\n\n', min(cBarrido(:,2)), max(cBarrido(:,2)));
fprintf('Ruido blanco, lineas 6-205: mediana de c = %.3f (dist10), %.3f (temporal)\n', ...
    median(cRuido(rango,1)), median(cRuido(rango,2)));
fprintf('Ruido blanco, fraccion de lineas con c >= 0.5: %.0f %% (dist10)\n', ...
    100*mean(cRuido(rango,1) >= 0.5));
tb = -0.299 - 0.43*log(0.4);
fprintf('\nCon c = 0.4 el indice de tonalidad vale tb = %.3f (casi ruido).\n', tb);

%% Figuras
fig1 = figure('Name','P2(b) - c por linea','Position',[60 60 1000 650]);
subplot(2,1,1);
plot(lineas*lineaHz, cTono(:,1), 'r', 'LineWidth', 1); hold on;
plot(lineas*lineaHz, cTono(:,2), 'b', 'LineWidth', 1);
plot(lineas*lineaHz, cRuido(:,1), 'Color', [0.5 0.5 0.5]);
grid on; xlim([0 12000]); ylim([-0.05 2.1]);
xlabel('Frecuencia (Hz)'); ylabel('Impredictibilidad c');
title('c por linea: tono de 1 kHz (dist10 y temporal) y ruido blanco (dist10)');
legend({'Tono 1 kHz, dist10','Tono 1 kHz, temporal','Ruido blanco, dist10'}, 'Location','northeast');
subplot(2,1,2);
plot(fBarrido, cBarrido(:,1), 'r', 'LineWidth', 1.2); hold on;
plot(fBarrido, teoria, 'k--', 'LineWidth', 1);
plot(fBarrido, cBarrido(:,2), 'b', 'LineWidth', 1.2);
grid on; xlim([300 3000]); ylim([-0.05 1.1]);
xlabel('Frecuencia del tono (Hz)'); ylabel('c en la linea del pico');
title('Estacionario: c depende de la frecuencia con dist10 y es ~0 en orden temporal');
legend({'dist10','|sin(3\pi f \cdot 128/f_s)|','temporal'}, 'Location','northeast');
saveas(fig1, fullfile(rutaRes,'p2b_impredictibilidad.png'));

save(fullfile(rutaRes,'p2b_resultados.mat'), 'fBarrido','cBarrido','teoria', ...
     'cTono','cRuido','f0','lineaPico','fs');
fprintf('\nP2(b) COMPLETADO\n');

