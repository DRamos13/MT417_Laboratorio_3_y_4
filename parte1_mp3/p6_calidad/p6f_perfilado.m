%% MT417 - LABORATORIO 3-4 - PROBLEMA 6(f): tiempo por bloque y factor de tiempo real
% Autor: Daniel Ramos
% Compatible con MATLAB R2021a o superior y con Octave. No usa toolboxes. Los tiempos dependen de la PC y del
% programa: CORRERLO EN MATLAB (Octave es varias veces mas lento y sus cifras no sirven para el informe).
%
% Por que se hace: saber que parte del codec cuesta mas y si un decodificador podria correr en tiempo real en el
% ESP32 (Parte II). El decodificador no ejecuta el modelo psicoacustico ni los lazos de cuantificacion.
%
% Se codifican y decodifican 5 s de musica_densa a 128 kbit/s:
%   codificador: modelo psicoacustico (FFT, impredictibilidad, umbrales, PE) | banco polifasico | MDCT + mariposas
%                | xmin | lazos + reserva (P4) | escritura del flujo (P5)      -> tic/toc por etapa
%   decodificador: el perfilador (profile) separa mariposas, IMDCT, sintesis polifasica y el resto (lectura de la
%                side info, factores de escala, Huffman y recuantificacion)
% Pruebas:
%   V1  Tiempo por granulo (576 muestras = 13.06 ms de audio) de cada etapa y factor de tiempo real
%       (tiempo de proceso / duracion del audio; < 1 = mas rapido que el tiempo real)
%   V2  Fraccion del tiempo del codificador que el decodificador NO necesita (modelo + lazos)
clc; clear; close all;

%% 1. Rutas (sube hasta la carpeta que contiene datos/)
raiz = fileparts(mfilename('fullpath')); if isempty(raiz), raiz = pwd; end
while ~exist(fullfile(raiz, 'datos'), 'dir')
    padre = fileparts(raiz);
    if strcmp(padre, raiz), error('No se encontro la carpeta datos/ en la ruta del script'); end
    raiz = padre;
end
addpath(genpath(fullfile(raiz, 'parte1_mp3', 'funciones')));
rutaAudio = fullfile(raiz, 'datos', 'audio');
rutaRef = fullfile(raiz, 'datos', 'referencias');
rutaRes = fullfile(raiz, 'datos', 'resultados', 'P6_calidad');
if ~exist(rutaRes, 'dir'), mkdir(rutaRes); end
P = mt417_cargar_psy_data(rutaRef);
V = load(fullfile(raiz, 'datos', 'resultados', 'P1_banco_polifasico', 'mpeg_C512_validacion.mat'), 'C', 'D');
C = V.C(:);  D = V.D(:);
[H, B] = mt417_p4_tablas(rutaRef);
fs = 44100;  kbps = 128;  dur = 5;
x = audioread(fullfile(rutaAudio, 'musica_densa.wav'));  x = x(1:dur*fs);
G = ceil(numel(x)/576) + 2;  G = G + mod(G, 2);  x = [x; zeros(G*576 - numel(x), 1)];
fprintf('===== MT417 - PROBLEMA 6(f): PERFILADO (%d s de musica_densa, %d kbit/s, %d granulos) =====\n', dur, kbps, G);
if exist('OCTAVE_VERSION', 'builtin'), fprintf('AVISO: corriendo en Octave; los tiempos no son representativos de MATLAB.\n'); end

%% 2. Codificador por etapas (misma secuencia que mt417_codificar_cadena con adelanto 1)
t = zeros(1, 6);   % psico, polifasico, mdct, xmin, lazos, escritura
savebuf = zeros(1344,1);  stC = [];  stU = [];  tipoOld = 0;  stA = [];  stM = [];
xa = [x; zeros(576,1)];  pe = zeros(1, G+1);  rl = zeros(21, G+1);  rs = zeros(12, 3, G+1);
Z = struct('G', G, 'tipo', zeros(1,G), 'pe', zeros(1,G), 'xr', zeros(576,G));  Z.xmin = cell(1, G);
t0 = tic;
for g = 1:G+1
    savebuf(1:768) = savebuf(577:1344);  savebuf(769:1344) = xa((g-1)*576 + (1:576)) * 32768;
    [cw, info, stC] = mt417_impredictibilidad(savebuf, stC, 'dist10');
    T = mt417_tonalidad(info.energia, cw, P);  [U, stU] = mt417_umbral(T, P, stU);
    Us = mt417_umbral_corto(info.energia_s, P);
    pe(g) = mt417_pe(T.eb, U.thr, P);  rl(:, g) = U.ratio(:);  rs(:, :, g) = Us.ratio;
end
t(1) = toc(t0);
for g = 1:G
    k = g + 1;  [tp, tipoOld] = mt417_conmutacion(pe(k), tipoOld, 1800);  Z.tipo(g) = tp;  Z.pe(g) = pe(k);
    t0 = tic;  [S, stA] = mt417_polyphase_analysis(x((g-1)*576 + (1:576)), C, stA);  t(2) = t(2) + toc(t0);
    t0 = tic;  [X, stM] = mt417_mdct_hibrida(S, tp, stM);  X = mt417_antialias(X, tp, false);  t(3) = t(3) + toc(t0);
    Z.xr(:, g) = X(:);
    t0 = tic;  Z.xmin{g} = mt417_calc_xmin(X(:), rl(:, k), rs(:, :, k), tp, B);  t(4) = t(4) + toc(t0);
end
t0 = tic;  E = mt417_codificar_senal(Z, kbps, H, B);  t(5) = toc(t0);
t0 = tic;  bytes = mt417_escribir_mp3(E, H, B);  t(6) = toc(t0);

%% 3. Decodificador con el perfilador
profile clear; profile on;
t0 = tic;  [pcm, infoD] = mt417_decodificar_mp3(bytes, H, B, D);  tDec = toc(t0);
profile off;  pinfo = profile('info');  FT = pinfo.FunctionTable;
tf = @(nombre) sum([FT(strcmp({FT.FunctionName}, nombre)).TotalTime]);
tAA = tf('mt417_antialias');  tIM = tf('mt417_imdct_hibrida');  tSI = tf('mt417_polyphase_synthesis');
td = [tDec - tAA - tIM - tSI, tAA, tIM, tSI];    % resto, mariposas, IMDCT, sintesis
td = td * tDec / sum(td);                        % el perfilador agrega su propio costo: se escala al tiempo medido

%% V1, V2
durA = G*576/fs;  msG = @(v) 1000*v/G;
etE = {'modelo psicoacustico', 'banco polifasico', 'MDCT + mariposas', 'xmin', 'lazos + reserva', 'escritura del flujo'};
etD = {'side info + Huffman + recuant.', 'mariposas inversas', 'IMDCT + solape', 'sintesis polifasica'};
fprintf('\nV1  Codificador: %.2f s para %.2f s de audio -> factor de tiempo real %.2f\n', sum(t), durA, sum(t)/durA);
for k = 1:6, fprintf('      %-30s %7.2f ms/granulo (%4.1f %%)\n', etE{k}, msG(t(k)), 100*t(k)/sum(t)); end
fprintf('    Decodificador: %.2f s -> factor de tiempo real %.2f (granulo de audio = %.2f ms)\n', tDec, tDec/durA, 1000*576/fs);
for k = 1:4, fprintf('      %-30s %7.2f ms/granulo (%4.1f %%)\n', etD{k}, msG(td(k)), 100*td(k)/tDec); end
fprintf('V2  Modelo + lazos = %.1f %% del codificador; el decodificador es %.1f veces mas rapido que el codificador\n', ...
    100*(t(1) + t(5))/sum(t), sum(t)/tDec);
assert(infoD.errores == 0, 'el flujo no se decodifico bien');

fig = figure('Name', 'P6f perfilado', 'Position', [60 60 1000 420]);
subplot(1, 2, 1); bar(msG(t)); grid on; set(gca, 'XTick', 1:6, 'XTickLabel', {'psico', 'polif.', 'MDCT', 'xmin', 'lazos', 'escrit.'});
ylabel('Tiempo por granulo [ms]'); title(sprintf('Codificador (FTR = %.2f)', sum(t)/durA));
hold on; plot([0.5 6.5], [1 1]*1000*576/fs, 'r--'); legend({'etapa', 'duracion del granulo (13.06 ms)'}, 'Location', 'southoutside');
subplot(1, 2, 2); bar(msG(td)); grid on; set(gca, 'XTick', 1:4, 'XTickLabel', {'SI+Huff+recuant', 'alias', 'IMDCT', 'sintesis'});
ylabel('Tiempo por granulo [ms]'); title(sprintf('Decodificador (FTR = %.2f)', tDec/durA));
hold on; plot([0.5 4.5], [1 1]*1000*576/fs, 'r--'); legend({'etapa', 'duracion del granulo (13.06 ms)'}, 'Location', 'southoutside');
saveas(fig, fullfile(rutaRes, 'p6f_perfilado.png'));
save(fullfile(rutaRes, 'p6f_resultados.mat'), 't', 'td', 'tDec', 'durA', 'etE', 'etD');
fprintf('\nGuardado en datos/resultados/P6_calidad/: p6f_resultados.mat, p6f_perfilado.png\nP6(f) COMPLETADO\n');

%% Para sustentar
% - Factor de tiempo real (FTR) = tiempo de proceso / duracion del audio. FTR < 1: alcanza para tiempo real.
% - El codificador gasta casi todo en el modelo psicoacustico (FFT de 1024 y 3 de 256 por granulo) y en los lazos
%   (cuantificar y contar bits de Huffman muchas veces por granulo). El decodificador no hace nada de eso: lee la
%   side info, decodifica Huffman una vez, recuantifica y sintetiza.
% - ESP32 (240 MHz, sin FPU de doble precision): un decodificador en punto fijo (Helix) necesita unos pocos ms por
%   granulo de 13 ms, asi que reproducir MP3 en tiempo real es viable; CODIFICAR con modelo y lazos, no.
% - MATLAB interpreta el codigo: un decodificador en C es uno o dos ordenes de magnitud mas rapido.
