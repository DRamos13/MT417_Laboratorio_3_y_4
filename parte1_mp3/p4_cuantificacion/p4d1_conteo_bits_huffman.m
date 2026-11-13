%% MT417 - LABORATORIO 3-4 - PROBLEMA 4(d): codificacion sin perdidas de un granulo (P4-2)
% Autor: Daniel Ramos
% Origen: Problema 4 del grupo (W. G. Taipe), validado contra dist10; adaptado al repositorio de D. Ramos.
% Compatible con MATLAB R2021a o superior. No usa toolboxes.
%
% Implementa mt417_count_bits (calc_runlen, count1_bitcount, subdivide, bigv_tab_select con
% new_choose_table y bigv_bitcount, como loop.c de dist10) y la coteja con los 31 granulos
% de referencia (datos/p4_vectores_dist10_ref.txt + p4_loop_dist10_ref.txt).
%
% Pruebas:
%   V1  Casos a mano: granulo en silencio (0 bits); un solo par (1,0) con la tabla 1; un valor
%       con escape (> 14) usa linbits y una tabla 16..31
%   V2  Con el orden de cuadruplas de dist10, para los 31 granulos coinciden con dist10:
%       big_values, count1, count1table_select, region0_count, region1_count (largos, inicio y
%       parada), table_select(1:3) y los bits de Huffman (part2_3_length - part2_length)
%   V3  Orden ISO de las cuadruplas (hallazgo R): cuantos granulos cambian de bits o de tabla
%   V4  Optimalidad de la eleccion de tablas: por region se prueban TODAS las tablas que cubren
%       el maximo; new_choose_table (solo compara tablas vecinas) frente al minimo exhaustivo
%   V5  Reparto de los bits: regiones de big_values frente a count1; ahorro de usar tres
%       regiones frente a una sola tabla para toda la region big_values
clc; clear; close all;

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
H = mt417_cargar_huffman(rutaRef);
B = mt417_cargar_sfb(rutaRef);
R = mt417_cargar_ref_loop(rutaRef); G = R.G; nV = numel(R.V);
cfg10 = struct('orden_count1', 'dist10');
cfgISO = struct('orden_count1', 'iso');
fprintf('P4(d): conteo de bits y eleccion de tablas de Huffman\n\n');

%% V1. Casos a mano
g0 = mt417_count_bits(zeros(576,1), 0, H, B);
assert(g0.bits == 0 && g0.big_values == 0 && g0.count1 == 0 && g0.rzero == 288, 'V1: silencio');
ixa = zeros(576,1); ixa(1) = 1;                       % un solo par (1, 0)
ga = mt417_count_bits(ixa, 0, H, B);
esperado = H(2).hlen(2,1) + 1 + H(2).hlen(1,1);       % par (1,0) + par (0,0), tabla 1; region 0 = lineas 0..3
assert(ga.big_values == 1 && ga.table_select(1) == 1 && ga.bits == esperado, 'V1: par (1,0)');
ixb = zeros(576,1); ixb(1) = 100; ixb(2) = -3;       % escape: 100 > 14 -> linbits
gb = mt417_count_bits(ixb, 0, H, B);
tb = gb.table_select(1);
assert(tb >= 16, 'V1: un valor 100 debe usar una tabla con escape');
xx = 100 - 15; assert(H(tb+1).linmax >= xx, 'V1: linmax insuficiente');
esp = H(tb+1).hlen(16, 4) + H(tb+1).linbits + 1 + 1 + H(tb+1).hlen(1,1);
assert(gb.bits == esp, 'V1: bits con escape'); 
fprintf('V1  OK: silencio = 0 bits; par (1,0) = %d bits con la tabla 1; (100,-3) usa la tabla %d (linbits = %d) = %d bits\n\n', ...
    ga.bits, tb, H(tb+1).linbits, gb.bits);

%% V2. Cotejo con dist10 (orden de cuadruplas de dist10)
dif = zeros(nV, 1); tipos = zeros(nV,1); gis = cell(nV,1); gisISO = cell(nV,1);
bitsRef = zeros(nV,1);
for i = 1:nV
    v = R.V(i); j = find(G.senal == v.senal & G.tasa == v.tasa & G.g == v.g, 1);
    bt = G.block_type(j); tipos(i) = bt;
    gi = mt417_count_bits(v.ix, bt, H, B, cfg10); gis{i} = gi;
    gisISO{i} = mt417_count_bits(v.ix, bt, H, B, cfgISO);
    bitsRef(i) = G.part2_3_length(j) - G.part2_length(j);
    ref = [G.big_values(j) G.count1(j) G.count1table_select(j)];
    mine = [gi.big_values gi.count1 gi.count1table_select];
    if bt ~= 2
        ref = [ref G.region0_count(j) G.region1_count(j)]; mine = [mine gi.region0_count gi.region1_count]; %#ok<AGROW>
    end
    n = sum(ref ~= mine) + sum(G.table_select(j,:) ~= gi.table_select) + (bitsRef(i) ~= gi.bits);
    dif(i) = n;
end
fprintf('V2  Orden de dist10: %d de %d granulos con big_values, count1, count1table_select, regiones, table_select y bits IGUALES a dist10\n', sum(dif == 0), nV);
for bt = 0:3, fprintf('    tipo %d: %d de %d\n', bt, sum(dif == 0 & tipos == bt), sum(tipos == bt)); end
assert(all(dif == 0), 'V2: conteo distinto de dist10');
fprintf('\n');

%% V3. Orden ISO de las cuadruplas
bD = cellfun(@(g) g.bits, gis); bI = cellfun(@(g) g.bits, gisISO);
sD = cellfun(@(g) g.count1table_select, gis); sI = cellfun(@(g) g.count1table_select, gisISO);
fprintf('V3  Orden ISO de las cuadruplas (k = 8v+4w+2x+y): cambian los bits en %d de %d granulos (%+d a %+d bits), la tabla A/B en %d\n', ...
    sum(bI ~= bD), nV, min(bI - bD), max(bI - bD), sum(sI ~= sD));
fprintf('    (con el orden ISO el decodificador de dist10 y ffmpeg leen correctamente; ver hallazgo R)\n\n');

%% V4. Optimalidad de la eleccion de tablas y V5. reparto de bits
exceso = []; nReg = 0; nSub = 0; ahorro = zeros(nV,1); bitsReg = zeros(nV,4);
for i = 1:nV
    v = R.V(i); gi = gisISO{i}; ix = abs(v.ix(:));
    bitsReg(i,:) = [gi.bits_region gi.bits_count1];
    if tipos(i) == 2, continue; end
    lim = [0 gi.address1; gi.address1 gi.address2; gi.address2 gi.address3];
    for r = 1:3
        if gi.table_select(r) == 0, continue; end
        elegido = mt417_p4d1_bits_tabla(ix, lim(r,1), lim(r,2), gi.table_select(r), H);
        mejor = mt417_p4d1_mejor_tabla(ix, lim(r,1), lim(r,2), H);
        nReg = nReg + 1; exceso(end+1) = elegido - mejor; %#ok<AGROW>
    end
    if gi.big_values > 0
        t1 = mt417_p4d1_mejor_tabla(ix, 0, 2*gi.big_values, H);          % una sola tabla para todo big_values
        ahorro(i) = t1 - gi.bits_big;
    end
end
nSub = sum(exceso > 0);
fprintf('V4  Regiones con tabla elegida por dist10: %d; mas bits que el minimo exhaustivo en %d (maximo %d bits)\n', nReg, nSub, max(exceso));
fprintf('V5  Bits: big_values %.0f %% y count1 %.0f %% del total (media); tres regiones ahorran %.1f bits por granulo (media, %.1f %% de big_values)\n', ...
    100*mean(sum(bitsReg(:,1:3),2) ./ max(sum(bitsReg,2),1)), 100*mean(bitsReg(:,4) ./ max(sum(bitsReg,2),1)), ...
    mean(ahorro(tipos ~= 2)), 100*mean(ahorro(tipos ~= 2) ./ max(sum(bitsReg(tipos ~= 2,1:3),2),1)));

%% Figuras
c = [0 0.447 0.741; 0.85 0.325 0.098; 0.929 0.694 0.125; 0.466 0.674 0.188];
fig1 = figure('Name', 'P4d1 bits', 'Position', [60 60 1150 500]);
subplot(1,2,1);
bar(bitsReg, 'stacked'); colormap(gca, c); grid on;
xlabel('Granulo de referencia (128 kbit/s)'); ylabel('Bits de Huffman');
title('Bits por region (orden ISO)'); legend('region 0', 'region 1', 'region 2', 'count1', 'Location', 'northeast');
subplot(1,2,2);
plot(1:nV, bI - bD, 'o', 'Color', c(1,:), 'MarkerFaceColor', c(1,:)); hold on; plot([0 nV+1], [0 0], 'k:');
grid on; xlabel('Granulo de referencia'); ylabel('Bits ISO - bits dist10');
title('Efecto del orden de las cuadruplas (hallazgo R)');
mt417_p4_sgtitle(fig1, 'P4(d): conteo de bits de Huffman, 31 granulos de dist10');
saveas(fig1, fullfile(rutaRes, 'p4d1_bits_por_region.png'));

fig2 = figure('Name', 'P4d1 tablas', 'Position', [60 60 1150 460]);
ts = zeros(0,1);
for i = 1:nV, if tipos(i) ~= 2, ts = [ts; gis{i}.table_select(gis{i}.table_select > 0)']; end, end %#ok<AGROW>
subplot(1,2,1); bar(0:31, histc(ts, 0:31)); grid on; xlim([-1 32]);
xlabel('Numero de tabla (ISO 11172-3, Tabla B.7)'); ylabel('Regiones'); title('Tablas elegidas (largos, inicio, parada)');
subplot(1,2,2);
bar(find(tipos ~= 2), ahorro(tipos ~= 2)); grid on;
xlabel('Granulo de referencia'); ylabel('Bits ahorrados'); title('Tres regiones frente a una tabla para todo big\_values');
mt417_p4_sgtitle(fig2, 'P4(d): eleccion de tablas');
saveas(fig2, fullfile(rutaRes, 'p4d1_tablas.png'));

save(fullfile(rutaRes, 'p4d1_resultados.mat'), 'bD', 'bI', 'sD', 'sI', 'bitsReg', 'ahorro', 'exceso', 'tipos', 'bitsRef');
fprintf('\nGuardado en datos/resultados/P4_cuantificacion/: p4d1_resultados.mat, p4d1_bits_por_region.png, p4d1_tablas.png\n');

%% Para sustentar
% - Particion del espectro: [big_values (pares, valores grandes)] [count1 (cuadruplas con |ix| <= 1)]
%   [rzero (ceros finales)]. Se busca desde las frecuencias altas hacia abajo.
% - big_values se divide en tres regiones con tablas distintas porque la estadistica cambia con la
%   frecuencia: ix grandes en graves, casi 0/1 en agudos. Cada region usa la tabla que codifica mas barato.
% - Por que 4 pares de tablas con el mismo tamano (2/3, 5/6, 7/8/9, 10/11/12, 13/15): mismo rango de
%   valores, distinta estadistica; dist10 solo compara tablas del mismo rango (y la mejor con escape
%   de dos familias, 16-23 y 24-31, que difieren en linbits).
% - Escape: valores > 14 se codifican como 15 mas linbits bits con el exceso (hasta 8191).
% - Hallazgo R: la norma indexa las cuadruplas con k = 8v+4w+2x+y; el codificador de dist10 con
%   k = v+2w+4x+8y. Se coteja con dist10 (orden dist10) pero el codificador propio usa el orden ISO.


