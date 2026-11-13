function [SdB, f, t] = mt417_espectrograma(x, fs, N, hop)
% MT417_ESPECTROGRAMA  STFT con ventana de Hann (sin toolbox). Problema 6(c).
% Autor: Daniel Ramos
%   [SdB, f, t] = mt417_espectrograma(x, fs, N, hop)   N = 1024, hop = 256 por defecto
%   SdB (N/2+1 x M): potencia en dB (re 1, senal en +-1), f en Hz, t en s (centro de cada ventana).
if nargin < 3, N = 1024; end
if nargin < 4, hop = 256; end
x = x(:);  w = 0.5 - 0.5*cos(2*pi*(0:N-1)'/N);
M = floor((numel(x) - N)/hop) + 1;  SdB = zeros(N/2+1, M);
for m = 1:M
    seg = x((m-1)*hop + (1:N)) .* w;
    Xf = fft(seg);  SdB(:, m) = 10*log10(abs(Xf(1:N/2+1)).^2 / sum(w.^2) + 1e-20);
end
f = (0:N/2)'*fs/N;  t = ((0:M-1)*hop + N/2)/fs;
end
