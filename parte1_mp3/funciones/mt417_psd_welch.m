function [P, f] = mt417_psd_welch(x, fs, Nw)
% MT417_PSD_WELCH  Periodograma promediado (Welch) sin toolbox.
% Autor: Daniel Ramos
%   [P, f] = mt417_psd_welch(x, fs, Nw): ventana Hann de Nw puntos, 50 % de solape,
%   espectro unilateral en unidades/Hz.
    w = 0.5 - 0.5*cos(2*pi*(0:Nw-1)'/Nw);       % Hann periodica
    paso = Nw/2;
    nSeg = floor((numel(x)-Nw)/paso) + 1;
    acum = zeros(Nw,1);
    for k = 1:nSeg
        seg = x((k-1)*paso + (1:Nw)) .* w;
        acum = acum + abs(fft(seg)).^2;
    end
    P = acum(1:Nw/2+1) / (nSeg * fs * sum(w.^2));
    P(2:end-1) = 2*P(2:end-1);                  % espectro unilateral
    f = (0:Nw/2)'*fs/Nw;
end
