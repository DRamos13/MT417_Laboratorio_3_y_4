function [snrG, snrS] = mt417_snr_seg(x, y, L)
% MT417_SNR_SEG  SNR global y SNR segmentada (Problema 6(b)).
% Autor: Daniel Ramos
%   [snrG, snrS] = mt417_snr_seg(x, y, L)   x original, y reconstruida YA alineada, L muestras por segmento
%   snrG = 10 log10(sum x^2 / sum e^2).
%   snrS = media de la SNR de cada segmento de L muestras, recortada a [-10, 35] dB; se omiten los segmentos
%   con energia 60 dB por debajo del segmento mas fuerte (silencios), como es habitual en la literatura.
if nargin < 3, L = 576; end
x = x(:); y = y(:); n = min(numel(x), numel(y)); x = x(1:n); e = y(1:n) - x;
snrG = 10*log10(sum(x.^2) / max(sum(e.^2), realmin));
nS = floor(n/L);  Ex = zeros(nS,1);  Ee = zeros(nS,1);
for k = 1:nS
    i = (k-1)*L + (1:L);  Ex(k) = sum(x(i).^2);  Ee(k) = sum(e(i).^2);
end
v = Ex > 1e-6*max(Ex);
s = 10*log10(Ex(v) ./ max(Ee(v), realmin));
snrS = mean(min(max(s, -10), 35));
end
