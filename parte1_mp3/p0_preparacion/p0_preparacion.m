%% MT417 - LABORATORIO 3-4 (2026-II)
% P0: Preparacion del proyecto (Parte I, MPEG-1 Layer III)
% Autor: Daniel Ramos
%
% Que hace este script:
%   1) Ubica la raiz del proyecto y crea las carpetas que pide el enunciado.
%   2) Define los parametros fijos de MPEG-1 Layer III a 44.1 kHz.
%   3) Genera las senales sinteticas de prueba (WAV PCM 16 bits, mono).
%   4) Comprueba la lectura del audio y el entramado en tramas de 1152.
%
% Ubicacion: parte1_mp3/p0_preparacion/ (funciona desde cualquier carpeta).
% Los scripts posteriores solo LEEN datos/; este es el unico que los crea.
clc; clear; close all;

%% 0. Aviso de version (el enunciado exige MATLAB R2021b o superior)
if verLessThan('matlab','9.11')
    warning(['Esta MATLAB es anterior a R2021b. Sirve para desarrollar, ' ...
             'pero el enunciado exige R2021b o superior para la entrega.']);
end

%% 1. Raiz del proyecto y carpetas (estructura exigida por el enunciado)
rutaScript = fileparts(mfilename('fullpath'));
if isempty(rutaScript), rutaScript = pwd; end
% Sube desde parte1_mp3/p0_preparacion/ hasta la carpeta que contiene parte1_mp3/
raiz = rutaScript;
while ~exist(fullfile(raiz,'parte1_mp3'),'dir') && ~strcmp(raiz, fileparts(raiz))
    raiz = fileparts(raiz);
end
if ~exist(fullfile(raiz,'parte1_mp3'),'dir'), raiz = pwd; end

carpetas = {'parte1_mp3','parte2_firmware','hardware','datos','informe'};
for k = 1:numel(carpetas)
    ruta = fullfile(raiz, carpetas{k});
    if ~exist(ruta,'dir'), mkdir(ruta); end
end
rutaDatos = fullfile(raiz,'datos');
rutaAudio = fullfile(rutaDatos,'audio');          % senales WAV de prueba
rutaRef   = fullfile(rutaDatos,'referencias');    % tablas/ventanas ISO y sus fuentes
for c = {rutaAudio, rutaRef}
    if ~exist(c{1},'dir'), mkdir(c{1}); end
end
fprintf('Raiz del proyecto: %s\n', raiz);

%% 2. Parametros de MPEG-1 Layer III a 44.1 kHz
fs         = 44100;   % frecuencia de muestreo [Hz]
Ntrama     = 1152;    % muestras por trama
Ngranulo   = 576;     % muestras por granulo (2 granulos por trama)
Nsubbandas = 32;      % subbandas del banco polifasico
Ntiempos   = 18;      % muestras por subbanda y granulo
assert(Ntrama   == 2*Ngranulo);
assert(Ngranulo == Nsubbandas*Ntiempos);
fprintf('fs = %d Hz | trama = %d | granulo = %d (= %d x %d)\n', ...
        fs, Ntrama, Ngranulo, Nsubbandas, Ntiempos);
fprintf('Duracion de una trama: %.2f ms\n', 1000*Ntrama/fs);

%% 3. Senales sinteticas de prueba
duracion = 2;                          % [s]
n = (0:fs*duracion-1)';
t = n/fs;
rng(417);                              % ruido reproducible

% Prueba 1 del enunciado: tono puro con ruido de fondo bajo
x1k = 0.7*sin(2*pi*1000*t) + 0.0001*randn(size(t));

% Problema 1(d): tonos de 5 kHz y 10.5 kHz, y la suma de los tres
x5k  = 0.7*sin(2*pi*5000*t);
x10k = 0.7*sin(2*pi*10500*t);
xmix = 0.2*sin(2*pi*1000*t) + 0.2*sin(2*pi*5000*t) + 0.2*sin(2*pi*10500*t);

nombres = {'tono_1k.wav','tono_5k.wav','tono_10500.wav','tonos_3.wav'};
senales = {x1k, x5k, x10k, xmix};
for k = 1:numel(nombres)
    assert(max(abs(senales{k})) < 1, 'La senal %s satura.', nombres{k});
    audiowrite(fullfile(rutaAudio,nombres{k}), senales{k}, fs, 'BitsPerSample',16);
end

%% 4. Comprobar lectura y entramado
archivo = fullfile(rutaAudio,'tono_1k.wav');
[x, fsLeido] = audioread(archivo);
info = audioinfo(archivo);
assert(fsLeido == fs);
assert(info.BitsPerSample == 16);
assert(size(x,2) == 1);

nTramas = ceil(numel(x)/Ntrama);
relleno = nTramas*Ntrama - numel(x);
tramas  = reshape([x; zeros(relleno,1)], Ntrama, nTramas);
assert(size(tramas,1) == Ntrama);
fprintf('Muestras: %d | tramas: %d | relleno: %d | matriz de tramas: %d x %d\n', ...
        numel(x), nTramas, relleno, size(tramas,1), size(tramas,2));

%% 5. Figura de verificacion (3 ms del tono)
figure('Name','P0 - Verificacion inicial');
m = 1:round(0.003*fs);
plot(t(m)*1000, x(m), 'b'); grid on;
xlabel('Tiempo (ms)'); ylabel('Amplitud normalizada');
title('Tono de 1 kHz con ruido bajo, WAV PCM 16 bits, fs = 44.1 kHz');

fprintf('\nP0 COMPLETADO. Faltan por conseguir: un fragmento musical denso y uno con transitorios (grabaciones reales).\n');
