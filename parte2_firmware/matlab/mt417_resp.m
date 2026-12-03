function H = mt417_resp(b, a, f, fs)
%MT417_RESP Respuesta en frecuencia H(e^jw) en las frecuencias f [Hz] (sustituto de freqz).
%   H = mt417_resp(b, a, f, fs)   para un filtro b/a
%   H = mt417_resp(sos, [], f, fs) para una cascada SOS (filas [b0 b1 b2 1 a1 a2])
f = f(:).';
zi = exp(-1j * 2 * pi * f / fs);                     % z^-1
if isempty(a) && size(b, 2) == 6
    H = ones(size(f));
    for k = 1:size(b, 1)
        H = H .* evalua(b(k, 1:3), zi) ./ evalua(b(k, 4:6), zi);
    end
else
    H = evalua(b, zi) ./ evalua(a, zi);
end
end

function v = evalua(c, zi)
v = zeros(size(zi));
for k = numel(c):-1:1, v = v .* zi + c(k); end       % Horner en z^-1
end
