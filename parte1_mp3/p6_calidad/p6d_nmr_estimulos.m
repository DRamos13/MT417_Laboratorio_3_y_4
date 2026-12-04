%% MT417 - LABORATORIO 3-4 - PROBLEMA 6(d): NMR de los estimulos de la prueba de escucha
% Autor: Daniel Ramos
% Compatible con MATLAB R2021a o superior. Requiere p6a_tasas.m y p6e_comparacion_lame.m.
%
% Por que se hace: se intento predecir el puntaje MUSHRA de cada condicion a partir de la NMR media (6(b)),
% calibrando con la referencia oculta (100) y el ancla de 3.5 kHz. NO funciona: la NMR del ancla resulta del
% mismo orden que la del codec a 64 kbit/s, aunque el ancla (sin nada sobre 3.5 kHz) suena claramente peor.
% La NMR mide el ruido AGREGADO frente a la mascara; si se BORRA una banda ruidosa (castanuelas), el "ruido"
% de esa banda es la propia senal y su NMR es solo su SMR (~6 dB para contenido ruidoso), no un valor grande.
% Conclusion: la NMR no sustituye a la prueba de escucha; este script deja la medicion como evidencia y NO
% produce puntajes.
%   V1  La referencia oculta tiene error nulo (NMR = -Inf)
%   V2  (hallazgo) NMR del ancla frente a la del codec propio a 64 kbit/s en cada fragmento
clc; clear; close all;

%% 1. Rutas y datos
raiz = fileparts(mfilename('fullpath')); if isempty(raiz), raiz = pwd; end
while ~exist(fullfile(raiz, 'datos'), 'dir')
    padre = fileparts(raiz);
    if strcmp(padre, raiz), error('No se encontro la carpeta datos/ en la ruta del script'); end
    raiz = padre;
end
addpath(genpath(fullfile(raiz, 'parte1_mp3', 'funciones')));
rutaRes = fullfile(raiz, 'datos', 'resultados', 'P6_calidad');
rutaRef = fullfile(raiz, 'datos', 'referencias');
A = load(fullfile(rutaRes, 'p6a_resultados.mat'));
L = load(fullfile(rutaRes, 'p6e_resultados.mat'), 'YL');
V = load(fullfile(raiz, 'datos', 'resultados', 'P1_banco_polifasico', 'mpeg_C512_validacion.mat'), 'C');
C = V.C(:);
[~, B] = mt417_p4_tablas(rutaRef);
FS = 44100;
% Mismos fragmentos y condiciones que p6d_escucha_preparar
frag = struct('nombre', {'transitorios', 'musica_densa'}, 't0', {1.9, 2.0}, 't1', {4.9, 7.0});
condiciones = {'ref_oculta', 'ancla_3k5', 'propio_64', 'propio_128', 'lame_64', 'lame_128'};
h = mt417_fir_pasabajo(3500, FS, 255);
r64 = find(A.tasas == 64);  r128 = find(A.tasas == 128);

fprintf('===== MT417 - PROBLEMA 6(d): NMR DE LOS ESTIMULOS (no son puntajes) =====\n\n');
nmr = zeros(numel(frag), 6);
for f = 1:numel(frag)
    s = find(strcmp(A.senales, frag(f).nombre));
    x = A.X{s};  Zi = A.Zinfo{s};
    xl = filter(h, 1, [x; zeros(127, 1)]);  xl = xl(128:end);
    sen = {x, xl, A.Y{s, r64}, A.Y{s, r128}, L.YL{s, r64}, L.YL{s, r128}};
    i0 = round(frag(f).t0*FS) + 1;  i1 = min(round(frag(f).t1*FS), numel(x));
    g = (ceil(i0/576) + 1) : (floor(i1/576) + 1);                   % granulos del fragmento (+-1 granulo)
    g = g(g <= Zi.G);
    for c = 1:6
        e = sen{c}(:) - x(:);
        if all(e == 0), nmr(f, c) = -Inf; continue; end
        XRe = mt417_analizar_xr(e, Zi.tipo, C);
        R = mt417_nmr(XRe(:, g), Zi.xmin(g), Zi.tipo(g), B);
        nmr(f, c) = R.media;
    end
end

assert(all(isinf(nmr(:, 1))), 'V1');
fprintf('V1  Referencia oculta: error nulo (NMR = -Inf): OK\n\n');
fprintf('  %-14s', 'NMR media'); fprintf('%13s', condiciones{:}); fprintf('\n');
for f = 1:numel(frag)
    fprintf('  %-14s', frag(f).nombre); fprintf('%10.1f dB', nmr(f, :)); fprintf('\n');
end
fprintf('\nV2  Ancla frente a propio_64: ');
for f = 1:numel(frag)
    fprintf('%s %.1f / %.1f dB   ', frag(f).nombre, nmr(f, 2), nmr(f, 3));
end
fprintf('\n    La NMR no separa el ancla (claramente peor al oido) del codec a 64 kbit/s: no predice la calidad\n');
fprintf('    percibida cuando se elimina contenido. Por eso 6(d) requiere oyentes reales.\n');
save(fullfile(rutaRes, 'p6d_nmr_estimulos.mat'), 'nmr', 'condiciones', 'frag');
fprintf('\nGuardado en datos/resultados/P6_calidad/p6d_nmr_estimulos.mat\n');
