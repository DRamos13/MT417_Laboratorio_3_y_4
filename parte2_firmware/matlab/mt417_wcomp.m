function varargout = mt417_wcomp(accion, varargin)
%MT417_WCOMP Compresor de audio por umbralado y cuantizacion de coeficientes wavelet (Problema 13(e)).
%   [by, info] = mt417_wcomp('cod', x, delta)            x en +-1, mono; delta = paso del cuantizador
%   [by, info] = mt417_wcomp('cod', x, delta, opciones)  opciones.tipo ('db2'), .J (5), .N (1024)
%   info       = mt417_wcomp('bits', x, delta, opciones) solo cuenta los bits (rapido, sin armar el flujo)
%   y          = mt417_wcomp('dec', by)                  decodifica el flujo
% Esquema, por trama de N muestras (extension periodica, muestreo critico):
%   1) DWT de J niveles (mt417_dwt). Subbandas: a_J, d_J, ..., d_1.
%   2) Umbral + cuantizacion uniforme: q = round(c/delta) si |c| >= delta, si no q = 0 (zona muerta de ancho 2 delta:
%      es el "umbralado" duro; los coeficientes chicos, casi todos de alta frecuencia, se anulan).
%   3) Codificacion entropica sencilla: cada subband con codigo de Rice de parametro k (0..14) elegido para que la
%      subbanda ocupe lo minimo; k = 15 marca subbanda nula (solo 4 bits). Los enteros con signo se mapean a
%      u = 2|q| - (q < 0). Rice(u, k) = floor(u/2^k) unos, un cero y los k bits bajos de u.
%   Cabecera del flujo: 'WC', N (16 bits), J (8), tipo (8), delta (float32), muestras (32) = 14 bytes.
%   info.bits (total), .kbps, .bits_por_nivel (J+1, orden a_J, d_J..d_1), .ceros (% de coeficientes nulos),
%   .H0 (entropia de orden cero de q por subbanda, en bits/coef, referencia teorica),
%   .y (reconstruccion que dara el decodificador: IDWT de q*delta; sirve para medir sin decodificar el flujo).
%   Compatible con MATLAB R2021a, sin toolboxes.
switch lower(accion)
    case {'cod', 'bits'}
        x = varargin{1}(:); delta = double(single(varargin{2}));   % el flujo guarda delta en float32: usar el mismo
        o = struct('tipo', 'db2', 'J', 5, 'N', 1024, 'fs', 44100);
        if numel(varargin) >= 3, f = fieldnames(varargin{3}); for k = 1:numel(f), o.(f{k}) = varargin{3}.(f{k}); end, end
        N = o.N; J = o.J; L = numel(x); nt = ceil(L / N); xp = [x; zeros(nt*N - L, 1)];
        lim = [0, N./2.^(J:-1:1)];                      % inicio de cada subbanda (a_J, d_J, ..., d_1)
        len = [N/2^J, N./2.^(J:-1:1)];
        bitsNivel = zeros(1, J + 1); nCero = 0; Q = zeros(N, nt); yr = zeros(nt*N, 1);
        trozos = cell(1, nt * (J + 1)); nTroz = 0;
        for t = 1:nt
            c = mt417_dwt(xp((t-1)*N + (1:N)), J, o.tipo);
            q = round(c / delta); q(abs(c) < delta) = 0; Q(:, t) = q;
            yr((t-1)*N + (1:N)) = mt417_idwt(q * delta, J, o.tipo);
            nCero = nCero + sum(q == 0);
            for b = 1:J + 1
                u = 2*abs(q(lim(b) + (1:len(b)))) - (q(lim(b) + (1:len(b))) < 0);
                [k, nb] = mejor_k(u);
                bitsNivel(b) = bitsNivel(b) + 4 + nb;
                if strcmpi(accion, 'cod'), nTroz = nTroz + 1; trozos{nTroz} = rice_bits(u, k); end
            end
        end
        cab = 14 * 8; bits = cab + sum(bitsNivel);
        H0 = zeros(1, J + 1);
        for b = 1:J + 1
            v = Q(lim(b) + (1:len(b)), :); [~, ~, id] = unique(v(:)); p = accumarray(id, 1) / numel(v);
            H0(b) = -sum(p .* log2(p));
        end
        info = struct('bits', bits, 'kbps', bits / (L / o.fs) / 1000, 'bits_por_nivel', bitsNivel, ...
                      'ceros', 100 * nCero / (nt * N), 'H0', H0, 'tramas', nt, 'y', yr(1:L));
        if strcmpi(accion, 'bits'), varargout = {info}; return; end
        tipoId = double(strcmpi(o.tipo, 'db2'));
        d32 = typecast(single(delta), 'uint8');
        cabB = [uint8('WC'), u16(N), uint8(J), uint8(tipoId), d32(:).', u32(L)];
        cuerpo = [trozos{1:nTroz}];
        resto = mod(-numel(cuerpo), 8); cuerpo = [cuerpo, false(1, resto)];
        by = [cabB, uint8(sum(reshape(cuerpo, 8, []) .* repmat(2.^(7:-1:0).', 1, numel(cuerpo)/8), 1))];
        assert(numel(by) * 8 - resto == bits, 'Conteo de bits inconsistente');
        varargout = {by(:), info};
    case 'dec'
        by = double(varargin{1}(:));
        assert(isequal(char(by(1:2).'), 'WC'), 'No es un flujo WC');
        N = by(3) + 256*by(4); J = by(5); tipos = {'haar', 'db2'}; tipo = tipos{by(6) + 1};
        delta = double(typecast(uint8(by(7:10)), 'single')); L = by(11) + 256*by(12) + 65536*by(13) + 16777216*by(14);
        bits = reshape(dec2bin(by(15:end), 8).' == '1', 1, []);
        nt = ceil(L / N); lim = [0, N./2.^(J:-1:1)]; len = [N/2^J, N./2.^(J:-1:1)];
        y = zeros(nt*N, 1); p = 1;
        for t = 1:nt
            q = zeros(N, 1);
            for b = 1:J + 1
                k = bits(p:p+3) * [8; 4; 2; 1]; p = p + 4;
                if k == 15, continue; end
                u = zeros(len(b), 1);
                for i = 1:len(b)
                    z = find(~bits(p:end), 1); u(i) = (z - 1) * 2^k; p = p + z;      % unario: z-1 unos y un cero
                    if k > 0, u(i) = u(i) + bits(p:p+k-1) * 2.^(k-1:-1:0).'; p = p + k; end
                end
                v = (u + 1) / 2; neg = mod(u, 2) == 1; v(~neg) = u(~neg) / 2; v(neg) = -(u(neg) + 1) / 2;
                q(lim(b) + (1:len(b))) = v;
            end
            y((t-1)*N + (1:N)) = mt417_idwt(q * delta, J, tipo);
        end
        varargout = {y(1:L)};
    otherwise
        error('accion: cod, bits o dec');
end
end

function [k, nb] = mejor_k(u)
% parametro de Rice que minimiza los bits de la subbanda; k = 15: subbanda nula
if all(u == 0), k = 15; nb = 0; return; end
best = Inf; k = 0;
for kk = 0:14
    n = sum(floor(u / 2^kk)) + numel(u) * (1 + kk);
    if n < best, best = n; k = kk; end
end
nb = best;
end

function b = rice_bits(u, k)
% 4 bits de k y luego Rice(u, k) de cada valor, armado de forma vectorial (logical fila)
kb = bitget(k, 4:-1:1) > 0;
if k == 15, b = kb; return; end
u = u(:); qq = floor(u / 2^k); r = u - qq * 2^k; n = numel(u);
lon = qq + 1 + k; fin = cumsum(lon); ini = fin - lon + 1;
b = false(1, fin(end));
% unos del unario: de ini a ini+qq-1
m = qq > 0;
if any(m)
    marca = zeros(1, fin(end) + 1); marca(ini(m)) = 1; marca(ini(m) + qq(m)) = marca(ini(m) + qq(m)) - 1;
    b = cumsum(marca(1:end-1)) > 0;
end
if k > 0
    pos = ini + qq + 1;                              % primer bit del resto (el cero esta en ini + qq)
    R = bitget(repmat(r, 1, k), repmat(k:-1:1, n, 1)) > 0;
    idx = repmat(pos, 1, k) + repmat(0:k-1, n, 1);
    b(idx(:)) = R(:);
end
b = [kb, b];
end

function b = u16(v), b = uint8([mod(v, 256) floor(v / 256)]); end
function b = u32(v), b = uint8(mod(floor(v ./ 256.^(0:3)), 256)); end
