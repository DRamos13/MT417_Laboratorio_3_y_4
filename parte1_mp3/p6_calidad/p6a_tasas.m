%% MT417 - LABORATORIO 3-4 - PROBLEMA 6(a): tamano, compresion y tasa efectiva
% Autor: Daniel Ramos
% Compatible con MATLAB R2021a o superior y con Octave. No usa toolboxes.
%
% Por que se hace: es la medida mas basica de un codec: cuanto ocupa el archivo frente al PCM de 16 bits y si
% la tasa que realmente sale es la pedida (la reserva de bits y el padding no deben cambiar la media).
%
% Codifica las tres senales de prueba (tono_1k, transitorios, musica_densa) a 64, 96, 128 y 192 kbit/s con
% toda la cadena (P1-P5: conmutacion con adelanto y reserva de bits), escribe los .mp3, los DECODIFICA desde
% el archivo y guarda las salidas alineadas para 6(b)-6(d). Es el paso lento del Problema 6.
%
% Pruebas:
%   V1  Todos los archivos se decodifican sin errores
%   V2  Tabla 6(a): bytes, razon de compresion (PCM 16 bits / mp3) y tasa efectiva (8 bytes / duracion)
%   V3  La tasa efectiva (bits / duracion de las tramas) coincide con la nominal (diferencia < 0.5 %)
clc; clear; close all;
tic;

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
rutaMp3 = fullfile(rutaRes, 'mp3');
if ~exist(rutaMp3, 'dir'), mkdir(rutaMp3); end
P = mt417_cargar_psy_data(rutaRef);
V = load(fullfile(raiz, 'datos', 'resultados', 'P1_banco_polifasico', 'mpeg_C512_validacion.mat'), 'C', 'D');
C = V.C(:);  D = V.D(:);
[H, B] = mt417_p4_tablas(rutaRef);
fs = 44100;  retardo = 1057;
senales = {'tono_1k', 'transitorios', 'musica_densa'};
tasas = [64 96 128 192];
fprintf('===== MT417 - PROBLEMA 6(a): TAMANO, COMPRESION Y TASA EFECTIVA =====\n\n');

tab = zeros(numel(senales), numel(tasas), 4);       % bytes, compresion, tasa efectiva, tasa sobre la duracion original
Y = cell(numel(senales), numel(tasas));             % salida decodificada, alineada con x
Zinfo = cell(1, numel(senales));  X = cell(1, numel(senales));
errores = 0;
for s = 1:numel(senales)
    x = audioread(fullfile(rutaAudio, [senales{s} '.wav']));  x = x(:);  X{s} = x;
    G = ceil(numel(x)/576) + 2;
    Z = mt417_codificar_cadena(x, P, C, struct('G', G));
    Zinfo{s} = struct('tipo', Z.tipo, 'xmin', {Z.xmin}, 'G', Z.G);
    dur = numel(x)/fs;
    for r = 1:numel(tasas)
        E = mt417_codificar_senal(Z, tasas(r), H, B, struct('reserva', true));
        bytes = mt417_escribir_mp3(E, H, B);
        nombre = sprintf('%s_%d.mp3', senales{s}, tasas(r));
        f = fopen(fullfile(rutaMp3, nombre), 'w'); fwrite(f, bytes, 'uint8'); fclose(f);
        [y, info] = mt417_decodificar_mp3(bytes, H, B, D);
        errores = errores + info.errores;
        Y{s, r} = y(retardo + (1:numel(x)));
        durT = info.frames*1152/fs;                                     % duracion codificada (tramas enteras)
        tab(s, r, :) = [numel(bytes), dur*fs*2/numel(bytes), 8*numel(bytes)/durT/1000, 8*numel(bytes)/dur/1000];
        fprintf('  %-22s codificado y decodificado (%d tramas, %d errores)\n', nombre, info.frames, info.errores);
    end
end

fprintf('\nV1  Errores de decodificacion en los %d archivos: %d\n', numel(Y), errores);
assert(errores == 0, 'V1: hay errores de decodificacion');
fprintf('\nV2  %-14s %6s %10s %12s %16s %20s\n', 'senal', 'kbit/s', 'bytes', 'compresion', 'tasa efectiva', 'bits / dur. original');
for s = 1:numel(senales)
    for r = 1:numel(tasas)
        fprintf('    %-14s %6d %10d %10.1f:1 %10.2f kbit/s %14.2f kbit/s\n', senales{s}, tasas(r), tab(s,r,1), tab(s,r,2), tab(s,r,3), tab(s,r,4));
    end
end
fprintf('    (tasa efectiva = bits / duracion de las tramas; la ultima columna incluye las tramas de mas que vacian el\n');
fprintf('     retardo de 1057 muestras y completan la ultima trama: pesan mas en el tono, que dura solo 2 s)\n');
dif = 100*abs(squeeze(tab(:,:,3)) ./ repmat(tasas, numel(senales), 1) - 1);
fprintf('\nV3  Diferencia maxima entre tasa efectiva y nominal: %.3f %%\n', max(dif(:)));
assert(max(dif(:)) < 0.5, 'V3: la tasa efectiva no coincide con la nominal');
save(fullfile(rutaRes, 'p6a_resultados.mat'), 'tab', 'Y', 'X', 'Zinfo', 'senales', 'tasas', '-v7');
fprintf('\nGuardado en datos/resultados/P6_calidad/: mp3/*.mp3 y p6a_resultados.mat (usado por p6b-p6e)  (%.0f s)\n', toc);
fprintf('P6(a) COMPLETADO\n');

%% Para sustentar
% - Razon de compresion = (bits del PCM) / (bits del mp3) = 16 bit x 44100 / R: 705.6/64 = 11.0:1, ..., 3.7:1 a 192.
% - La tasa efectiva es la nominal porque cada trama mide 144 R / fs bytes (con padding); la reserva de bits
%   reparte los bits entre tramas pero no cambia el total.
% - Un tono puro necesita muy pocos bits: el codificador rellena con bits de relleno (stuffing) lo que no usa.
