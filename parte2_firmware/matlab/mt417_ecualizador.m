function [sos, info] = mt417_ecualizador(g, fs, f0, Q)
%MT417_ECUALIZADOR Coeficientes del ecualizador de tres bandas (low-shelf, peaking, high-shelf).
%   [sos, info] = mt417_ecualizador([gGraves gMedios gAgudos], fs, f0, Q)
%   g en dB (rango del enunciado: -12..+12); f0 por defecto [200 1000 8000] Hz; Q = 0.707.
%   sos: 3 x 6 en el orden [b0 b1 b2 1 a1 a2] (fila 1 low-shelf, 2 peaking, 3 high-shelf).
%   info.coef_espdsp: 3 x 5 en el orden que espera dsps_biquad_f32: [b0 b1 b2 a1 a2].
if nargin < 3 || isempty(f0), f0 = [200 1000 8000]; end
if nargin < 4 || isempty(Q),  Q  = 1/sqrt(2); end
tipos = {'lowshelf', 'peaking', 'highshelf'};
sos = zeros(3, 6);
for k = 1:3
    [b, a] = mt417_rbj(tipos{k}, f0(k), fs, Q, g(k));
    sos(k, :) = [b, a];
end
info.f0 = f0; info.Q = Q; info.g = g; info.fs = fs;
info.coef_espdsp = sos(:, [1 2 3 5 6]);
end
