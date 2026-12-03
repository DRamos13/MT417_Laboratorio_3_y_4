function [P, f] = mt417_psd_media(x, fs, nfft)
%MT417_PSD_MEDIA Densidad espectral de potencia por Welch (Hann, 50 % de solapamiento), sin toolboxes.
%   [P, f] = mt417_psd_media(x, fs)  (nfft = 4096 por defecto); P unilateral en unidades^2/Hz.
if nargin < 3, nfft = 4096; end
x = x(:); w = 0.5 - 0.5*cos(2*pi*(0:nfft-1).'/nfft); H = nfft/2;
nt = floor((numel(x) - nfft) / H) + 1; P = zeros(nfft/2 + 1, 1);
for q = 1:nt
    X = fft(w .* x((q-1)*H + (1:nfft))); P = P + abs(X(1:nfft/2 + 1)).^2;
end
P = P / (nt * fs * sum(w.^2)); P(2:end-1) = 2 * P(2:end-1);
f = (0:nfft/2).' * fs / nfft;
end
