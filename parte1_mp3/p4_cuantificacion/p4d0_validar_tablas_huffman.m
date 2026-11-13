%% MT417 - LABORATORIO 3-4 - PROBLEMA 4: paso previo (P4-0)
% Autor: Daniel Ramos
% Origen: Problema 4 del grupo (W. G. Taipe), validado contra dist10; adaptado al repositorio de D. Ramos.
% Validacion de las tablas de Huffman de Layer III (ISO 11172-3, Tabla B.7)
% y de las referencias de dist10 para el Problema 4.
% Compatible con MATLAB R2021a o superior. No usa toolboxes.
%
% El PDF (Seccion 2) permite transcribir a archivos de datos las "tablas de
% Huffman" y dice que "su transcripcion correcta forma parte de la
% validacion". Este script es esa validacion (como p2b0 para el modelo
% psicoacustico).
%
% Archivos (generados AUTOMATICAMENTE, ver datos/fuentes_huffman.txt):
%   datos/huffman_iso.txt          herramientas/extraer_huffman_iso.py
%                                  (dist10 tables/huffcode; cotejo con shine)
%   datos/p4_loop_dist10_ref.txt   herramientas/generar_ref_loop_dist10.py
%   datos/p4_vectores_dist10_ref.txt   (codificador dist10 compilado)
%
% Pruebas:
%   V1  Cabeceras: 34 tablas; tamanos xlen x ylen y linbits de la norma;
%       tablas vacias 0, 4 y 14; 17..23 usan los codigos de la 16 y 25..31
%       los de la 24
%   V2  Codigo prefijo completo: en las 17 tablas con codigos propios la
%       suma de Kraft es exactamente 1 y ningun codigo es prefijo de otro
%       (un digito mal copiado lo rompe)
%   V3  Cotejo de BITS con el codigo C de dist10: con la salida cuantificada
%       ix y la informacion lateral (big_values, count1, table_select,
%       region0/1_count, count1table_select) de granulos reales, los bits de
%       Huffman contados aqui deben ser EXACTAMENTE part2_3_length -
%       part2_length de dist10. Prueba las tablas y el conteo (pares, signos,
%       linbits, cuadruplas y bloques cortos ventana por ventana)
%   V4  Hallazgo R: el codificador de dist10 indexa las cuadruplas con
%       k = v + 2w + 4x + 8y; la norma (y el decodificador de dist10 y
%       ffmpeg) usa k = 8v + 4w + 2x + y. Se cuenta con ambos ordenes.
%   V5  Lectura de las referencias del lazo: tamanos y coherencia
%       (global_gain = 210 + paso; reservorio dentro de limites)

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
fprintf('Tablas de Huffman de Layer III (dist10, cotejadas con shine)\n\n');

%% V1. Cabeceras
xlenNorma = [0 2 3 3 0 4 4 6 6 6 8 8 8 16 0 16, 16*ones(1,16), 1 1];
ylenNorma = [0 2 3 3 0 4 4 6 6 6 8 8 8 16 0 16, 16*ones(1,16), 16 16];
linbitsNorma = [zeros(1,16), 1 2 3 4 6 8 10 13, 4 5 6 7 8 9 11 13, 0 0];
xl = [H.xlen];  yl = [H.ylen];  lb = [H.linbits];  rf = [H.ref];
vacias = find([H.vacia]) - 1;
refOK = all(rf(18:24) == 16) && all(rf(26:32) == 24) && all(rf([1:17 25 33 34]) == -1);
fprintf('V1  Tamanos y linbits de la norma: %s | vacias: %s | referencias 17..23->16, 25..31->24: %s\n', ...
    mt417_p4d0_ok(isequal(xl, xlenNorma) && isequal(yl, ylenNorma) && isequal(lb, linbitsNorma)), ...
    mat2str(vacias), mt417_p4d0_ok(refOK));
assert(isequal(xl, xlenNorma) && isequal(yl, ylenNorma) && isequal(lb, linbitsNorma), 'V1: cabeceras');
assert(isequal(vacias, [0 4 14]) && refOK, 'V1: tablas vacias o referencias');

%% V2. Codigo prefijo completo (Kraft = 1, sin prefijos)
propias = find(~[H.vacia] & rf == -1) - 1;
kraft = zeros(size(propias));  libre = true(size(propias));  maxLen = 0;
for i = 1:numel(propias)
    T = H(propias(i) + 1);
    L = T.hlen(:);  C = T.hcod(:);
    kraft(i) = sum(2.^(-L));
    maxLen = max(maxLen, max(L));
    % sin prefijos: ningun par (a, b) con L(a) <= L(b) y C(b) >> (L(b)-L(a)) == C(a)
    for a = 1:numel(L)
        m = L >= L(a);  m(a) = false;
        if any(floor(C(m) ./ 2.^(L(m) - L(a))) == C(a))
            libre(i) = false;
        end
    end
end
fprintf('V2  %d tablas con codigos propios: max |Kraft - 1| = %.1e; sin prefijos: %s; codigo mas largo: %d bits\n', ...
    numel(propias), max(abs(kraft - 1)), mt417_p4d0_ok(all(libre)), maxLen);
assert(numel(propias) == 17 && all(abs(kraft - 1) < 1e-12) && all(libre), 'V2: codigo prefijo');

%% V3 y V4. Cotejo de bits con dist10 (granulos con vectores completos)
R = mt417_cargar_ref_loop(rutaRef);
nV = numel(R.V);
bitsRef = zeros(nV,1); bitsD10 = zeros(nV,1); bitsISO = zeros(nV,1); tipo = zeros(nV,1);
etiqueta = cell(nV,1);
nombreSenal = {'T', 'C', 'A'};   % tono_1k, castanuelas (transitorios), musica densa
for i = 1:nV
    v = R.V(i);
    j = find(R.G.senal == v.senal & R.G.tasa == v.tasa & R.G.g == v.g);
    assert(numel(j) == 1, 'V3: granulo sin linea G');
    gi = struct('block_type', R.G.block_type(j), 'big_values', R.G.big_values(j), ...
        'count1', R.G.count1(j), 'count1table_select', R.G.count1table_select(j), ...
        'table_select', R.G.table_select(j,:), 'region0_count', R.G.region0_count(j), ...
        'region1_count', R.G.region1_count(j));
    bitsRef(i) = R.G.part2_3_length(j) - R.G.part2_length(j);
    bitsD10(i) = mt417_p4d0_contar_bits_huffman(v.ix, gi, H, B, 'dist10');
    bitsISO(i) = mt417_p4d0_contar_bits_huffman(v.ix, gi, H, B, 'iso');
    tipo(i) = gi.block_type;
    etiqueta{i} = sprintf('%s%d', nombreSenal{v.senal}, v.g);
end
fprintf('V3  %d granulos reales (128 kbit/s; tipos de bloque %s):\n', nV, mat2str(unique(tipo)'));
fprintf('    bits de Huffman contados aqui (orden dist10) = part2_3_length - part2_length de dist10: %d de %d\n', ...
    sum(bitsD10 == bitsRef), nV);
assert(all(bitsD10 == bitsRef), 'V3: el conteo de bits no coincide con dist10');
fprintf('V4  Con el orden ISO de las cuadruplas cambian %d de %d granulos (diferencia %+d .. %+d bits)\n', ...
    sum(bitsISO ~= bitsD10), nV, min(bitsISO - bitsD10), max(bitsISO - bitsD10));

%% V5. Referencias del lazo de dist10
G = R.G;
nG = numel(G.g);
ggOK = all(G.global_gain >= 0 & G.global_gain <= 255);
resvOK = all(G.resv_antes >= 0) && all(R.F.resv_despues >= 0 & R.F.resv_despues <= 4088) && ...
         all(mod(R.F.resv_despues, 8) == 0);
fprintf('V5  %d granulos y %d tramas (3 senales x 4 tasas); global_gain en 0..255: %s; reservorio 0..4088 y multiplo de 8 al final de cada trama: %s\n', ...
    nG, numel(R.F.trama), mt417_p4d0_ok(ggOK), mt417_p4d0_ok(resvOK));
fprintf('    scalefac_scale = 1 en %d granulos; scfsi activo en %d granulos (hallazgo S)\n', ...
    sum(G.scalefac_scale == 1), sum(any(G.scfsi, 2)));
assert(nG == 5528 && ggOK && resvOK, 'V5: referencias del lazo incoherentes');

%% Figuras
fig1 = figure('Name', 'MT417 - P4-0 tablas de Huffman', 'Position', [60 60 1100 720]);
mostrar = [7 13 15 24];
for i = 1:4
    subplot(2, 2, i);
    T = H(mostrar(i) + 1);
    imagesc(0:T.ylen-1, 0:T.xlen-1, T.hlen); axis image; colorbar;
    xlabel('y (valor cuantificado |ix| de la 2^a linea)'); ylabel('x (|ix| de la 1^a linea)');
    if T.linbits > 0
        title(sprintf('Tabla %d: longitud del codigo (bits), x,y = 15 con escape', mostrar(i)));
    else
        title(sprintf('Tabla %d: longitud del codigo (bits)', mostrar(i)));
    end
end
mt417_p4_sgtitle(fig1, 'P4-0: longitudes de codigo de las tablas de Huffman (dist10 = shine)');
saveas(fig1, fullfile(rutaRes, 'p4d0_tablas_huffman.png'));

fig2 = figure('Name', 'MT417 - P4-0 cotejo de bits', 'Position', [80 80 1100 600]);
subplot(2, 1, 1);
stem(1:nV, bitsRef, 'filled', 'b'); hold on;
plot(1:nV, bitsD10, 'ro', 'MarkerSize', 9, 'LineWidth', 1.2); grid on;
set(gca, 'XTick', 1:nV, 'XTickLabel', etiqueta, 'TickLabelInterpreter', 'none');
xlim([0 nV+1]); ylabel('bits de Huffman');
legend('dist10 (C compilado)', 'MATLAB (contar\_bits\_huffman, orden dist10)', 'Location', 'northwest');
title('P4-0: bits de Huffman del granulo (regiones big_values y count1), 128 kbit/s', 'Interpreter', 'none');
subplot(2, 1, 2);
stem(1:nV, bitsD10 - bitsRef, 'filled', 'r'); hold on;
stem(1:nV, bitsISO - bitsRef, 'k'); grid on;
set(gca, 'XTick', 1:nV, 'XTickLabel', etiqueta, 'TickLabelInterpreter', 'none');
xlim([0 nV+1]); ylim([-3 3]);
xlabel('granulo (T = tono_1k, C = castanuelas, A = musica densa; g en base 0)', 'Interpreter', 'none');
ylabel('diferencia con dist10 (bits)');
legend('cuadruplas en orden dist10 (debe ser 0)', 'cuadruplas en orden ISO (hallazgo R)', 'Location', 'northwest');
title('Diferencia de bits respecto de dist10', 'Interpreter', 'none');
saveas(fig2, fullfile(rutaRes, 'p4d0_cotejo_bits.png'));

save(fullfile(rutaRes, 'p4d0_resultados.mat'), 'H', 'kraft', 'propias', 'maxLen', ...
    'bitsRef', 'bitsD10', 'bitsISO', 'etiqueta');
fprintf('\nGuardado: datos/p4d0_resultados.mat, p4d0_tablas_huffman.png, p4d0_cotejo_bits.png\n');

%% Para sustentar
% - Por que las tablas son codigos prefijo completos (Kraft = 1): ningun
%   codigo desperdicia espacio; un decodificador lee bit a bit sin
%   separadores. Un error de transcripcion casi siempre rompe esta igualdad.
% - Que significa cotejar los BITS con dist10: con la misma salida ix y la
%   misma informacion lateral, el numero de bits de Huffman coincide en todos
%   los granulos, incluidos bloques cortos (pares por ventana dentro de cada
%   banda) y regiones con linbits.
% - Hallazgo R: el codificador de dist10 (y shine) invierte cada cuadrupla
%   de count1; el decodificador de dist10 y ffmpeg leen el orden de la norma.
%   Nuestro codec usa el orden ISO; el orden dist10 queda solo para cotejar.
% - Hallazgo S: calc_scfsi de dist10 nunca activa scfsi en mono (indices
%   cruzados y resta de punteros); para el inciso 4(e) se implementa la
%   regla de la norma y no se puede cotejar con dist10.

% ======================================================================
