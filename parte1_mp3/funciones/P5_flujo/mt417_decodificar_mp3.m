function [pcm, info] = mt417_decodificar_mp3(bytes, H, B, D, opt)
%MT417_DECODIFICAR_MP3 Decodificador MPEG-1 Layer III mono, 44.1 kHz (Problema 5(b)).
%   [pcm, info] = mt417_decodificar_mp3(bytes, H, B, D, opt)
%     bytes  uint8 (el .mp3 completo)       H, B  mt417_cargar_huffman, mt417_cargar_sfb
%     D      ventana de sintesis D[i] (512 x 1, de mpeg_C512_validacion.mat)
%     opt.verbose (false), opt.etapas (false: guarda xr y los ix de cada granulo en info)
%   pcm: columna, 576 muestras por granulo, en +-1 (como audioread; double, sin redondear).
%   El retardo total del codificador + decodificador es 1057 muestras (481 + 576).
%   info: frames, kbps, granulos, errores (cuenta de tramas o granulos silenciados), crcOk, main_data_begin,
%         part2_3_length, tipo, global_gain
%
%   Orden (Problema 5(b)): sincronia y verificacion (cabecera, CRC si existe), informacion lateral, factores de
%   escala, Huffman, recuantificacion (ec. (10)), reordenamiento de bloques cortos (3*linea + ventana), alias
%   (mt417_antialias inversa), IMDCT con solape y suma e inversion de frecuencia (mt417_imdct_hibrida),
%   sintesis polifasica (mt417_polyphase_synthesis): la parte final es la de la cadena de Daniel (P1, P3).
%   Si faltan datos (main_data_begin apunta antes del principio) o el codigo de Huffman no es valido, el granulo
%   se silencia (xr = 0) y se cuenta en info.errores. Compatible con MATLAB R2021a.
% Origen: P5 del grupo (W. G. Taipe), validado contra dist10; adaptado por Daniel Ramos a su cadena (P1-P3).
if nargin < 5, opt = struct(); end
if ~isfield(opt, 'verbose'), opt.verbose = false; end
if ~isfield(opt, 'etapas'), opt.etapas = false; end
tasasL = [32 40 48 56 64 80 96 112 128 160 192 224 256 320];
slen1t = [0 0 0 0 3 1 1 1 2 2 2 3 3 3 4 4]; slen2t = [0 1 2 3 0 1 2 3 1 2 3 1 2 3 2 3];
bytes = uint8(bytes(:)); nB = numel(bytes);

%% 1. Sincronia: recorrer tramas y reunir la ranura de datos principales de cada una
tramas = struct('inicioDatos', {}, 'mdb', {}, 'si', {}, 'ok', {}, 'crcOk', {}, 'kbps', {});
mbBytes = zeros(0, 1, 'uint8'); mbCell = {}; lenAcum = 0; pos = 1; errores = 0;
while pos + 3 <= nB
    if bytes(pos) ~= 255 || bitand(bytes(pos+1), 224) ~= 224
        pos = pos + 1; errores = errores + 1; continue;                     % resincronizar byte a byte
    end
    ver = bitand(bitshift(bytes(pos+1), -3), 3); capa = bitand(bitshift(bytes(pos+1), -1), 3);
    prot = bitand(bytes(pos+1), 1); ib = bitshift(bytes(pos+2), -4); fsI = bitand(bitshift(bytes(pos+2), -2), 3);
    pad = double(bitand(bitshift(bytes(pos+2), -1), 1)); modo = bitshift(bytes(pos+3), -6);
    if ver ~= 3 || capa ~= 1 || ib == 0 || ib == 15 || fsI ~= 0 || modo ~= 3
        pos = pos + 1; errores = errores + 1; continue;                     % no es MPEG-1 Layer III mono 44.1 kHz
    end
    kb = tasasL(ib); L = floor(144000 * kb / 44100) + pad;
    if pos + L - 1 > nB, L = nB - pos + 1; end                                  % ultima trama truncada
    cab = 4 + 2*(prot == 0);
    if L < cab + 17, break; end
    siB = bytes(pos+cab : pos+cab+16); si = bytes2bits(siB);
    crcOk = true;
    if prot == 0
        almac = double(bytes(pos+4)) * 256 + double(bytes(pos+5));
        crcOk = (mt417_crc16([bytes2bits(bytes(pos+2:pos+3)), si]) == almac);
    end
    mdb = bits2int(si(1:9));
    cuerpo = bytes(pos+cab+17 : pos+L-1);
    k = numel(tramas) + 1;
    tramas(k).inicioDatos = lenAcum - mdb; tramas(k).mdb = mdb; tramas(k).si = si; %#ok<AGROW>
    tramas(k).ok = true; tramas(k).crcOk = crcOk; tramas(k).kbps = kb;
    mbCell{k} = cuerpo; lenAcum = lenAcum + numel(cuerpo); %#ok<AGROW>
    pos = pos + L;
end
nT = numel(tramas);
mb = bytes2bits(vertcat(mbCell{:})); mb = [mb, zeros(1, 64, 'uint8')];          % flujo de datos principales (bits)
G = 2 * nT;

%% 2. Decodificacion por granulo
estI = []; stS = []; pcm = zeros(576 * G, 1);
info = struct('frames', nT, 'kbps', tramas(1).kbps, 'granulos', G, 'errores', errores, 'crcOk', [tramas.crcOk], ...
    'main_data_begin', [tramas.mdb], 'part2_3_length', zeros(1, G), 'tipo', zeros(1, G), 'global_gain', zeros(1, G), ...
    'granulosSilenciados', zeros(1, 0), 'scalefac_scale', zeros(1, G), 'preflag', zeros(1, G), 'subblock_gain', zeros(1, G), 'scfsi', zeros(4, nT));
if opt.etapas, info.xr = zeros(576, G); info.ix = zeros(576, G, 'int16'); end
scalePrev = [];
for t = 1:nT
    si = tramas(t).si; scfsi = double(si(15:18)); info.scfsi(:, t) = scfsi(:);   % 9 + 5 bits, luego 4 de scfsi
    p0 = 18; inicio = 8 * tramas(t).inicioDatos; ant = struct('sl', zeros(21, 1));
    for gr = 0:1
        g = 2*(t-1) + gr + 1;
        q = p0 + 59*gr;
        gi.p23 = bits2int(si(q+1:q+12)); gi.bv = bits2int(si(q+13:q+21)); gi.gg = bits2int(si(q+22:q+29));
        gi.sc = bits2int(si(q+30:q+33)); gi.ws = double(si(q+34)); q = q + 34;
        gi.sbg = [0 0 0]; gi.bt = 0; gi.mixed = 0;
        if gi.ws
            gi.bt = bits2int(si(q+1:q+2)); gi.mixed = double(si(q+3));
            gi.ts = [bits2int(si(q+4:q+8)), bits2int(si(q+9:q+13)), 0];
            gi.sbg = [bits2int(si(q+14:q+16)), bits2int(si(q+17:q+19)), bits2int(si(q+20:q+22))]; q = q + 22;
            if gi.bt == 2, gi.r0 = 8; gi.r1 = 36; else, gi.r0 = 7; gi.r1 = 13; end   % regiones implicitas (norma)
        else
            gi.ts = [bits2int(si(q+1:q+5)), bits2int(si(q+6:q+10)), bits2int(si(q+11:q+15))];
            gi.r0 = bits2int(si(q+16:q+19)); gi.r1 = bits2int(si(q+20:q+22)); q = q + 22;
        end
        gi.pre = double(si(q+1)); gi.scs = double(si(q+2)); gi.c1t = double(si(q+3));
        info.part2_3_length(g) = gi.p23; info.tipo(g) = gi.bt; info.global_gain(g) = gi.gg;
        info.scalefac_scale(g) = gi.scs; info.preflag(g) = gi.pre; info.subblock_gain(g) = any(gi.sbg > 0);
        xr = zeros(576, 1); ixs = zeros(576, 1); ok = (inicio >= 0) && tramas(t).crcOk && gi.mixed == 0;
        if ok
            [xrn, ixs, ok, ant, inicio] = granulo(mb, inicio, gi, gr, scfsi, ant, H, B, slen1t, slen2t);
            if ok, xr = xrn; end                                                 % escala de dist10, como la cadena
        else
            inicio = inicio + gi.p23;
        end
        if ~ok
            info.errores = info.errores + 1; info.granulosSilenciados(end+1) = g; xr = zeros(576, 1); %#ok<AGROW>
        end
        if opt.etapas, info.xr(:, g) = xr; info.ix(:, g) = int16(ixs); end
        X = mt417_antialias(reshape(xr, 18, 32), gi.bt, true);                % alias (mariposas inversas)
        [S, estI] = mt417_imdct_hibrida(X, gi.bt, estI);                       % IMDCT, solape, inversion de frecuencia
        [p576, stS] = mt417_polyphase_synthesis(S, D, stS);                    % sintesis polifasica
        pcm(576*(g-1) + (1:576)) = p576;
        if opt.verbose && mod(g, 100) == 0, fprintf('  granulo %d de %d\n', g, G); end
    end
end
end

%% ---------------------------------------------------------------------------------------------
function [xr, ix, ok, ant, inicio] = granulo(mb, inicio, gi, gr, scfsi, ant, H, B, slen1t, slen2t)
% Factores de escala, Huffman y recuantificacion de un granulo.
ok = true; p = inicio; fin = inicio + gi.p23; ix = zeros(576, 1); xr = zeros(576, 1);
s1 = slen1t(gi.sc+1); s2 = slen2t(gi.sc+1); corto = (gi.bt == 2);
sfl = zeros(21, 1); sfs = zeros(12, 3);
if corto
    for sfb = 0:11
        for w = 0:2
            n = s1*(sfb < 6) + s2*(sfb >= 6); sfs(sfb+1, w+1) = bits2int(mb(p+1:p+n)); p = p + n;
        end
    end
else
    bandas = [0 6 11 16 21]; sl = [s1 s1 s2 s2];
    for b = 1:4
        for sfb = bandas(b):bandas(b+1)-1
            if gr == 1 && scfsi(b) == 1, sfl(sfb+1) = ant.sl(sfb+1);       % scfsi: reutiliza los del granulo 0
            else, sfl(sfb+1) = bits2int(mb(p+1:p+sl(b))); p = p + sl(b); end
        end
    end
    if gr == 0, ant.sl = sfl; end
end
% --- big_values
bv2 = 2 * gi.bv; k = 0;                                                       % k: posicion en el orden codificado
if bv2 > 576, ok = false; xr(:) = 0; inicio = fin; return; end
if corto
    r1 = 36;                                                                   % valores con table_select(1)
    orden = zeros(576, 1); c = 0;                                              % orden codificado -> indice 3*linea + w + 1
    for sfb = 0:12
        k0 = B.corto(sfb+1); k1 = B.corto(sfb+2);
        for w = 0:2, for l = k0:k1-1, c = c + 1; orden(c) = 3*l + w + 1; end, end
    end
else
    a1 = B.largo(gi.r0 + 2); a2 = B.largo(gi.r0 + gi.r1 + 3);
    if gi.ws && gi.bt ~= 2, a1 = B.largo(9); a2 = 576; end
end
pos = 0;
while pos < bv2
    if corto
        if pos < r1, t = gi.ts(1); else, t = gi.ts(2); end
    else
        if pos < a1, t = gi.ts(1); elseif pos < a2, t = gi.ts(2); else, t = gi.ts(3); end
    end
    if p > fin || p + 40 > numel(mb), ok = false; break; end
    if t == 0, x = 0; y = 0;
    else
        [x, y, p, v] = leer_par(mb, p, t, H); if ~v, ok = false; break; end
    end
    if corto, ix(orden(pos+1)) = x; ix(orden(pos+2)) = y; else, ix(pos+1) = x; ix(pos+2) = y; end
    pos = pos + 2;
end
% --- count1 (hasta agotar part2_3_length; el relleno de unos decodifica como cuadruplas nulas)
if ok
    hc = H(33 + gi.c1t); ml = max(hc.hlen(:)); [LUT, LEN] = tabla_dec(32 + gi.c1t, hc);
    while pos <= 572 && p + 4 <= fin
        i = bits2int(mb(p+1:p+ml)); s = double(LUT(i+1)); l = double(LEN(i+1));
        if l == 0 || p + l > fin, break; end
        p = p + l; pp = s;                                                      % indice ISO: p = 8v + 4w + 2x + y
        v4 = double([bitget(pp, 4), bitget(pp, 3), bitget(pp, 2), bitget(pp, 1)]);
        for j = 1:4
            val = v4(j);
            if val ~= 0, if mb(p+1) == 1, val = -val; end, p = p + 1; end
            v4(j) = val;
        end
        if corto
            for j = 1:4, if pos + j <= 576, ix(orden(pos+j)) = v4(j); end, end
        else
            ix(pos+(1:4)) = v4(:);
        end
        pos = pos + 4;
    end
end
if ~ok, xr(:) = 0; inicio = fin; return; end
xr = mt417_dequantize(ix, gi.gg, sfl, sfs, gi.pre, gi.scs, gi.bt, B, gi.sbg);
inicio = fin;
end

function [x, y, p, v] = leer_par(mb, p, t, H)
% Un par de big_values con la tabla t: codigo, linbits y signos.
T = H(t+1); ml = max(T.hlen(:)); [LUT, LEN] = tabla_dec(t, T); v = true; x = 0; y = 0;
i = bits2int(mb(p+1:p+ml)); l = double(LEN(i+1));
if l == 0, v = false; return; end
s = double(LUT(i+1)); p = p + l; ylen = size(T.hlen, 2); x = floor(s / ylen); y = s - x * ylen;
if t > 15 && x == 15 && T.linbits > 0, x = x + bits2int(mb(p+1:p+T.linbits)); p = p + T.linbits; end
if x ~= 0, if mb(p+1) == 1, x = -x; end, p = p + 1; end
if t > 15 && y == 15 && T.linbits > 0, y = y + bits2int(mb(p+1:p+T.linbits)); p = p + T.linbits; end
if y ~= 0, if mb(p+1) == 1, y = -y; end, p = p + 1; end
end

function [LUT, LEN] = tabla_dec(t, T)
% Tabla de decodificacion por prefijo: para cada valor de ml bits, el simbolo (x*ylen + y, o indice de cuadrupla) y
% la longitud de su codigo. Se arma una vez por tabla.
persistent cache
if isempty(cache), cache = cell(1, 34); end
if ~isempty(cache{t+1}), LUT = cache{t+1}.LUT; LEN = cache{t+1}.LEN; return; end
ml = max(T.hlen(:)); LUT = zeros(1, 2^ml, 'uint16'); LEN = zeros(1, 2^ml, 'uint8');
[nx, ny] = size(T.hlen);
for x = 0:nx-1
    for y = 0:ny-1
        l = T.hlen(x+1, y+1); if l == 0, continue; end
        base = T.hcod(x+1, y+1) * 2^(ml - l); n = 2^(ml - l);
        if nx == 1, s = y; else, s = x * ny + y; end                           % tablas 32/33: indice k = y
        LUT(base+1:base+n) = s; LEN(base+1:base+n) = l;
    end
end
cache{t+1} = struct('LUT', LUT, 'LEN', LEN);
end

function b = bytes2bits(by)
by = double(by(:))'; b = zeros(1, 8*numel(by), 'uint8');
for k = 0:7, b(k+1:8:end) = uint8(bitand(bitshift(by, -(7-k)), 1)); end
end

function v = bits2int(b)
n = numel(b); v = 0;
if n == 0, return; end
v = double(b(:))' * 2.^(n-1:-1:0)';
end
