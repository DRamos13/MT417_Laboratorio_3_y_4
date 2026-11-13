function R = mt417_cargar_ref_loop(rutaDatos)
%MT417_CARGAR_REF_LOOP Referencias del Problema 4 calculadas por el codigo C de dist10.
%   R = mt417_cargar_ref_loop(rutaDatos) lee
%     datos/referencias/p4_loop_dist10_ref.txt     (lineas G por granulo y F por trama)
%     datos/referencias/p4_vectores_dist10_ref.txt (entrada y salida completas de granulos elegidos)
%   generados por herramientas/generar_ref_loop_dist10.py (codificador dist10
%   completo, mono, 44.1 kHz, a 64/96/128/192 kbit/s).
%
%   R.G: un elemento por granulo, campos vector columna (N granulos):
%     senal (1 tono_1k, 2 transitorios, 3 musica_densa), tasa (kbit/s),
%     g (base 0, = 2*trama + gr), trama, gr, block_type, mixed, pe, mean_bits,
%     max_bits, resv_antes, resv_max, main_data_begin, quantanf, step_binaria,
%     global_gain, part2_3_length, part2_length, big_values, count1,
%     count1table_select, table_select (N x 3), region0_count, region1_count,
%     scalefac_compress, preflag, scalefac_scale, scfsi (N x 4), n_outer,
%     n_inner, n_binaria, scalefac_l (N x 21), scalefac_s (N x 12 x 3)
%     (part2_3_length es el del lazo, ANTES del relleno de ResvFrameEnd)
%   R.F: una fila por trama: senal, tasa, trama, bitsPerFrame, mean_bits,
%     part2_3_length (N x 2, gr0 y gr1 DESPUES del relleno), resv_despues, resvDrain
%   R.V: arreglo de estructuras (granulos elegidos a 128 kbit/s):
%     senal, tasa, g, block_type, max_bits, pe,
%     xr (576 x 1, orden dist10: 18*sb + k; en bloque corto 3*k + w),
%     xmin_l (21 x 1), xmin_s (12 x 3) ANTES del lazo, ix (576 x 1, MAGNITUD |ix| como quantize() de dist10; el signo no se guarda)
%   OJO: alineacion de dist10 (el tipo de bloque llega un granulo tarde, ver
%   P2-6) y count1 en el orden de dist10 (hallazgo R). Compatible con R2021a.
% Origen: Problema 4 del grupo (W. G. Taipe), validado contra dist10; adaptado al repositorio de D. Ramos.

%% Lineas G y F
txt = fileread(fullfile(rutaDatos, 'p4_loop_dist10_ref.txt'));
lineas = regexp(txt, '[^\r\n]+', 'match');
lineas = lineas(~startsWith(lineas, '#'));
esG = ~cellfun(@isempty, regexp(lineas, '^\d+ \d+ G ', 'once'));
esF = ~cellfun(@isempty, regexp(lineas, '^\d+ \d+ F ', 'once'));
MG = a_matriz(lineas(esG), 'G', 93);
MF = a_matriz(lineas(esF), 'F', 9);

nombres = {'senal','tasa','g','trama','gr','block_type','mixed','pe','mean_bits', ...
    'max_bits','resv_antes','resv_max','main_data_begin','quantanf','step_binaria', ...
    'global_gain','part2_3_length','part2_length','big_values','count1', ...
    'count1table_select'};
G = struct();
for k = 1:numel(nombres), G.(nombres{k}) = MG(:, k); end
G.table_select = MG(:, 22:24);
nombres2 = {'region0_count','region1_count','scalefac_compress','preflag','scalefac_scale'};
for k = 1:numel(nombres2), G.(nombres2{k}) = MG(:, 24 + k); end
G.scfsi = MG(:, 30:33);
G.n_outer = MG(:, 34);  G.n_inner = MG(:, 35);  G.n_binaria = MG(:, 36);
G.scalefac_l = MG(:, 37:57);
G.scalefac_s = permute(reshape(MG(:, 58:93)', 3, 12, []), [3 2 1]);   % N x 12 x 3
R.G = G;

R.F = struct('senal', MF(:,1), 'tasa', MF(:,2), 'trama', MF(:,3), ...
    'bitsPerFrame', MF(:,4), 'mean_bits', MF(:,5), 'part2_3_length', MF(:,6:7), ...
    'resv_despues', MF(:,8), 'resvDrain', MF(:,9));

%% Vectores de granulos elegidos
txt = fileread(fullfile(rutaDatos, 'p4_vectores_dist10_ref.txt'));
lineas = regexp(txt, '[^\r\n]+', 'match');
lineas = lineas(~startsWith(lineas, '#'));
V = struct('senal', {}, 'tasa', {}, 'g', {}, 'block_type', {}, 'max_bits', {}, ...
    'pe', {}, 'xr', {}, 'xmin_l', {}, 'xmin_s', {}, 'ix', {});
k = 0;
while k + 3 <= numel(lineas)
    x = sscanf(strrep(lineas{k+1}, ' X ', ' '), '%f');      % senal tasa g bt maxb pe xr(576)
    n = sscanf(strrep(lineas{k+2}, ' N ', ' '), '%f');      % senal tasa g xmin(21+36)
    q = sscanf(strrep(lineas{k+3}, ' Q ', ' '), '%f');      % senal tasa g ix(576)
    assert(numel(x) == 582 && numel(n) == 60 && numel(q) == 579 && ...
        x(3) == n(3) && x(3) == q(3), 'p4_vectores_dist10_ref.txt mal formado');
    e.senal = x(1);  e.tasa = x(2);  e.g = x(3);  e.block_type = x(4);
    e.max_bits = x(5);  e.pe = x(6);  e.xr = x(7:582);
    e.xmin_l = n(4:24);  e.xmin_s = reshape(n(25:60), 3, 12)';
    e.ix = q(4:579);
    V(end+1) = e; %#ok<AGROW>
    k = k + 3;
end
R.V = V;
end

function M = a_matriz(lineas, letra, nCol)
% Convierte lineas "senal tasa LETRA v1 v2 ..." en una matriz numerica.
texto = strjoin(strrep(lineas, [' ' letra ' '], ' '), newline);
M = sscanf(texto, '%f');
if mod(numel(M), nCol) ~= 0
    error('Referencia dist10: lineas %s con numero de columnas distinto de %d', letra, nCol);
end
M = reshape(M, nCol, [])';
end
