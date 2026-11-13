function Q = mt417_cuantificar_granulo(xr, xmin, tipo, max_bits, cfg)
%MT417_CUANTIFICAR_GRANULO Cuantifica UN granulo de Layer III (lazos interno y externo, como dist10).
%   Q = mt417_cuantificar_granulo(xr, xmin, tipo, max_bits)
%   Q = mt417_cuantificar_granulo(xr, xmin, tipo, max_bits, cfg)
%
%   Entradas
%     xr        coeficientes MDCT del granulo, 18 x 32 (fila k+1, columna sb+1) o 576 x 1 (= xr(:)):
%               orden de dist10, indice 18*sb + k; en bloque corto 3*m + l dentro de cada subbanda.
%               ESCALA: la de mdct() de dist10 con la entrada PCM en +-1 (PCM / 32768). Si tu cadena
%               trabaja con PCM en +-32768, divide xr entre 32768 (y xmin entre 32768^2).
%     xmin      ruido permitido por banda: 21 x 1 (bloques 0, 1, 3) o 12 x 3 (bloque 2, banda x ventana).
%               Se obtiene con mt417_calc_xmin(xr, ratio_l, ratio_s, tipo, B): xmin = ratio * en / bw.
%     tipo      0 normal, 1 inicio, 2 corto, 3 parada (sin bloques mixtos)
%     max_bits  presupuesto de part2_3_length del granulo (PARAMETRO): sin reserva = mean_bits de
%               mt417_presupuesto_bits; con reserva = salida de mt417_reservorio('max_bits', ...)
%     cfg       opcional: orden_count1 ('iso' por defecto), busqueda ('binaria' por defecto), max_iter
%
%   Salida Q (struct)
%     ix (576 x 1, magnitudes), is (576 x 1, con el signo de xr), global_gain, paso (= global_gain - 210)
%     scalefac_l (21 x 1), scalefac_s (12 x 3), preflag, scalefac_scale (0), subblock_gain ([0 0 0]),
%     scalefac_compress, tipo
%     bits: struct con part2 (factores de escala), big_values (codigos + linbits + signos), count1,
%           linbits (parte de big_values), total (= part2_3_length), max_bits
%     huffman: big_values, count1, table_select, region0_count, region1_count, count1table_select
%     parada: sin_exceso (cond. 1), todas_amplificadas (cond. 2), limite_scalefac (cond. 3)
%     n_outer, n_inner, n_bin (iteraciones)
%     nmr_inicial, nmr_final: ruido/mascara por banda en dB (21 x 1 o 12 x 3), iteracion 1 y ultima
%   Notas: scalefac_scale y subblock_gain quedan en 0, como en dist10 (hallazgo T); sin scfsi.
% Autor: Daniel Ramos (interfaz); lazos del P4 del grupo validados contra dist10.
% Compatible con MATLAB R2021a y Octave.
if nargin < 5, cfg = struct(); end
[H, B] = mt417_p4_tablas();
xr = double(xr(:));
assert(numel(xr) == 576, 'mt417_cuantificar_granulo: xr debe tener 576 coeficientes');
if max(abs(xr)) > 100
    warning('mt417_cuantificar_granulo: max|xr| = %.0f; parece escala PCM +-32768 (se espera +-1)', max(abs(xr)));
end
if tipo == 2
    assert(isequal(size(xmin), [12 3]), 'mt417_cuantificar_granulo: en bloque corto xmin es 12 x 3');
    xmin_l = zeros(21, 1); xmin_s = xmin;
else
    assert(numel(xmin) == 21, 'mt417_cuantificar_granulo: en bloque largo xmin es 21 x 1');
    xmin_l = xmin(:); xmin_s = zeros(12, 3);
end
S = mt417_outer_loop(xr, xmin_l, xmin_s, max_bits, tipo, H, B, cfg);
C = mt417_contar_bits_huffman(S.ix, tipo, cfg);
Q = struct();
Q.ix = S.ix; Q.is = sign(xr) .* S.ix; Q.global_gain = S.global_gain; Q.paso = S.paso;
Q.scalefac_l = S.scalefac_l; Q.scalefac_s = S.scalefac_s; Q.preflag = S.preflag;
Q.scalefac_scale = S.scalefac_scale; Q.subblock_gain = [0 0 0]; Q.scalefac_compress = S.scalefac_compress;
Q.tipo = tipo;
Q.bits = struct('part2', S.part2_length, 'big_values', S.gi.bits_big, 'count1', S.gi.bits_count1, ...
    'linbits', C.bits_linbits, 'total', S.part2_3_length, 'max_bits', max_bits);
Q.huffman = struct('big_values', S.gi.big_values, 'count1', S.gi.count1, 'table_select', S.gi.table_select, ...
    'region0_count', S.gi.region0_count, 'region1_count', S.gi.region1_count, ...
    'count1table_select', S.gi.count1table_select);
Q.parada = S.parada; Q.n_outer = S.n_outer; Q.n_inner = S.n_inner; Q.n_bin = S.n_bin;
if isempty(S.hist)
    Q.nmr_inicial = []; Q.nmr_final = [];
else
    if tipo == 2, c = 'nmr_s'; else, c = 'nmr_l'; end
    Q.nmr_inicial = 10*log10(max(S.hist(1).(c), 1e-30));
    Q.nmr_final = 10*log10(max(S.hist(end).(c), 1e-30));
end
end
