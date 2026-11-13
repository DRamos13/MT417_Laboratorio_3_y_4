%% MT417 - Problema 1(b): entramado y banco de analisis
% Autor: Daniel Ramos
% Trama de 1152 muestras -> 2 granulos de 576 -> matriz de 18 x 32 por granulo.
% Usa la ventana ISO C[i] ya validada (p1b0_validar_ventana_iso.m).
clc; clear; close all;

%% 1. Rutas y datos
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


req = {fullfile(rutaAudio,'tono_1k.wav'), fullfile(rutaRef,'mpeg_C512.txt'), ...
       fullfile(rutaRes,'mpeg_C512_validacion.mat')};
for k = 1:numel(req)
    if ~exist(req{k},'file')
        error('Falta %s. Ejecute antes p0_preparacion y p1b0_validar_ventana_iso.', req{k});
    end
end
fs = 44100;
[x, fsLeido] = audioread(fullfile(rutaAudio,'tono_1k.wav'));
assert(fsLeido == fs && size(x,2) == 1, 'Se requiere WAV mono a 44100 Hz.');
C = load(fullfile(rutaRef,'mpeg_C512.txt')); C = C(:);

%% 2. Entramado y relleno
Noriginal = numel(x);
Ntramas   = ceil(Noriginal/1152);
Nrelleno  = Ntramas*1152 - Noriginal;
x = [x; zeros(Nrelleno,1)];

%% 3. Analisis: S_poly(tiempo, subbanda, granulo, trama)
S_poly = zeros(18,32,2,Ntramas);
estado = [];
for fr = 1:Ntramas
    for gr = 1:2
        inicio = (fr-1)*1152 + (gr-1)*576 + 1;
        [S, estado] = mt417_polyphase_analysis(x(inicio:inicio+575), C, estado);
        S_poly(:,:,gr,fr) = S;
    end
end

%% 4. Prueba independiente: filtrado directo (resultado del 1(a))
% No usa la funcion de analisis para construir la referencia.
i = (0:511)';  m = 0:31;
h = C .* (-1).^floor(i/64);
H = h .* cos((2*m+1) .* (i-16) * pi/64);          % 512 x 32
fifoRef = zeros(512,1);
bloquesPrueba = unique([1 2 18 19 36 37 36*Ntramas]);
errorMax = 0;
for bg = 1:36*Ntramas
    fifoRef = [flipud(x((bg-1)*32 + (1:32))); fifoRef(1:480)];
    if any(bg == bloquesPrueba)
        fr = floor((bg-1)/36) + 1;
        gr = floor(mod(bg-1,36)/18) + 1;
        b  = mod(bg-1,18) + 1;
        errorMax = max(errorMax, max(abs(H.'*fifoRef - reshape(S_poly(b,:,gr,fr),[32,1]))));
    end
end
[Snula,~] = mt417_polyphase_analysis(zeros(576,1), C, []);
assert(all(Snula(:) == 0), 'Fallo la prueba de entrada nula.');
assert(isequal(size(S_poly),[18,32,2,Ntramas]));
assert(errorMax < 1e-9*max(1,max(abs(S_poly(:)))), 'No coincide con el filtrado directo.');

%% 5. Guardar y graficar
save(fullfile(rutaRes,'p1b_salidas.mat'), 'S_poly','fs','Noriginal','Ntramas','Nrelleno');
fig = figure('Name','P1(b) - Salida del banco');
imagesc(0:31, 1:18, S_poly(:,:,1,1));
axis xy; cb = colorbar; ylabel(cb,'S[m] (escala completa = 1)');
xlabel('Indice de subbanda m'); ylabel('Bloque de 32 muestras del granulo 1');
title('Salida del banco de analisis (18 x 32), ventana ISO validada');
saveas(fig, fullfile(rutaRes,'p1b_salida_18x32.png'));

%% 6. Reporte
fprintf('\n=========== PROBLEMA 1(b) ===========\n');
fprintf('Muestras: %d | tramas: %d | relleno: %d\n', Noriginal, Ntramas, Nrelleno);
fprintf('Salida por granulo: %d x %d | FIFO final: %d muestras\n', 18, 32, numel(estado.fifo));
fprintf('Error maximo vs filtrado directo: %.2e\n', errorMax);
fprintf('Prueba de silencio: APROBADA\n');
fprintf('P1(b) COMPLETADO\n');
