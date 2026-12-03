function [b, a] = mt417_bilineal_biquad(Bs, As, f0, fs)
%MT417_BILINEAL_BIQUAD Transformada bilineal con predistorsion de un biquad analogico normalizado.
%   H(s) = (Bs(1) s^2 + Bs(2) s + Bs(3)) / (As(1) s^2 + As(2) s + As(3)), con la frecuencia
%   caracteristica en Omega = 1 rad/s. Se sustituye
%       s = K (1 - z^-1) / (1 + z^-1),   K = 1 / tan(pi f0 / fs),
%   que lleva Omega = 1 exactamente a f = f0 (predistorsion en f0).
%   Devuelve b, a con a(1) = 1.
K  = 1 / tan(pi * f0 / fs);
K2 = K * K;
b = [Bs(1)*K2 + Bs(2)*K + Bs(3), 2*(Bs(3) - Bs(1)*K2), Bs(1)*K2 - Bs(2)*K + Bs(3)];
a = [As(1)*K2 + As(2)*K + As(3), 2*(As(3) - As(1)*K2), As(1)*K2 - As(2)*K + As(3)];
b = b / a(1);
a = a / a(1);
end
