%% MT417 - LABORATORIO 3-4 - PROBLEMA 4(e): seleccion de scfsi (reutilizar factores de escala)
% Autor: Daniel Ramos
% Origen: Problema 4 del grupo (W. G. Taipe), validado contra dist10; adaptado al repositorio de D. Ramos.
% Compatible con MATLAB R2021a o superior y con Octave. No usa toolboxes.
%
% Por que se hace: en MPEG-1 el granulo 1 de una trama puede reutilizar los factores de escala del
% granulo 0 en cuatro grupos de bandas (0-5, 6-10, 11-15, 16-20) si el espectro casi no cambio. Asi no
% se transmiten (scfsi = 1) y se ahorran bits de part2. Solo bloques largos.
%
% Datos: pares de granulos (gr0, gr1) de la MISMA trama que estan entre los 31 granulos de referencia
% de dist10 (datos/referencias/p4_vectores_dist10_ref.txt, 128 kbit/s): xr y xmin de entrada del lazo.
% Es una muestra pequena (solo los pares que dist10 exporto); el resultado sobre tus propias senales
% saldra cuando integres el codificador con tu cadena.
%
% Pruebas:
%   V1  dist10 no activa scfsi en ningun granulo de referencia (3 senales x 4 tasas): hallazgo S
%   V2  Con los indices de dist10 (cruzados) la regla nunca llega a las 6 condiciones
%   V3  Regla pretendida (indices corregidos) sobre los pares disponibles: condiciones y bandas activas
%   V4  Ahorro de bits de part2 que daria scfsi (con el scalefac_compress que eligio dist10 para gr1)
clc; close all; clear;

%% 1. Rutas (sube hasta la carpeta que contiene datos/)
raiz = fileparts(mfilename('fullpath')); if isempty(raiz), raiz = pwd; end
while ~exist(fullfile(raiz, 'datos'), 'dir')
    padre = fileparts(raiz);
    if strcmp(padre, raiz), error('No se encontro la carpeta datos/ en la ruta del script'); end
    raiz = padre;
end
addpath(genpath(fullfile(raiz, 'parte1_mp3', 'funciones')));
rutaRef = fullfile(raiz, 'datos', 'referencias');
rutaRes = fullfile(raiz, 'datos', 'resultados', 'P4_cuantificacion');
if ~exist(rutaRes, 'dir'), mkdir(rutaRes); end
R = mt417_cargar_ref_loop(rutaRef);
nombres = {'tono_1k', 'transitorios', 'musica_densa'};
slen1 = [0 0 0 0 3 1 1 1 2 2 2 3 3 3 4 4]; slen2 = [0 1 2 3 0 1 2 3 1 2 3 1 2 3 2 3];
bandas = [0 6 11 16 21]; nBandas = diff(bandas); usaSlen1 = [true true false false];
fprintf('P4(e): scfsi\n\n');

%% V1. dist10 nunca activa scfsi
nAct = sum(R.G.scfsi(:) ~= 0);
fprintf('V1  dist10: %d de %d granulos de referencia tienen algun scfsi activo (hallazgo S)\n', nAct, numel(R.G.g));
assert(nAct == 0, 'V1: dist10 activo scfsi');

%% Pares (gr0, gr1) de la misma trama disponibles en R.V
sv = [R.V.senal]; gv = [R.V.g];
pares = [];
for k = 1:numel(R.V)
    if mod(gv(k), 2) == 0
        k1 = find(sv == sv(k) & gv == gv(k) + 1, 1);
        if ~isempty(k1), pares(end+1, :) = [k k1]; end %#ok<AGROW>
    end
end
nP = size(pares, 1);
fprintf('    Pares de granulos de una misma trama disponibles: %d\n', nP);

%% V2, V3, V4
tab = zeros(nP, 11);   % senal, trama, bt0, bt1, condDist10, condISO, scfsi(4), ahorro
for p = 1:nP
    a = R.V(pares(p,1)); b = R.V(pares(p,2));
    f0 = mt417_calc_scfsi('features', a.xr, a.xmin_l, a.block_type);
    f1 = mt417_calc_scfsi('features', b.xr, b.xmin_l, b.block_type);
    [~, i10] = mt417_calc_scfsi('regla', f0, f1, struct('modo', 'dist10'));
    [sc, iso] = mt417_calc_scfsi('regla', f0, f1, struct('modo', 'iso'));
    kG = find(R.G.senal == b.senal & R.G.tasa == 128 & R.G.g == b.g, 1);
    comp = R.G.scalefac_compress(kG);
    ah = 0;
    for q = 1:4
        if sc(q)
            sl = slen1(comp + 1); if ~usaSlen1(q), sl = slen2(comp + 1); end
            ah = ah + nBandas(q) * sl;
        end
    end
    tab(p, :) = [a.senal, a.g/2, a.block_type, b.block_type, i10.cond, iso.cond, sc, ah];
end
assert(all(tab(:,5) < 6), 'V2: la regla de dist10 llego a 6');
fprintf('V2  Regla con los indices de dist10: condiciones max = %d de 6 (nunca activa)\n', max(tab(:,5)));
fprintf('\nV3  Regla pretendida (ISO), pares de referencia a 128 kbit/s:\n');
fprintf('    %-13s %6s %8s %10s %10s   %-9s %12s\n', 'senal', 'trama', 'tipos', 'cond dist10', 'cond ISO', 'scfsi', 'ahorro [bit]');
for p = 1:nP
    fprintf('    %-13s %6d %4d,%-3d %10d %10d   %d %d %d %d %12d\n', nombres{tab(p,1)}, tab(p,2), tab(p,3), tab(p,4), ...
        tab(p,5), tab(p,6), tab(p,7:10), tab(p,11));
end
fprintf('\nV4  Ahorro total en estos %d pares: %d bits (de ~%d bits de datos por trama a 128 kbit/s)\n', ...
    nP, sum(tab(:,11)), round(128000*1152/44100));

%% Figura
fig = figure('Name', 'P4e scfsi', 'Position', [60 60 900 380]);
subplot(1,2,1);
bar(1:nP, tab(:, [5 6])); grid on; ylim([0 6.5]);
xlabel('Par de granulos (gr0, gr1)'); ylabel('Condiciones cumplidas (de 6)');
title('Regla de scfsi'); legend({'indices de dist10', 'regla ISO'}, 'Location', 'southoutside');
subplot(1,2,2);
bar(1:nP, tab(:, 11)); grid on;
xlabel('Par de granulos (gr0, gr1)'); ylabel('Bits de part2 ahorrados [bit]'); title('Ahorro con scfsi (regla ISO)');
mt417_p4_sgtitle(fig, 'P4(e): scfsi en los granulos de referencia de dist10');
saveas(fig, fullfile(rutaRes, 'p4e_scfsi.png'));
save(fullfile(rutaRes, 'p4e_resultados.mat'), 'tab', 'pares', 'nombres');
fprintf('\nGuardado en datos/resultados/P4_cuantificacion/: p4e_resultados.mat, p4e_scfsi.png\n');

%% Para sustentar
% - scfsi: si dos granulos consecutivos tienen espectro parecido, piden casi los mismos factores de escala;
%   la norma permite no enviarlos de nuevo en el granulo 1 (solo MPEG-1 y solo bloques largos).
% - La regla de dist10 (calc_scfsi en loop.c) exige 6 condiciones: espectro no nulo en ambos granulos (2),
%   ninguno corto (2), energia total parecida (1) y suma de diferencias de energia por banda < 100 (1).
%   Luego activa cada grupo de bandas si energia y xmin cambian poco en ese grupo.
% - dist10 tiene indices cruzados ([ch][gr] contra [gr][ch]) y en mono nunca llega a 6: no usa scfsi.
% - El ahorro es pequeno porque part2 (factores de escala) es una parte chica de la trama.
% - Si se activa scfsi, el granulo 1 debe cuantificarse con los factores del granulo 0 en esas bandas.
