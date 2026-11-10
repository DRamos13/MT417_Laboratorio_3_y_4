function [U, st] = mt417_umbral(T, P, st)
% MT417_UMBRAL  Umbral de enmascaramiento, control de pre-eco y SMR por banda sfb.
% Autor: Daniel Ramos
%   [U, st] = mt417_umbral(T, P, st)
%   T  : salida de mt417_tonalidad (eb, ecb, SNR, ...)
%   P  : tablas (mt417_cargar_psy_data)
%   st : struct con nb1, nb2 (umbrales de los 2 granulos previos); [] al inicio
% Como l3psy.c de dist10 (bloques largos):
%   nb[b]  = ecb[b] * norm[b] * 10^(-SNR[b]/10)
%   thr[b] = max(qthr[b], min(nb[b], 2 nb_1[b], 16 nb_2[b]))     (pre-eco)
%   por banda sfb: en = w1 eb[bu] + w2 eb[bo] + sum_{bu<b<bo} eb[b]; thm igual con thr
%   ratio = thm/en (0 si en = 0);   SMR = -10 log10(ratio)  [dB]
% La distorsion admisible es xmin = ratio * en_xr / bw, con en_xr = suma de xr^2
% de las lineas MDCT de la banda; se calcula cuando se dispone de xr (Problema 3).
nB = numel(P.largo.numlines);
if nargin < 3 || isempty(st)
    st.nb1 = zeros(nB,1);  st.nb2 = zeros(nB,1);
end
nb  = T.ecb .* P.largo.norm(:) .* 10.^(-T.SNR/10);
thr = max(P.largo.qthr(:), min(nb, min(2*st.nb1, 16*st.nb2)));
st.nb2 = st.nb1;  st.nb1 = nb;

S = P.sfb_l;  nS = numel(S.bu);
en = zeros(nS,1);  thm = zeros(nS,1);  ratio = zeros(nS,1);
for sb = 1:nS
    bu = S.bu(sb);  bo = S.bo(sb);
    en(sb)  = S.w1(sb)*T.eb(bu) + S.w2(sb)*T.eb(bo)  + sum(T.eb(bu+1:bo-1));
    thm(sb) = S.w1(sb)*thr(bu)  + S.w2(sb)*thr(bo)   + sum(thr(bu+1:bo-1));
    if en(sb) ~= 0, ratio(sb) = thm(sb)/en(sb); end
end
SMR = -10*log10(ratio);                    % Inf si ratio = 0
U.nb = nb;  U.thr = thr;  U.en = en;  U.thm = thm;  U.ratio = ratio;  U.SMR = SMR;
end
