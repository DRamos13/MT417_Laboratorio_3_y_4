%% MT417 - LABORATORIO 3-4 - PROBLEMA 6(d): preparacion de la prueba de escucha MUSHRA simplificada
% Autor: Daniel Ramos
% Compatible con MATLAB R2021a o superior y con Octave. No usa toolboxes. Requiere p6a_tasas.m y p6e_comparacion_lame.m.
%
% Por que se hace: la unica forma de saber si el codec SUENA bien es preguntarle a personas. MUSHRA [26] (ITU-R
% BS.1534) usa una referencia abierta, una referencia OCULTA (debe recibir ~100) y un ancla de 3.5 kHz (debe recibir
% poco): asi se calibra la escala y se detectan oyentes poco fiables.
%
% Condiciones por fragmento (6): ref_oculta, ancla_3k5 (FIR de 255 coeficientes), propio_64, propio_128,
% lame_64, lame_128. Fragmentos: transitorios 1.9-4.9 s (incluye el golpe de 2.17 s) y musica_densa 2-7 s.
% Todas alineadas con la original, mismo nivel, rampas de 5 ms.
%   V1  El ancla tiene energia casi nula sobre 4.5 kHz (< -40 dB respecto de la original)
%   V2  La referencia oculta es identica a la original
clc; clear; close all;

%% 1. Rutas (sube hasta la carpeta que contiene datos/)
raiz = fileparts(mfilename('fullpath')); if isempty(raiz), raiz = pwd; end
while ~exist(fullfile(raiz, 'datos'), 'dir')
    padre = fileparts(raiz);
    if strcmp(padre, raiz), error('No se encontro la carpeta datos/ en la ruta del script'); end
    raiz = padre;
end
addpath(genpath(fullfile(raiz, 'parte1_mp3', 'funciones')));
rutaRes = fullfile(raiz, 'datos', 'resultados', 'P6_calidad');
rutaE = fullfile(rutaRes, 'escucha');
if ~exist(rutaE, 'dir'), mkdir(rutaE); end
assert(exist(fullfile(rutaRes, 'p6e_resultados.mat'), 'file') == 2, 'Ejecutar antes p6a_tasas.m y p6e_comparacion_lame.m');
A = load(fullfile(rutaRes, 'p6a_resultados.mat'));
L = load(fullfile(rutaRes, 'p6e_resultados.mat'), 'YL');
FS = 44100;
frag = struct('nombre', {'transitorios', 'musica_densa'}, 't0', {1.9, 2.0}, 't1', {4.9, 7.0});
condiciones = {'ref_oculta', 'ancla_3k5', 'propio_64', 'propio_128', 'lame_64', 'lame_128'};
h = mt417_fir_pasabajo(3500, FS, 255);
r64 = find(A.tasas == 64);  r128 = find(A.tasas == 128);
fprintf('===== MT417 - PROBLEMA 6(d): PREPARACION DE LA PRUEBA DE ESCUCHA =====\n\n');
E = struct('fragmento', {}, 'condiciones', {}, 'x', {});
for f = 1:numel(frag)
    s = find(strcmp(A.senales, frag(f).nombre));
    x = A.X{s};
    xl = filter(h, 1, [x; zeros(127, 1)]);  xl = xl(128:end);
    sen = {x, xl, A.Y{s, r64}, A.Y{s, r128}, L.YL{s, r64}, L.YL{s, r128}};
    i0 = round(frag(f).t0*FS) + 1;  i1 = min(round(frag(f).t1*FS), numel(x));  n = i1 - i0 + 1;
    nr = round(0.005*FS);  rampa = ones(n, 1);  rampa(1:nr) = linspace(0, 1, nr)';  rampa(end-nr+1:end) = linspace(1, 0, nr)';
    M = zeros(n, 6);
    for c = 1:6
        M(:, c) = sen{c}(i0:i1) .* rampa;
        audiowrite(fullfile(rutaE, sprintf('%s_%s.wav', frag(f).nombre, condiciones{c})), max(-1, min(1, M(:, c))), FS);
    end
    nS = floor(n/1024)*1024;  hv = 0.5 - 0.5*cos(2*pi*(0:1023)'/1024);
    X0 = abs(fft(reshape(M(1:nS, 1), 1024, []) .* repmat(hv, 1, nS/1024))).^2;
    X2 = abs(fft(reshape(M(1:nS, 2), 1024, []) .* repmat(hv, 1, nS/1024))).^2;
    kc = ceil(4500/FS*1024) + 1;  rel = 10*log10(sum(sum(X2(kc:512, :))) / sum(sum(X0(kc:512, :))));
    fprintf('  %-13s %.1f s; energia del ancla sobre 4.5 kHz: %.1f dB respecto de la original\n', frag(f).nombre, n/FS, rel);
    assert(rel < -40, 'V1: el ancla conserva agudos');
    assert(isequal(M(:, 1), x(i0:i1) .* rampa), 'V2: la referencia no es la original');
    E(f).fragmento = frag(f).nombre;  E(f).condiciones = condiciones;  E(f).x = M;
end
save(fullfile(rutaE, 'estimulos.mat'), 'E', 'condiciones', 'FS');
fprintf('\nV1  Ancla sin agudos: OK.   V2  Referencia oculta = original: OK\n');
fprintf('Guardado en datos/resultados/P6_calidad/escucha/: estimulos.mat y 12 WAV\n');
fprintf('Siguiente: cada oyente, con audifonos, ejecuta  p6d_escucha_prueba(''Nombre'');  luego p6d_escucha_analisis\n');
fprintf('P6(d) preparacion COMPLETADA\n');
