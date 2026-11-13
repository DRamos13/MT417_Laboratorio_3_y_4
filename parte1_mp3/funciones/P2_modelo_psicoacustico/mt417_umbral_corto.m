function U = mt417_umbral_corto(Es, P)
% MT417_UMBRAL_CORTO  Umbral de enmascaramiento y ratio por banda sfb para BLOQUES CORTOS.
% Autor: Daniel Ramos
%   U = mt417_umbral_corto(Es, P)
%   Es : 129 x 3, energia de las tres FFT cortas de 256 (info.energia_s de mt417_impredictibilidad)
%   P  : tablas (mt417_cargar_psy_data)
%   U.ratio (12 x 3, banda corta x ventana), U.en, U.thm (12 x 3), U.eb, U.thr (39 x 3)
% Como l3psy.c de dist10 (rama de bloque corto), para cada ventana corta w = 0..2:
%   eb[b]  = sum de la energia de las lineas de la particion corta b
%   ecb    = s3_s * eb                      (dispersion)
%   nb[b]  = ecb[b] * norm_s[b] * 10^(SNR_s[b]/10)   (SNR_s fijo de la tabla, negativo; sin tonalidad)
%   thr[b] = max(qthr_s[b], nb[b])          (sin control de pre-eco: ya hay resolucion temporal)
%   ratio  = thm/en por banda sfb corta (pesos w1, w2 de psy_data_44k_sfb_corto)
% Decision documentada: dist10 usa por error s3 y norm de la tabla LARGA en las primeras 39
% particiones; aqui se usan los de la tabla CORTA (lo que corresponde a la FFT de 256).
% Las lineas sin particion (109..128) se excluyen, igual que en el modelo largo.
nB = numel(P.corto.numlines);
S = P.sfb_s;  nS = numel(S.bu);
part = P.corto.particion(:);  m = part > 0;
U.eb = zeros(nB,3);  U.thr = zeros(nB,3);
U.en = zeros(nS,3);  U.thm = zeros(nS,3);  U.ratio = zeros(nS,3);
for w = 1:3
    eb = accumarray(part(m), Es(m,w), [nB 1]);
    nb = (P.s3_s * eb) .* P.corto.norm(:) .* 10.^(P.corto.SNR(:)/10);
    thr = max(P.corto.qthr(:), nb);
    for sb = 1:nS
        bu = S.bu(sb);  bo = S.bo(sb);
        U.en(sb,w)  = S.w1(sb)*eb(bu)  + S.w2(sb)*eb(bo)  + sum(eb(bu+1:bo-1));
        U.thm(sb,w) = S.w1(sb)*thr(bu) + S.w2(sb)*thr(bo) + sum(thr(bu+1:bo-1));
        if U.en(sb,w) ~= 0, U.ratio(sb,w) = U.thm(sb,w) / U.en(sb,w); end
    end
    U.eb(:,w) = eb;  U.thr(:,w) = thr;
end
end
