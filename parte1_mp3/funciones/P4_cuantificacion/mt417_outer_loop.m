function S = mt417_outer_loop(xr, xmin_l, xmin_s, max_bits, block_type, H, B, cfg)
%MT417_OUTER_LOOP Lazo externo de Layer III (control del ruido): global_gain y factores de escala.
%   S = mt417_outer_loop(xr, xmin_l, xmin_s, max_bits, block_type, H, B, cfg)
%
%   Entradas (un granulo, un canal; escala +-1 del codificador, orden de dist10: corto 3k + w)
%     xr        576 x 1 espectro MDCT (sin amplificar)
%     xmin_l    21 x 1  ruido permitido por banda larga (calc_xmin: ratio * energia / ancho)
%     xmin_s    12 x 3  ruido permitido por banda corta y ventana
%     max_bits  bits disponibles para este granulo (part2_3_length maximo, del reservorio)
%     block_type 0, 1, 2 o 3 (sin bloques mixtos)
%     cfg.orden_count1  'iso' (por defecto) o 'dist10'
%     cfg.busqueda      'binaria' (por defecto, como dist10: solo en la iteracion 1) o 'ninguna'
%     cfg.max_iter      tope de seguridad de iteraciones externas (por defecto 200)
%
%   Algoritmo (outer_loop de loop.c, ISO 11172-3 C.1.5.4.3):
%     repetir
%       part2_length = bits de los factores de escala (de scalefac_compress actual)
%       [iteracion 1: bin_search_StepSize]; inner_loop con max_bits - part2_length
%       calc_noise: xfsf(sfb) = media de (|xr_amp| - |ix|^(4/3) Delta)^2 en la banda
%       guarda scalefac, preflag y scalefac_compress
%       preemphasis: si las 4 bandas 17..20 superan xmin y preflag = 0 -> preflag = 1 (xr *= 2^(sfm pretab))
%       amp_scalefac_bands: bandas con xfsf > xmin -> scalefac++, xr_banda *= 2^sfm, xmin_banda *= 2^(2 sfm)
%       loop_break (todas amplificadas) y scale_bitcount (los scalefac caben en slen1/slen2)
%     mientras no se cumpla ninguna parada y haya bandas fuera de la mascara
%     Al salir RESTAURA scalefac, preflag y scalefac_compress guardados: el resultado es el de la
%     ULTIMA iteracion, no el de la mejor (hallazgo V).
%   Las tres condiciones de parada (inciso 4(c)): (1) ninguna banda supera xmin; (2) todas las
%   bandas ya fueron amplificadas; (3) algun scalefac excede lo que permiten slen1/slen2.
%
%   Salida S: paso, global_gain, ix (magnitudes), scalefac_l (21 x 1), scalefac_s (12 x 3), preflag,
%     scalefac_scale (0), scalefac_compress, part2_length, part2_3_length, gi (mt417_count_bits),
%     n_outer, n_inner (cuantificaciones del lazo interno), n_bin (pruebas de la busqueda binaria),
%     parada (struct con las tres condiciones de la ultima iteracion), hist (struct arreglo por
%     iteracion: paso, bits, part2_length, over, xfsf_max_ratio, nmr_l (21), nmr_s (12 x 3)).
%   Si xr es todo cero: global_gain = 210, ix = 0, sin iteraciones (como dist10).
%   scfsi no se usa (en mono dist10 nunca lo activa, hallazgo S). Compatible con MATLAB R2021a.
% Origen: Problema 4 del grupo (W. G. Taipe), validado contra dist10; adaptado al repositorio de D. Ramos.
if nargin < 8, cfg = struct(); end
if ~isfield(cfg, 'orden_count1'), cfg.orden_count1 = 'iso'; end
if ~isfield(cfg, 'busqueda'),     cfg.busqueda = 'binaria'; end
if ~isfield(cfg, 'max_iter'),     cfg.max_iter = 200; end
xr = xr(:); xmin_l = xmin_l(:);
assert(numel(xr) == 576 && numel(xmin_l) == 21 && isequal(size(xmin_s), [12 3]), 'mt417_outer_loop: tamanos');
corto = (block_type == 2);
ifq = sqrt(2);                                   % scalefac_scale = 0 (dist10 nunca usa 1, hallazgo T)
sfm = 0.5;

S = struct('paso', 0, 'global_gain', 210, 'ix', zeros(576,1), 'scalefac_l', zeros(21,1), ...
    'scalefac_s', zeros(12,3), 'preflag', 0, 'scalefac_scale', 0, 'scalefac_compress', 0, ...
    'part2_length', 0, 'part2_3_length', 0, 'gi', [], 'n_outer', 0, 'n_inner', 0, 'n_bin', 0, ...
    'parada', struct('sin_exceso', false, 'todas_amplificadas', false, 'limite_scalefac', false), ...
    'hist', struct('paso', {}, 'bits', {}, 'part2_length', {}, 'over', {}, 'nmr_l', {}, 'nmr_s', {}));
if all(xr == 0)
    S.gi = mt417_count_bits(zeros(576,1), block_type, H, B, cfg);
    S.gi.count1table_select = 0;                 % dist10 no llama al lazo y deja el valor inicial (0)
    return;
end

paso = mt417_quantanf(xr);
xa = xr; xl = xmin_l; xs = xmin_s;              % xr y xmin que el lazo va amplificando
sfl = zeros(21,1); sfs = zeros(12,3); preflag = 0; compress = 0;
iteracion = 0; nInner = 0; nBin = 0;
while true
    iteracion = iteracion + 1;
    assert(iteracion <= cfg.max_iter, 'mt417_outer_loop: demasiadas iteraciones');
    p2 = part2_length(compress, corto);
    huff = max_bits - p2;
    if iteracion == 1 && strcmp(cfg.busqueda, 'binaria')
        [paso, nBin] = mt417_busqueda_binaria(xa, max_bits, paso, block_type, H, B, cfg);
    end
    [paso, ix, gi, nq] = mt417_inner_loop(xa, huff, paso, block_type, H, B, cfg);
    nInner = nInner + nq;
    bits = gi.bits;
    [xf_l, xf_s] = calc_noise(xa, ix, paso, corto, B);
    % se guarda lo que se uso en esta iteracion (el resultado final es el de la ultima)
    sfl_g = sfl; sfs_g = sfs; pre_g = preflag; comp_g = compress;
    nmr_l = xf_l ./ max(xl, realmin); nmr_s = xf_s ./ max(xs, realmin);   % ruido / mascara (ambos amplificados: igual al del dominio original)
    % preemphasis
    if ~corto && preflag == 0
        if sum(xf_l(18:21) > xl(18:21)) == 4
            preflag = 1;
            pt = mt417_pretab();
            for sfb = 0:20
                idx = B.largo(sfb+1)+1 : B.largo(sfb+2);
                xl(sfb+1) = xl(sfb+1) * ifq^(2 * pt(sfb+1));
                xa(idx) = xa(idx) * ifq^pt(sfb+1);
            end
        end
    end
    % amp_scalefac_bands
    over = 0;
    if ~corto
        for sfb = 0:20
            if xf_l(sfb+1) > xl(sfb+1)
                over = over + 1; xl(sfb+1) = xl(sfb+1) * ifq^2; sfl(sfb+1) = sfl(sfb+1) + 1;
                idx = B.largo(sfb+1)+1 : B.largo(sfb+2); xa(idx) = xa(idx) * ifq;
            end
        end
    else
        for w = 0:2
            for sfb = 0:11
                if xf_s(sfb+1, w+1) > xs(sfb+1, w+1)
                    over = over + 1; xs(sfb+1, w+1) = xs(sfb+1, w+1) * ifq^2; sfs(sfb+1, w+1) = sfs(sfb+1, w+1) + 1;
                    k = B.corto(sfb+1) : B.corto(sfb+2) - 1; idx = 3*k + w + 1; xa(idx) = xa(idx) * ifq;
                end
            end
        end
    end
    h = struct('paso', paso, 'bits', bits, 'part2_length', p2, 'over', over, 'nmr_l', nmr_l, 'nmr_s', nmr_s);
    S.hist(iteracion) = h;
    % loop_break y scale_bitcount
    if ~corto, todas = all(sfl > 0); else, todas = all(sfs(:) > 0); end
    ep = false;
    if ~todas
        [ep, k] = scale_bitcount(sfl, sfs, corto);
        if ~ep, compress = k; end
    end
    par = struct('sin_exceso', over == 0, 'todas_amplificadas', todas, 'limite_scalefac', ep);
    if todas || ep || over == 0, break; end
end
% restaurar lo guardado al inicio de la ultima iteracion
S.scalefac_l = sfl_g; S.scalefac_s = sfs_g; S.preflag = pre_g; S.scalefac_compress = comp_g;
S.paso = paso; S.global_gain = round(paso + 210); S.ix = ix; S.gi = gi;
S.part2_length = part2_length(comp_g, corto);
S.part2_3_length = S.part2_length + bits;
S.n_outer = iteracion; S.n_inner = nInner; S.n_bin = nBin; S.parada = par;
end

% ======================================================================
function b = part2_length(compress, corto)
% Bits de los factores de escala (MPEG-1, sin scfsi): 11 slen1 + 10 slen2 en largo, 18 + 18 en corto.
slen1 = [0 0 0 0 3 1 1 1 2 2 2 3 3 3 4 4]; slen2 = [0 1 2 3 0 1 2 3 1 2 3 1 2 3 2 3];
s1 = slen1(compress+1); s2 = slen2(compress+1);
if corto, b = 18*s1 + 18*s2; else, b = 6*s1 + 5*s1 + 5*s2 + 5*s2; end
end

function [ep, k] = scale_bitcount(sfl, sfs, corto)
% Menor scalefac_compress k (0..15) tal que max_slen1 < 2^slen1(k) y max_slen2 < 2^slen2(k).
% ep = true si ninguno sirve (los scalefac exceden los limites 15/7 o 7/7...).
slen1 = [0 0 0 0 3 1 1 1 2 2 2 3 3 3 4 4]; slen2 = [0 1 2 3 0 1 2 3 1 2 3 1 2 3 2 3];
if corto
    m1 = max(max(sfs(1:6, :))); m2 = max(max(sfs(7:12, :)));
else
    m1 = max(sfl(1:11)); m2 = max(sfl(12:21));
end
ep = true; k = 0;
for kk = 0:15
    if m1 < 2^slen1(kk+1) && m2 < 2^slen2(kk+1), ep = false; k = kk; break; end
end
end

function [xf_l, xf_s] = calc_noise(xa, ix, paso, corto, B)
% Ruido por banda en el dominio amplificado: media de (|xr| - |ix|^(4/3) 2^(paso/4))^2.
% Corto: por ventana, sin subblock_gain (hallazgo V). Largo: sfb 0..20; corto: sfb 0..11.
step = 2^(paso/4);
xf_l = zeros(21,1); xf_s = zeros(12,3);
if ~corto
    for sfb = 0:20
        idx = B.largo(sfb+1)+1 : B.largo(sfb+2);
        t = abs(xa(idx)) - ix(idx).^(4/3) * step;
        xf_l(sfb+1) = sum(t.^2) / numel(idx);
    end
else
    for w = 0:2
        for sfb = 0:11
            k = B.corto(sfb+1) : B.corto(sfb+2) - 1; idx = 3*k + w + 1;
            t = abs(xa(idx)) - ix(idx).^(4/3) * step;
            xf_s(sfb+1, w+1) = sum(t.^2) / numel(idx);
        end
    end
end
end
