%% MT417 - LABORATORIO 3-4 - PROBLEMA 4(d): eficiencia de las tablas de Huffman (P4-6)
% Autor: Daniel Ramos
% Origen: Problema 4 del grupo (W. G. Taipe), validado contra dist10; adaptado al repositorio de D. Ramos.
% Compatible con MATLAB R2021a o superior. No usa toolboxes. Usa los granulos de referencia de dist10
% (datos/referencias/p4_vectores_dist10_ref.txt: 31 granulos a 128 kbit/s; ix = salida del codificador dist10).
%
% Para los valores cuantificados de los 31 granulos de referencia de dist10 a 128 kbit/s, y para cada tabla de Huffman de
% Layer III que el codificador usa, se compara
%     L  = longitud media del codigo (bits por par, o por cuadrupla en las tablas A y B)
%     H  = entropia de la distribucion empirica de los simbolos (bits por par)
%     Lopt = longitud media de un codigo de Huffman OPTIMO para esa misma distribucion
% La teoria dice H <= Lopt < H + 1 y, para cualquier codigo prefijo, L >= H. Un L cercano a Lopt indica
% que la tabla fija de la norma esta bien adaptada a la estadistica de la senal.
% En las tablas con escape (16 a 31) el simbolo es (min(x,15), min(y,15)); los linbits y los bits de
% signo se cuentan aparte (no dependen de la tabla).
%
% Pruebas:
%   V1  Conteo de bits: la suma de L por simbolo + linbits + signos reproduce mt417_count_bits (orden ISO)
%   V2  L >= H en todas las tablas (desigualdad de Gibbs / Kraft) y Lopt <= L, H <= Lopt < H + 1
%   V3  Eficiencia H / L por tabla y global; bits que ahorraria un Huffman optimo adaptado a cada tabla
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
R = mt417_cargar_ref_loop(rutaRef);                     % granulos de referencia de dist10 (ix de salida)
cfg = struct('orden_count1', 'iso');
fprintf('P4(d): eficiencia de las tablas de Huffman (%d granulos de referencia de dist10, 128 kbit/s)\n\n', numel(R.V));

%% 2. Recoger simbolos por tabla
cuentas = cell(1, 34); for t = 1:34, cuentas{t} = zeros(16, 16); end   % histograma (x+1, y+1); tablas 32/33: fila 1, indice k
bitsLin = 0; bitsSig = 0; bitsHuff = 0; bitsRef = 0; nGran = 0;
for k = 1:numel(R.V)
        ix = double(R.V(k).ix(:)); bt = R.V(k).block_type; gi = mt417_count_bits(ix, bt, H, B, cfg);
        nGran = nGran + 1; bitsRef = bitsRef + gi.bits;
        [X, Y, T] = mt417_p4d_pares(ix, gi, bt, B);
        for m = 1:numel(T)
            t = T(m); x = X(m); y = Y(m);
            if t > 15
                if x > 14, bitsLin = bitsLin + H(t+1).linbits; x = 15; end
                if y > 14, bitsLin = bitsLin + H(t+1).linbits; y = 15; end
            end
            bitsSig = bitsSig + (x ~= 0) + (y ~= 0);
            cuentas{t+1}(x+1, y+1) = cuentas{t+1}(x+1, y+1) + 1;
            bitsHuff = bitsHuff + H(t+1).hlen(x+1, y+1);
        end
        for q = 0:gi.count1-1                                   % cuadruplas (orden ISO)
            v = ix(2*gi.big_values + 4*q + (1:4)); kq = 8*v(1) + 4*v(2) + 2*v(3) + v(4);
            tt = 32 + gi.count1table_select;
            cuentas{tt+1}(1, kq+1) = cuentas{tt+1}(1, kq+1) + 1;
            bitsHuff = bitsHuff + H(tt+1).hlen(1, kq+1); bitsSig = bitsSig + sum(v ~= 0);
        end
end
% V1: la contabilidad coincide con mt417_count_bits
fprintf('V1  %d granulos: bits de Huffman %d + linbits %d + signos %d = %d; mt417_count_bits = %d\n', nGran, bitsHuff, bitsLin, bitsSig, bitsHuff + bitsLin + bitsSig, bitsRef);
assert(bitsHuff + bitsLin + bitsSig == bitsRef, 'V1: conteo distinto');

%% 3. L, H y Lopt por tabla
tablas = find(cellfun(@(c) sum(c(:)) > 0, cuentas)) - 1;
nT = numel(tablas); Lm = zeros(nT,1); Hm = zeros(nT,1); Lo = zeros(nT,1); N = zeros(nT,1); nSim = zeros(nT,1);
for i = 1:nT
    t = tablas(i); hl = H(t+1).hlen;
    c = cuentas{t+1}(1:size(hl, 1), 1:size(hl, 2));          % solo los simbolos que la tabla puede codificar
    n = sum(c(:)); p = c(:) / n; len = hl(:);
    pp = p(p > 0); Hm(i) = -sum(pp .* log2(pp)); Lm(i) = sum(p .* len);
    Lo(i) = sum(pp .* mt417_p4d_huffman_longitudes(pp)); N(i) = n; nSim(i) = numel(pp);
end
fprintf('V2  Tabla   simbolos    n usos    H (bit)   L (bit)  Lopt (bit)   H/L\n');
for i = 1:nT
    fprintf('    %5d  %8d  %9d  %8.3f  %8.3f  %9.3f  %5.3f\n', tablas(i), nSim(i), N(i), Hm(i), Lm(i), Lo(i), Hm(i)/Lm(i));
end
assert(all(Lm >= Hm - 1e-9), 'V2: L < H (imposible para un codigo prefijo)');
assert(all(Lo >= Hm - 1e-9 & Lo < Hm + 1 + 1e-9 & Lo <= Lm + 1e-9), 'V2: Lopt fuera de [H, H+1) o mayor que L');
fprintf('    OK: L >= H, H <= Lopt < H + 1, Lopt <= L en las %d tablas usadas\n', nT);

ahorro = sum(N .* (Lm - Lo));
fprintf('V3  Eficiencia global H/L (ponderada por usos): %.3f; un Huffman optimo por tabla ahorraria %.0f bits de %d (%.2f %% de los bits de Huffman)\n', ...
    sum(N .* Hm) / sum(N .* Lm), ahorro, bitsHuff, 100 * ahorro / bitsHuff);
fprintf('    Composicion de los bits: Huffman %.1f %%, linbits %.1f %%, signos %.1f %%\n', 100*bitsHuff/bitsRef, 100*bitsLin/bitsRef, 100*bitsSig/bitsRef);

%% Figuras
fig1 = figure('Name', 'P4d entropia', 'Position', [60 60 1150 460]);
subplot(1,2,1);
bar(1:nT, [Hm Lo Lm]); grid on; set(gca, 'XTick', 1:nT, 'XTickLabel', tablas);
xlabel('Tabla de Huffman'); ylabel('Bits por simbolo (par o cuadrupla)');
title('Entropia, Huffman optimo y tabla de la norma'); legend('H', 'L_{opt}', 'L (norma)', 'Location', 'northwest');
subplot(1,2,2);
bar(1:nT, Hm ./ Lm, 'FaceColor', [0.466 0.674 0.188]); grid on; ylim([0 1.05]); set(gca, 'XTick', 1:nT, 'XTickLabel', tablas);
xlabel('Tabla de Huffman'); ylabel('Eficiencia H / L'); title('Eficiencia de cada tabla con la estadistica real');
mt417_p4_sgtitle(fig1, 'P4(d): tablas de Huffman de Layer III frente a la entropia de los datos reales');
saveas(fig1, fullfile(rutaRes, 'p4d_entropia_tablas.png'));

fig2 = figure('Name', 'P4d histograma', 'Position', [60 60 1150 460]);
subplot(1,2,1);
ixg = []; for k = 1:numel(R.V), ixg = [ixg; double(R.V(k).ix(:))]; end %#ok<AGROW>
ixg = ixg(ixg > 0);
h = histc(ixg, 1:50); semilogy(1:50, h / sum(h), '.-'); grid on;
xlabel('|ix| (> 0)'); ylabel('Frecuencia relativa'); title('Distribucion de |ix| (granulos de referencia, 128 kbit/s)');
subplot(1,2,2);
tot = bitsHuff + bitsLin + bitsSig;
pie([bitsHuff bitsLin bitsSig] / tot); legend({'codigos de Huffman', 'linbits', 'signos'}, 'Location', 'southoutside');
title('Composicion de los bits de Huffman');
mt417_p4_sgtitle(fig2, 'P4(d): estadistica de ix y composicion de los bits');
saveas(fig2, fullfile(rutaRes, 'p4d_distribucion_ix.png'));

save(fullfile(rutaRes, 'p4d_resultados.mat'), 'tablas', 'Hm', 'Lm', 'Lo', 'N', 'nSim', 'bitsHuff', 'bitsLin', 'bitsSig', 'bitsRef');
fprintf('\nGuardado en datos/resultados/P4_cuantificacion/: p4d_resultados.mat, p4d_entropia_tablas.png, p4d_distribucion_ix.png\n');

%% Para sustentar
% - Un codigo prefijo cumple Kraft (suma 2^-l <= 1); por Gibbs su longitud media L >= H, la entropia de la fuente.
%   Huffman es el optimo: H <= Lopt < H + 1. La redundancia L - H de una tabla fija mide cuanto se aleja la
%   estadistica real de aquella para la que fue disenada (la norma usa tablas fijas, sin enviar el codigo).
% - Codificar mt417_p4d_pares (en vez de valores sueltos) baja el exceso por simbolo: la cota H + 1 se reparte entre dos valores.
% - Las 32 tablas existen para cubrir rangos distintos (xlen 2 a 16) y estadisticas distintas con el mismo
%   rango (2/3, 5/6, 7/8/9, 10/11/12, 13/15): el codificador elige la que menos bits da por region.
% - Los linbits y los signos no se comprimen: dominan en las zonas de valores grandes.


