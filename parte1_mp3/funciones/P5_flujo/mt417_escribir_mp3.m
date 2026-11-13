function [bytes, info] = mt417_escribir_mp3(E, H, B, cfg)
%MT417_ESCRIBIR_MP3 Formateo del flujo MPEG-1 Layer III mono (Problema 5(a)).
%   [bytes, info] = mt417_escribir_mp3(E, H, B, cfg)
%     E    salida de mt417_codificar_senal (ix, signo, factores de escala, tablas, part2_3_length final...)
%     H, B mt417_cargar_huffman, mt417_cargar_sfb
%     cfg.orden_count1  'iso' (por defecto) o 'dist10': debe ser el usado al codificar
%     cfg.fs            44100
%     cfg.crc           false (por defecto); true: protection_bit = 0 y CRC-16 (x^16+x^15+x^2+1) tras la
%                       cabecera, calculado sobre los bits 16..31 de la cabecera y la informacion lateral.
%                       Debe coincidir con el cfg.crc usado en mt417_codificar_senal.
%   bytes (uint8, columna): archivo .mp3 completo; info.frames, info.bytesPorTrama, info.main_data_begin.
%
%   Estructura (Fig. A.7 de la norma): por trama, cabecera de 32 bits (sync 0xFFF, ID = 1 MPEG-1, capa III,
%   CRC opcional, indice de tasa, 44.1 kHz, padding, modo mono), informacion lateral de 17 bytes y la ranura de
%   datos principales de bitsPorTrama - 168 bits. Los datos principales de las tramas (factores de escala,
%   codigos de Huffman, relleno y bits de drenaje de cada granulo) forman UN flujo continuo; la trama t
%   empieza main_data_begin bytes ANTES de su propia ranura (reserva de bits).
%   Orden de bits dentro de un granulo: scalefac (slen1 / slen2 segun scalefac_compress), pares de big_values
%   (codigo, linbits, signo), cuadruplas de count1 (codigo, signos) y relleno de unos hasta part2_3_length.
%   Compatible con MATLAB R2021a.
% Origen: P5 del grupo (W. G. Taipe), validado contra dist10; adaptado por Daniel Ramos a su cadena (P1-P3).
if nargin < 4, cfg = struct(); end
if ~isfield(cfg, 'orden_count1'), cfg.orden_count1 = 'iso'; end
if ~isfield(cfg, 'fs'), cfg.fs = 44100; end
if ~isfield(cfg, 'crc'), cfg.crc = false; end
G = E.G; nT = ceil(G / 2);
[bpf, ~, padding] = mt417_longitud_trama(E.kbps, cfg.fs, nT);
tasas = [32 40 48 56 64 80 96 112 128 160 192 224 256 320];
idxTasa = find(tasas == E.kbps, 1); assert(~isempty(idxTasa), 'tasa no valida en MPEG-1 Layer III');
assert(cfg.fs == 44100, 'solo 44.1 kHz');
slen1t = [0 0 0 0 3 1 1 1 2 2 2 3 3 3 4 4]; slen2t = [0 1 2 3 0 1 2 3 1 2 3 1 2 3 2 3];

%% 1. Bits de cada granulo y de cada trama (flujo de datos principales)
Mt = cell(1, nT); bitsGran = zeros(1, G);
for t = 1:nT
    parte = cell(1, 3);
    for gr = 0:1
        k = 2*(t-1) + gr + 1;
        if k > G, parte{gr+1} = zeros(1, 0, 'uint8'); continue; end
        parte{gr+1} = bits_granulo(E, k, H, B, cfg, slen1t, slen2t);
        assert(numel(parte{gr+1}) == E.part2_3_length(k), 'granulo %d: %d bits escritos, part2_3_length = %d', ...
            k-1, numel(parte{gr+1}), E.part2_3_length(k));
        bitsGran(k) = numel(parte{gr+1});
    end
    parte{3} = zeros(1, E.resvDrain(t), 'uint8');                 % bits de drenaje (ancillary)
    Mt{t} = [parte{1}, parte{2}, parte{3}];
end
M = [Mt{:}]; lenM = cellfun(@numel, Mt); inicioM = [0, cumsum(lenM)];       % flujo y comienzo de cada trama
cap = bpf(:)' - 168 - 16*cfg.crc; inicioSlot = [0, cumsum(cap)];                            % ranuras de datos y comienzo de cada una

%% 2. Verificaciones de la reserva: main_data_begin y capacidad
mdb = zeros(1, nT);
for t = 1:nT
    mdb(t) = (inicioSlot(t) - inicioM(t)) / 8;
    assert(mdb(t) >= 0 && mdb(t) == fix(mdb(t)) && mdb(t) <= 511, 'trama %d: main_data_begin invalido (%g)', t-1, mdb(t));
    assert(mdb(t) == E.main_data_begin(2*(t-1)+1), 'trama %d: main_data_begin %g distinto del de la reserva %g', t-1, mdb(t), E.main_data_begin(2*(t-1)+1));
    assert(inicioM(t+1) <= inicioSlot(t+1), 'trama %d: los datos exceden la capacidad acumulada', t-1);
end
slot = zeros(1, inicioSlot(end), 'uint8'); slot(1:numel(M)) = M;              % resto sin usar: ceros

%% 3. Tramas: cabecera + informacion lateral + ranura
out = cell(1, nT);
for t = 1:nT
    h = [ones(1,12), 1, 0,1, double(~cfg.crc), de2bi_(idxTasa,4), 0,0, padding(t), 0, 1,1, 0,0, 0, 0, 0,0];
    assert(numel(h) == 32, 'cabecera de %d bits', numel(h));
    si = side_info(E, t, mdb(t), G);
    assert(numel(si) == 136, 'informacion lateral de %d bits', numel(si));
    cuerpo = slot(inicioSlot(t)+1:inicioSlot(t+1));
    if cfg.crc
        c = mt417_crc16([h(17:32), si]); crcBits = uint8(bitget(c, 16:-1:1));
        bitsT = [uint8(h), crcBits, si, cuerpo];
    else
        bitsT = [uint8(h), si, cuerpo];
    end
    assert(numel(bitsT) == bpf(t), 'trama %d: %d bits, se esperaban %d', t-1, numel(bitsT), bpf(t));
    out{t} = bits2bytes(bitsT);
end
bytes = vertcat(out{:});
info = struct('frames', nT, 'bytesPorTrama', bpf(:)' / 8, 'main_data_begin', mdb, 'bitsGranulo', bitsGran, 'padding', padding(:)');
end

%% ---------------------------------------------------------------------------------------------
function b = bits_granulo(E, k, H, B, cfg, slen1t, slen2t)
% Bits de un granulo: factores de escala + Huffman + relleno, como escribe dist10 (l3bitstream.c).
bt = E.tipo(k); corto = (bt == 2);
sc = E.scalefac_compress(k); s1 = slen1t(sc+1); s2 = slen2t(sc+1);
vals = zeros(1, 4000); lens = zeros(1, 4000); n = 0;
% --- factores de escala
if corto
    sf = E.scalefac_s(:, :, k);
    for sfb = 0:11, for w = 0:2, n = n + 1; vals(n) = sf(sfb+1, w+1); lens(n) = s1*(sfb < 6) + s2*(sfb >= 6); end, end
else
    sf = E.scalefac_l(:, k);
    for sfb = 0:20, n = n + 1; vals(n) = sf(sfb+1); lens(n) = s1*(sfb < 11) + s2*(sfb >= 11); end
end
nsf = n; ix = E.ix(:, k); neg = E.signo(:, k) < 0; ts = E.table_select(:, k);
% --- big_values
bv2 = 2 * E.big_values(k);
if bv2 > 0
    if corto
        for sfb = 0:12
            k0 = B.corto(sfb+1); k1 = B.corto(sfb+2);
            if k0 < 12, t = ts(1); else, t = ts(2); end
            for w = 0:2
                for l = k0:2:k1-1
                    i1 = 3*l + w + 1; i2 = 3*(l+1) + w + 1;
                    [n, vals, lens] = par(n, vals, lens, H, t, ix(i1), ix(i2), neg(i1), neg(i2));
                end
            end
        end
    else
        a1 = B.largo(E.region0_count(k) + 1 + 1); a2 = B.largo(E.region0_count(k) + E.region1_count(k) + 2 + 1);
        for i = 0:2:bv2-1
            if i < a1, t = ts(1); elseif i < a2, t = ts(2); else, t = ts(3); end
            [n, vals, lens] = par(n, vals, lens, H, t, ix(i+1), ix(i+2), neg(i+1), neg(i+2));
        end
    end
end
% --- count1
hc = H(33 + E.count1table_select(k));
for q = 0:E.count1(k)-1
    ii = bv2 + 4*q + (1:4); v = ix(ii);
    if strcmp(cfg.orden_count1, 'iso'), p = 8*v(1) + 4*v(2) + 2*v(3) + v(4); else, p = v(1) + 2*v(2) + 4*v(3) + 8*v(4); end
    n = n + 1; vals(n) = hc.hcod(1, p+1); lens(n) = hc.hlen(1, p+1);
    for j = 1:4, if v(j) ~= 0, n = n + 1; vals(n) = neg(ii(j)); lens(n) = 1; end, end
end
% --- relleno de unos hasta part2_3_length
usados = sum(lens(1:n));
falta = E.part2_3_length(k) - usados; assert(falta >= 0, 'granulo %d: part2_3_length menor que los bits necesarios', k-1);
b = items2bits(vals(1:n), lens(1:n));
b = [b, ones(1, falta, 'uint8')];
assert(nsf >= 0);
end

function [n, vals, lens] = par(n, vals, lens, H, t, x, y, nx, ny)
% Un par (x, y) de big_values con la tabla t (HuffmanCode de dist10: codigo, linbits, signos).
if t == 0, return; end
T = H(t+1); lx = 0; ly = 0;
if t > 15
    if x > 14, lx = x - 15; x = 15; end
    if y > 14, ly = y - 15; y = 15; end
    n = n + 1; vals(n) = T.hcod(x+1, y+1); lens(n) = T.hlen(x+1, y+1);
    if x > 14, n = n + 1; vals(n) = lx; lens(n) = T.linbits; end
    if x ~= 0, n = n + 1; vals(n) = nx; lens(n) = 1; end
    if y > 14, n = n + 1; vals(n) = ly; lens(n) = T.linbits; end
    if y ~= 0, n = n + 1; vals(n) = ny; lens(n) = 1; end
else
    n = n + 1; vals(n) = T.hcod(x+1, y+1); lens(n) = T.hlen(x+1, y+1);
    if x ~= 0, n = n + 1; vals(n) = nx; lens(n) = 1; end
    if y ~= 0, n = n + 1; vals(n) = ny; lens(n) = 1; end
end
end

function si = side_info(E, t, mdb, G)
% Informacion lateral mono de 136 bits (MPEG-1): main_data_begin 9, privados 5, scfsi 4 y dos granulos de 59 bits.
items = {mdb, 9; 0, 5; 0, 4};
for gr = 0:1
    k = 2*(t-1) + gr + 1; if k > G, k = G; end
    bt = E.tipo(k); ws = double(bt ~= 0); ts = E.table_select(:, k);
    items(end+1, :) = {E.part2_3_length(k), 12}; items(end+1, :) = {E.big_values(k), 9}; %#ok<AGROW>
    items(end+1, :) = {E.global_gain(k), 8}; items(end+1, :) = {E.scalefac_compress(k), 4}; %#ok<AGROW>
    items(end+1, :) = {ws, 1}; %#ok<AGROW>
    if ws
        items(end+1, :) = {bt, 2}; items(end+1, :) = {0, 1}; %#ok<AGROW>
        items(end+1, :) = {ts(1), 5}; items(end+1, :) = {ts(2), 5}; %#ok<AGROW>
        for w = 1:3, items(end+1, :) = {0, 3}; end %#ok<AGROW>   % subblock_gain = 0 (siempre)
    else
        items(end+1, :) = {ts(1), 5}; items(end+1, :) = {ts(2), 5}; items(end+1, :) = {ts(3), 5}; %#ok<AGROW>
        items(end+1, :) = {E.region0_count(k), 4}; items(end+1, :) = {E.region1_count(k), 3}; %#ok<AGROW>
    end
    items(end+1, :) = {E.preflag(k), 1}; items(end+1, :) = {0, 1}; items(end+1, :) = {E.count1table_select(k), 1}; %#ok<AGROW>
end
si = items2bits(cell2mat(items(:, 1))', cell2mat(items(:, 2))');
end

function b = items2bits(vals, lens)
% Expande (valor, longitud) a bits (MSB primero). Longitud 0 no aporta bits.
vals = double(vals(:))'; lens = double(lens(:))';
m = lens > 0; vals = vals(m); lens = lens(m);
if isempty(vals), b = zeros(1, 0, 'uint8'); return; end
total = sum(lens); idx = repelem(1:numel(vals), lens);
inicio = cumsum(lens) - lens; pos = (1:total) - inicio(idx);             % 1..len dentro de cada item
sh = lens(idx) - pos;
b = uint8(mod(floor(vals(idx) ./ 2.^sh), 2));
end

function bytes = bits2bytes(b)
assert(mod(numel(b), 8) == 0, 'la trama no es multiplo de 8 bits');
M = reshape(double(b), 8, []);
bytes = uint8((2.^(7:-1:0)) * M)';
end

function v = de2bi_(x, n)
v = double(bitget(x, n:-1:1));
end
