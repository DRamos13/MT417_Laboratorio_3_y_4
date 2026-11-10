function T = mt417_tonalidad(energia, cw, P)
% MT417_TONALIDAD  Particiones, dispersion, tonalidad y SNR requerida (P2(c)).
% Autor: Daniel Ramos
%   T = mt417_tonalidad(energia, cw, P)
%   energia : 513 x 1, |X|^2 de la FFT larga (escala de enteros de 16 bits)
%   cw      : 513 x 1, impredictibilidad por linea (mt417_impredictibilidad)
%   P       : tablas (mt417_cargar_psy_data)
% Como l3psy.c de dist10 (Layer III):
%   eb[b]  = sum_{j en b} e[j]            cb[b]  = sum_{j en b} c[j] e[j]
%   ecb[b] = sum_k s3[b][k] eb[k]         ctb[b] = sum_k s3[b][k] cb[k]
%   cbb = max(ctb/ecb, 0.01);  tbb = -0.299 - 0.43 ln(cbb), acotado a [0, 1]
%   SNR[b] = max(minval[b], 29 tbb + 6 (1 - tbb))      [dB]
% Las lineas sin particion (tp = 0) se excluyen del modelo.
energia = energia(:);  cw = cw(:);
nB = numel(P.largo.numlines);
eb = zeros(nB,1);  cb = zeros(nB,1);
for b = 1:nB
    j = P.largo.ini(b):P.largo.fin(b);
    eb(b) = sum(energia(j));
    cb(b) = sum(cw(j) .* energia(j));
end
ecb = P.s3_l * eb;
ctb = P.s3_l * cb;
cbb = zeros(nB,1);
ok = ecb ~= 0;
cbb(ok) = log(max(ctb(ok) ./ ecb(ok), 0.01));     % ecb = 0 -> log = 0
tbb = min(1, max(0, -0.299 - 0.43*cbb));
SNR = max(P.largo.minval(:), 29*tbb + 6*(1 - tbb));
T.eb = eb;  T.cb = cb;  T.ecb = ecb;  T.ctb = ctb;
T.cbb = exp(cbb);  T.tbb = tbb;  T.SNR = SNR;
end
