%% MT417 - LABORATORIO 3-4 - PROBLEMA 4(b): busqueda del global_gain, lazo interno (P4-3)
% Autor: Daniel Ramos
% Origen: Problema 4 del grupo (W. G. Taipe), validado contra dist10; adaptado al repositorio de D. Ramos.
% Compatible con MATLAB R2021a o superior. No usa toolboxes.
%
% Lazo interno de Layer III: para un conjunto fijo de factores de escala, el paso mas fino
% (global_gain mas pequeno) cuyo codigo de Huffman cabe en los bits disponibles. dist10 lo hace en
% tres etapas: quantanf_init (paso inicial por planitud espectral), bin_search_StepSize (solo en la
% iteracion 1 del lazo externo) y inner_loop (sube el paso de 1 en 1 hasta que cabe).
%
% Archivos nuevos: mt417_quantanf.m, mt417_busqueda_binaria.m, mt417_inner_loop.m.
% Referencias: datos/p4_loop_dist10_ref.txt (quantanf, step_tras_binaria, n_binaria, n_inner,
% global_gain) y datos/p4_vectores_dist10_ref.txt (xr, max_bits de 31 granulos a 128 kbit/s).
%
% Pruebas:
%   V1  quantanf_init: el paso inicial coincide con dist10 en los 31 granulos
%   V2  bin_search_StepSize: paso que deja y numero de pruebas = dist10 (31 de 31)
%   V3  inner_loop: en los granulos donde el lazo externo da una sola vuelta (n_outer = 1), el paso
%       final (global_gain - 210), el numero de cuantificaciones (n_inner) y ix son los de dist10
%   V4  Monotonia: los bits no aumentan al subir el paso (supuesto de la busqueda binaria)
%   V5  Hallazgo U: la busqueda binaria de dist10 puede dejar el paso por encima del minimo
%       posible; costo (pruebas) de: lineal desde quantanf, dist10 (binaria + lineal) y biseccion
%       exacta del intervalo [quantanf, 200]
clc; close all; clear;

%% 1. Rutas (sube hasta la carpeta que contiene datos/)
raiz = fileparts(mfilename('fullpath')); if isempty(raiz), raiz = pwd; end
while ~exist(fullfile(raiz, 'datos'), 'dir')
    padre = fileparts(raiz);
    if strcmp(padre, raiz), error('No se encontro la carpeta datos/ en la ruta del script'); end
    raiz = padre;
end
addpath(genpath(fullfile(raiz, 'parte1_mp3', 'funciones')));
rutaAudio = fullfile(raiz, 'datos', 'audio');                                  %#ok<NASGU>
rutaRef = fullfile(raiz, 'datos', 'referencias');
rutaRes = fullfile(raiz, 'datos', 'resultados', 'P4_cuantificacion');
if ~exist(rutaRes, 'dir'), mkdir(rutaRes); end
H = mt417_cargar_huffman(rutaRef); B = mt417_cargar_sfb(rutaRef);
R = mt417_cargar_ref_loop(rutaRef); G = R.G; nV = numel(R.V);
cfg = struct('orden_count1', 'dist10');          % para cotejar con dist10 (hallazgo R)
fprintf('P4(b): busqueda del global_gain\n\n');

%% V1-V3. Cotejo con dist10
q0 = zeros(nV,1); pB = zeros(nV,1); nB = zeros(nV,1); tipos = zeros(nV,1); fila = zeros(nV,1);
okQ = false(nV,1); okB = false(nV,1);
pI = nan(nV,1); nI = nan(nV,1); okI = false(nV,1); unaVuelta = false(nV,1);
pIter1 = zeros(nV,1); nIter1 = zeros(nV,1); maxb = zeros(nV,1);
for i = 1:nV
    v = R.V(i); j = find(G.senal == v.senal & G.tasa == v.tasa & G.g == v.g, 1);
    fila(i) = j; tipos(i) = G.block_type(j); maxb(i) = v.max_bits;
    assert(G.max_bits(j) == v.max_bits, 'max_bits de R.V y R.G difieren');
    q0(i) = mt417_quantanf(v.xr);
    okQ(i) = (q0(i) == G.quantanf(j));
    [pB(i), nB(i)] = mt417_busqueda_binaria(v.xr, v.max_bits, q0(i), tipos(i), H, B, cfg);
    okB(i) = (pB(i) == G.step_binaria(j)) && (nB(i) == G.n_binaria(j));
    [pIter1(i), ixI, ~, nIter1(i)] = mt417_inner_loop(v.xr, v.max_bits, pB(i), tipos(i), H, B, cfg);
    if G.n_outer(j) == 1
        unaVuelta(i) = true;
        pI(i) = pIter1(i); nI(i) = nIter1(i);
        okI(i) = (pI(i) == G.global_gain(j) - 210) && (nI(i) == G.n_inner(j)) && isequal(ixI, v.ix);
    end
end
fprintf('V1  quantanf_init: %d de %d granulos igual a dist10 (rango %d a %d)\n', sum(okQ), nV, min(q0), max(q0));
assert(all(okQ), 'V1');
fprintf('V2  bin_search_StepSize: paso y numero de pruebas iguales a dist10 en %d de %d (pruebas: %d a %d, media %.1f)\n', ...
    sum(okB), nV, min(nB), max(nB), mean(nB));
assert(all(okB), 'V2');
fprintf('V3  inner_loop (n_outer = 1, %d granulos): paso final, n_inner e ix iguales a dist10 en %d\n', sum(unaVuelta), sum(okI));
assert(all(okI(unaVuelta)), 'V3');
fprintf('    (en los demas el lazo externo da varias vueltas: se coteja entero en P4-4)\n\n');

%% V4-V5. Monotonia, minimo exacto y costo
pMin = zeros(nV,1); llamBis = zeros(nV,1); violaciones = 0; probados = 0;
for i = 1:nV
    v = R.V(i); bt = tipos(i);
    f = @(p) mt417_p4b_bits_paso(v.xr, p, bt, H, B, cfg);
    % biseccion exacta: menor p en [q0, 200] con bits(p) <= max_bits (bits(200) = 0)
    lo = q0(i); hi = 200; n = 0;
    if f(lo) <= v.max_bits, hi = lo; n = n + 1; else
        n = n + 1;
        while hi - lo > 1
            mid = floor((lo + hi) / 2); n = n + 1;
            if f(mid) <= v.max_bits, hi = mid; else, lo = mid; end
        end
    end
    pMin(i) = hi; llamBis(i) = n;
    % monotonia local alrededor del minimo (no crecimiento al subir el paso)
    w = (pMin(i)-4):(pMin(i)+4); b = arrayfun(f, w);
    violaciones = violaciones + sum(diff(b) > 0); probados = probados + numel(w) - 1;
end
costoLineal = pMin - q0 + 1;                           % pruebas del lazo interno solo, desde quantanf
costoDist10 = nB + nIter1;                             % busqueda binaria + lazo interno
exceso = pIter1 - pMin;                                % pasos por encima del minimo
fprintf('V4  Monotonia local (|paso - minimo| <= 4): %d violaciones en %d pares de pasos consecutivos\n', violaciones, probados);
fprintf('V5  Paso de dist10 (iteracion 1) menos el paso minimo que cabe: 0 en %d granulos, >0 en %d (maximo %d pasos = %.2f dB de SNR)\n', ...
    sum(exceso == 0), sum(exceso > 0), max(exceso), max(exceso) * 6.02/4);
fprintf('    Pruebas (cuantificar + contar): lineal desde quantanf %.1f (media), dist10 binaria + lineal %.1f, biseccion exacta %.1f\n', ...
    mean(costoLineal), mean(costoDist10), mean(llamBis));
fprintf('    (un paso de 1 en global_gain = 1.5 dB de ruido de cuantificacion, 2^(1/4))\n');

%% Figuras
c = [0 0.447 0.741; 0.85 0.325 0.098; 0.466 0.674 0.188; 0.929 0.694 0.125];
fig1 = figure('Name', 'P4b bits vs paso', 'Position', [60 60 1150 520]);
tt = 0:3; leg = {};
for k = 1:4
    i = find(tipos == tt(k), 1); if isempty(i), continue; end
    v = R.V(i); p = (pMin(i)-30):(pMin(i)+8); b = arrayfun(@(pp) mt417_p4b_bits_paso(v.xr, pp, tipos(i), H, B, cfg), p);
    b(b >= 100000) = NaN;
    subplot(2,2,k); plot(p, b, '.-', 'Color', c(1,:)); hold on;
    plot([p(1) p(end)], [v.max_bits v.max_bits], '--', 'Color', c(2,:));
    plot(pMin(i), v.max_bits, 'ko'); plot(pIter1(i), mt417_p4b_bits_paso(v.xr, pIter1(i), tipos(i), H, B, cfg), 'x', 'Color', c(3,:), 'MarkerSize', 9, 'LineWidth', 1.5);
    grid on; xlabel('Paso de cuantificacion (global\_gain - 210)'); ylabel('Bits de Huffman');
    title(sprintf('Granulo %d, tipo de bloque %d', i, tt(k)));
    if k == 1, legend('bits(paso)', 'max\_bits', 'minimo que cabe', 'paso de dist10', 'Location', 'northeast'); end
end
mt417_p4_sgtitle(fig1, 'P4(b): los bits bajan al subir el paso; el lazo interno busca el primero que cabe');
saveas(fig1, fullfile(rutaRes, 'p4b_bits_vs_paso.png'));

fig2 = figure('Name', 'P4b costo', 'Position', [60 60 1150 460]);
subplot(1,2,1); bar([costoLineal costoDist10 llamBis]); grid on;
xlabel('Granulo de referencia'); ylabel('Pruebas (cuantificar + contar bits)');
title('Costo de la busqueda'); legend('lineal desde quantanf', 'dist10: binaria + lineal', 'biseccion exacta', 'Location', 'northwest');
subplot(1,2,2); bar(exceso); grid on;
xlabel('Granulo de referencia'); ylabel('Paso de dist10 - paso minimo (unidades de 1.5 dB)');
title('Hallazgo U: la busqueda binaria puede pasarse');
mt417_p4_sgtitle(fig2, 'P4(b): costo y exactitud de las estrategias de busqueda (iteracion 1, 128 kbit/s)');
saveas(fig2, fullfile(rutaRes, 'p4b_costo_busqueda.png'));

save(fullfile(rutaRes, 'p4b_resultados.mat'), 'q0', 'pB', 'nB', 'pIter1', 'nIter1', 'pMin', 'llamBis', ...
    'costoLineal', 'costoDist10', 'exceso', 'violaciones', 'tipos', 'unaVuelta');
fprintf('\nGuardado en datos/resultados/P4_cuantificacion/: p4b_resultados.mat, p4b_bits_vs_paso.png, p4b_costo_busqueda.png\n');

%% Para sustentar
% - Cada paso de global_gain multiplica el paso de cuantificacion por 2^(1/4): +1.5 dB de ruido de
%   cuantificacion y menos bits. Mas paso = menos bits, y el lazo interno busca el MENOR paso (mejor
%   calidad) cuyo conteo cabe en max_bits - part2_length.
% - quantanf_init: la planitud espectral (media geometrica / media aritmetica de xr^2) da un paso
%   inicial razonable sin cuantificar: espectros con picos (tono) -> sfm pequeno -> paso inicial bajo.
% - La busqueda binaria acelera solo la iteracion 1; el lazo interno solo sube el paso, asi que si la
%   binaria queda por encima del optimo no se corrige (hallazgo U). Una biseccion exacta de
%   [quantanf, 200] da el minimo con ~log2(200 - quantanf) pruebas, siempre que los bits sean
%   monotonos no crecientes en el paso (V4).
% - El limite max(ix) <= 8191 + 14 es el rango de las tablas con escape (linbits 13 + 15).


