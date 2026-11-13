function gi = mt417_count_bits(ix, block_type, H, B, cfg)
%MT417_COUNT_BITS Codificacion sin perdidas de un granulo: particion, tablas de Huffman y bits.
%   gi = mt417_count_bits(ix, block_type, H, B)
%   gi = mt417_count_bits(ix, block_type, H, B, cfg)
%
%   Replica count_bits() de dist10 (lsf/encoder/loop.c): calc_runlen, count1_bitcount,
%   subdivide, bigv_tab_select (new_choose_table) y bigv_bitcount.
%
%   ix          576 x 1 magnitudes (o con signo) en el orden de dist10 (corto: 3k + w)
%   block_type  0 normal, 1 inicio, 2 corto, 3 parada (sin bloques mixtos)
%   H, B        mt417_cargar_huffman y mt417_cargar_sfb
%   cfg.orden_count1  'iso' (por defecto): indice de cuadrupla k = 8v + 4w + 2x + y, el de la norma
%                     'dist10': k = v + 2w + 4x + 8y (hallazgo R: error del codificador de dist10)
%
%   Salida gi (struct): big_values, count1, rzero, count1table_select, region0_count,
%     region1_count, address1, address2, address3, table_select (1 x 3), bits_region (1 x 3: bits de
%     cada region de big_values; en corto, todo en la primera), bits_big, bits_count1,
%     bits (= bits_big + bits_count1: part2_3_length - part2_length).
%   Regiones: bloque normal con subdv_table; inicio/parada: 0..36 y 36..2*big_values;
%   corto: 12 lineas y resto, por banda y ventana, con table_select(1:2).
%   Si big_values = 0 no hay regiones ni tablas (dist10 deja alli valores previos).
%   Compatible con MATLAB R2021a. Las funciones locales estan comentadas con su origen.
% Origen: Problema 4 del grupo (W. G. Taipe), validado contra dist10; adaptado al repositorio de D. Ramos.
if nargin < 5, cfg = struct(); end
if ~isfield(cfg, 'orden_count1'), cfg.orden_count1 = 'iso'; end
assert(any(strcmp(cfg.orden_count1, {'iso', 'dist10'})), 'orden_count1 invalido');
ix = abs(ix(:));
assert(numel(ix) == 576, 'mt417_count_bits: ix debe tener 576 lineas');
corto = (block_type == 2);

gi = struct('big_values', 0, 'count1', 0, 'rzero', 0, 'count1table_select', 0, ...
    'region0_count', 0, 'region1_count', 0, 'address1', 0, 'address2', 0, 'address3', 0, ...
    'table_select', [0 0 0], 'bits_region', [0 0 0], 'bits_big', 0, 'bits_count1', 0, 'bits', 0);

% --- calc_runlen ---
if corto
    gi.count1 = 0; gi.big_values = 288; gi.rzero = 0;
else
    i = 576; rz = 0;
    while i > 1 && ix(i) == 0 && ix(i-1) == 0, rz = rz + 1; i = i - 2; end
    c1 = 0;
    while i > 3 && all(ix(i-3:i) <= 1), c1 = c1 + 1; i = i - 4; end
    gi.rzero = rz; gi.count1 = c1; gi.big_values = i / 2;
end
assert(2*gi.rzero + 4*gi.count1 + 2*gi.big_values == 576, 'calc_runlen: no suma 576');

% --- count1_bitcount: tabla A (32) o B (33) ---
[gi.bits_count1, gi.count1table_select] = count1_bitcount(ix, gi, H, cfg.orden_count1);

% --- subdivide ---
gi = subdivide(gi, block_type, B);

% --- bigv_tab_select + bigv_bitcount ---
if corto
    [gi.table_select, gi.bits_big] = corto_tablas_y_bits(ix, H, B);
    gi.bits_region = [gi.bits_big 0 0];
else
    ts = [0 0 0];
    if gi.address1 > 0,               ts(1) = new_choose_table(ix, 0, gi.address1, H); end
    if gi.address2 > gi.address1,     ts(2) = new_choose_table(ix, gi.address1, gi.address2, H); end
    if 2*gi.big_values > gi.address2, ts(3) = new_choose_table(ix, gi.address2, 2*gi.big_values, H); end
    gi.table_select = ts;
    br = [0 0 0];
    if ts(1) ~= 0, br(1) = count_bit(ix, 0, gi.address1, ts(1), H); end
    if ts(2) ~= 0, br(2) = count_bit(ix, gi.address1, gi.address2, ts(2), H); end
    if ts(3) ~= 0, br(3) = count_bit(ix, gi.address2, gi.address3, ts(3), H); end
    gi.bits_region = br; gi.bits_big = sum(br);
end
gi.bits = gi.bits_big + gi.bits_count1;
end

% ======================================================================
function [bits, sel] = count1_bitcount(ix, gi, H, orden)
% Region count1: cuadruplas con |ix| <= 1. Cuesta los signos (un bit por valor no nulo) mas el codigo
% de la tabla A (32) o B (33); se elige la de menos bits (empate: B, como dist10).
s0 = 0; s1 = 0;
for q = 0:gi.count1-1
    v = ix(2*gi.big_values + 4*q + (1:4));
    if strcmp(orden, 'iso'), p = 8*v(1) + 4*v(2) + 2*v(3) + v(4);
    else,                    p = v(1) + 2*v(2) + 4*v(3) + 8*v(4); end
    sg = sum(v ~= 0);
    s0 = s0 + sg + H(33).hlen(1, p+1);
    s1 = s1 + sg + H(34).hlen(1, p+1);
end
if s0 < s1, bits = s0; sel = 0; else, bits = s1; sel = 1; end
end

function gi = subdivide(gi, block_type, B)
% Reparto de la region big_values en tres regiones (dist10 subdivide, subdv_table).
sub = [0 0; 0 0; 0 0; 0 0; 0 0; 0 1; 1 1; 1 1; 1 2; 2 2; 2 3; 2 3; 3 4; 3 4; 3 4; 4 5; 4 5; 4 6; ...
       5 6; 5 6; 5 7; 6 7; 6 7];                      % fila n+1: n bandas
if gi.big_values == 0
    gi.region0_count = 0; gi.region1_count = 0; gi.address1 = 0; gi.address2 = 0; gi.address3 = 0;
    return;
end
bvr = 2 * gi.big_values;
L = B.largo;                                         % limites base 0, L(i+1) = scalefac_band_long[i]
if block_type == 0
    n = 0;
    while L(n+1) < bvr, n = n + 1; end
    assert(n < 23, 'subdivide: scfb_anz fuera de rango');
    r0 = sub(n+1, 1); idx = r0 + 1;
    while r0 > 0 && L(idx+1) > bvr, r0 = r0 - 1; idx = idx - 1; end
    r1 = sub(n+1, 2); idx = r0 + r1 + 2; t = r1;
    while t > 0 && L(idx+1) > bvr, t = t - 1; idx = idx - 1; end
    r1 = t;
    gi.region0_count = r0; gi.region1_count = r1;
    gi.address1 = L(r0+2); gi.address2 = L(r0+r1+3); gi.address3 = bvr;
elseif block_type == 2
    gi.region0_count = 8; gi.region1_count = 36;
    gi.address1 = 36; gi.address2 = bvr; gi.address3 = 0;
else                                                 % inicio / parada: 36 lineas + resto
    gi.region0_count = 7; gi.region1_count = 13;
    gi.address1 = L(8+1); gi.address2 = bvr; gi.address3 = 0;
end
end

function t = new_choose_table(ix, ini, fin, H)
% Tabla que codifica ix(ini+1 .. fin) con menos bits (dist10 new_choose_table). Depende de la
% estructura de la Tabla B.7: dentro de cada grupo de tablas con el mismo xlen se comparan sus bits.
mx = max(ix(ini+1:fin));
if mx == 0, t = 0; return; end
if mx < 15
    c = 0;
    for i = 0:13
        if H(i+1).xlen > mx, c = i; break; end
    end
    assert(c > 0, 'new_choose_table: sin tabla');
    s0 = count_bit(ix, ini, fin, c, H);
    switch c
        case 2
            if count_bit(ix, ini, fin, 3, H) <= s0, c = 3; end
        case 5
            if count_bit(ix, ini, fin, 6, H) <= s0, c = 6; end
        case 7
            s1 = count_bit(ix, ini, fin, 8, H);
            if s1 <= s0, c = 8; s0 = s1; end
            if count_bit(ix, ini, fin, 9, H) <= s0, c = 9; end
        case 10
            s1 = count_bit(ix, ini, fin, 11, H);
            if s1 <= s0, c = 11; s0 = s1; end
            if count_bit(ix, ini, fin, 12, H) <= s0, c = 12; end
        case 13
            if count_bit(ix, ini, fin, 15, H) <= s0, c = 15; end
    end
    t = c;
else
    m = mx - 15; c0 = 0; c1 = 0;
    for i = 15:23, if H(i+1).linmax >= m, c0 = i; break; end, end
    for i = 24:31, if H(i+1).linmax >= m, c1 = i; break; end, end
    assert(c0 > 0 && c1 > 0, 'new_choose_table: ix demasiado grande (> 8191 + 15)');
    s0 = count_bit(ix, ini, fin, c0, H); s1 = count_bit(ix, ini, fin, c1, H);
    if s1 < s0, t = c1; else, t = c0; end
end
end

function b = count_bit(ix, ini, fin, t, H)
% Bits de los pares ix(ini+1..fin) con la tabla t (dist10 count_bit): codigo + signos + linbits.
b = 0;
T = H(t+1);
for k = ini:2:fin-1
    x = ix(k+1); y = ix(k+2);
    lx = 0; ly = 0;
    if t > 15
        if x > 14, lx = T.linbits; x = 15; end
        if y > 14, ly = T.linbits; y = 15; end
    end
    b = b + T.hlen(x+1, y+1) + lx + ly + (x ~= 0) + (y ~= 0);
end
end

function [ts, bits] = corto_tablas_y_bits(ix, H, B)
% Bloque corto: por banda sfb (0..12) y ventana w, pares de lineas consecutivas de la misma ventana
% (ix en orden 3k + w). table_select(1) para sfb con inicio < 12 y table_select(2) para el resto;
% cada una es la menor tabla que cubre el maximo (choose_table de dist10, sin comparar bits).
max1 = 0; max2 = 0;
for sfb = 0:12
    k0 = B.corto(sfb+1); k1 = B.corto(sfb+2);
    for w = 0:2
        for k = k0:2:k1-1
            m = max(ix(3*k + w + 1), ix(3*(k+1) + w + 1));
            if k0 < 12, max1 = max(max1, m); else, max2 = max(max2, m); end
        end
    end
end
ts = [choose_table(max1, H), choose_table(max2, H), 0];
bits = 0;
for sfb = 0:12
    k0 = B.corto(sfb+1); k1 = B.corto(sfb+2);
    if k0 < 12, t = ts(1); else, t = ts(2); end
    for w = 0:2
        for k = k0:2:k1-1
            x = ix(3*k + w + 1); y = ix(3*(k+1) + w + 1);
            bits = bits + count_par(H, t, x, y);
        end
    end
end
end

function t = choose_table(mx, H)
% Tabla mas pequena que cubre mx (dist10 choose_table; la tabla 0 si mx = 0).
t = 0;
if mx == 0, return; end
if mx < 15
    for i = 0:14, if H(i+1).xlen > mx, t = i; break; end, end
else
    m = mx - 15;
    for i = 15:31, if H(i+1).linmax >= m, t = i; break; end, end
end
assert(t > 0, 'choose_table: sin tabla');
end

function b = count_par(H, t, x, y)
if t == 0, b = 0; return; end
b = count_bit([x; y; zeros(574,1)], 0, 2, t, H);
end
