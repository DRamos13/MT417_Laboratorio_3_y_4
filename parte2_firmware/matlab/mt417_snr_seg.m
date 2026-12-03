function [snr, snrseg] = mt417_snr_seg(x, y)
%MT417_SNR_SEG SNR global y SNR segmentada (tramos de 20 ms a 44.1 kHz = 882 muestras) de y respecto de x.
%   Misma definicion que mt417_metricas_calidad (Parte I): cada tramo se limita a [-10, 35] dB y se omiten los
%   tramos casi silenciosos (energia < 1e-10 por muestra en escala +-1). Compatible con MATLAB R2021a.
x = x(:); y = y(:); e = x - y;
snr = 10 * log10(sum(x.^2) / max(sum(e.^2), eps));
L = 882; nS = floor(numel(x) / L); v = nan(nS, 1);
for q = 1:nS
    i = (q-1)*L + (1:L);
    if mean(x(i).^2) < 1e-10, continue; end
    v(q) = min(max(10 * log10(sum(x(i).^2) / max(sum(e(i).^2), eps)), -10), 35);
end
snrseg = mean(v(~isnan(v)));
end
