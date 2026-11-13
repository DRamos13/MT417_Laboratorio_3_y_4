%% MT417 - LABORATORIO 3-4 - PROBLEMA 5(c): interoperabilidad con un decodificador de referencia
% Autor: Daniel Ramos
% Compatible con MATLAB R2021a o superior y con Octave. No usa toolboxes.
% Requiere los archivos de p5a_formato_flujo.m y ffmpeg en el PATH (Windows: winget install ffmpeg y
% reiniciar MATLAB). ffmpeg se usa SOLO para validar los archivos, no dentro del codec.
%
% Por que se hace: que mi decodificador lea mi archivo no prueba que el archivo cumpla la norma (los dos
% podrian tener el mismo error). Un decodificador independiente lo confirma.
%
% Pruebas:
%   V1  ffmpeg -v error -i archivo.mp3 -f null -   no imprime ningun mensaje (comando del enunciado)
%   V2  La salida de ffmpeg coincide con la de mt417_decodificar_mp3 (se busca el desfase y se mide la SNR
%       entre ambos decodificadores)
clc; clear; close all;

%% 1. Rutas (sube hasta la carpeta que contiene datos/)
raiz = fileparts(mfilename('fullpath')); if isempty(raiz), raiz = pwd; end
while ~exist(fullfile(raiz, 'datos'), 'dir')
    padre = fileparts(raiz);
    if strcmp(padre, raiz), error('No se encontro la carpeta datos/ en la ruta del script'); end
    raiz = padre;
end
addpath(genpath(fullfile(raiz, 'parte1_mp3', 'funciones')));
rutaRef = fullfile(raiz, 'datos', 'referencias');
rutaRes = fullfile(raiz, 'datos', 'resultados', 'P5_flujo');
rutaMp3 = fullfile(rutaRes, 'mp3');
assert(exist(fullfile(rutaRes, 'p5a_resultados.mat'), 'file') == 2, 'Ejecutar antes p5a_formato_flujo.m');
V = load(fullfile(raiz, 'datos', 'resultados', 'P1_banco_polifasico', 'mpeg_C512_validacion.mat'), 'D');
D = V.D(:);
[H, B] = mt417_p4_tablas(rutaRef);
A = load(fullfile(rutaRes, 'p5a_resultados.mat'));  res = A.res;
if ispc, nulo = 'nul'; else, nulo = '/dev/null'; end
fprintf('===== MT417 - PROBLEMA 5(c): INTEROPERABILIDAD =====\n\n');
if system(['ffmpeg -version > ' nulo ' 2>&1']) ~= 0
    fprintf('ffmpeg no esta en el PATH: instalarlo (winget install ffmpeg), reiniciar MATLAB y repetir.\n');
    return;
end
[~, ver] = system('ffmpeg -version');  ver = strtok(ver, sprintf('\n'));
fprintf('Decodificador de referencia: %s\n\n', ver);
fprintf('    %-26s %10s %10s %16s\n', 'archivo', 'mensajes', 'desfase', 'SNR mio vs ffmpeg');
tab = zeros(numel(res), 3);
tmp = [tempname '.raw'];
for k = 1:numel(res)
    arch = fullfile(rutaMp3, res(k).nombre);
    % V1
    [~, msj] = system(sprintf('ffmpeg -v error -i "%s" -f null - 2>&1', arch));
    nMsj = numel(regexp(strtrim(msj), '[^\r\n]+', 'match'));
    % V2: salida de ffmpeg en double
    system(sprintf('ffmpeg -v error -y -i "%s" -f f64le -acodec pcm_f64le "%s" 2>&1', arch, tmp));
    f = fopen(tmp, 'r'); yf = fread(f, Inf, 'double'); fclose(f); delete(tmp);
    f = fopen(arch, 'r'); bytes = fread(f, Inf, 'uint8=>uint8'); fclose(f);
    ym = mt417_decodificar_mp3(bytes, H, B, D);
    % desfase entre decodificadores (busqueda en +-2000 muestras sobre un tramo central)
    mc = (5000 : 5000 + 2*44100).';                                % 2 s para buscar el desfase
    mejor = -Inf; lag = 0;
    for d = -2000:2000
        cc = sum(ym(mc) .* yf(mc + d));
        if cc > mejor, mejor = cc; lag = d; end
    end
    m = (5000 : min(numel(ym), numel(yf) - lag) - 5000).';         % SNR en todo el tramo comun
    e = yf(m + lag) - ym(m);
    snr = 10*log10(sum(ym(m).^2) / sum(e.^2));
    tab(k, :) = [nMsj, lag, snr];
    fprintf('    %-26s %10d %10d %13.1f dB\n', res(k).nombre, nMsj, lag, snr);
    if nMsj > 0, fprintf('      ffmpeg dijo: %s\n', strtrim(msj)); end
end
fprintf('\nV1  Mensajes de ffmpeg (-v error): %d en total\n', sum(tab(:,1)));
fprintf('V2  Salida de ffmpeg frente a la mia: SNR minima %.1f dB (desfase constante: retardo propio del decodificador de ffmpeg)\n', min(tab(:,3)));
save(fullfile(rutaRes, 'p5c_resultados.mat'), 'tab', 'res', 'ver');
fprintf('\nGuardado en datos/resultados/P5_flujo/p5c_resultados.mat\nP5(c) COMPLETADO\n');

%% Para sustentar
% - Si ffmpeg no se queja y su salida coincide con la mia salvo un desfase, el archivo cumple el formato:
%   cabecera, side info, Huffman, reserva y (si existe) CRC estan donde la norma dice.
% - La SNR entre decodificadores no es infinita porque ffmpeg usa otra implementacion numerica (punto
%   flotante de 32 bits y otra sintesis); importa que sea alta, no que sea exacta.
