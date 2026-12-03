function gd = mt417_retardo_grupo(b, a, f, fs)
%MT417_RETARDO_GRUPO Retardo de grupo [muestras] de b/a (o de una SOS si a = []) en f [Hz].
%   Formula exacta: gd = Re{ sum(n b_n z^-n) / B } - Re{ sum(n a_n z^-n) / A }.
f = f(:).'; zi = exp(-1j * 2 * pi * f / fs);
if isempty(a) && size(b, 2) == 6
    gd = zeros(size(f));
    for k = 1:size(b, 1), gd = gd + uno(b(k,1:3), zi) - uno(b(k,4:6), zi); end
else
    gd = uno(b, zi) - uno(a, zi);
end
end

function g = uno(c, zi)
n = 0:numel(c)-1;
num = zeros(size(zi)); den = zeros(size(zi));
for k = 1:numel(c)
    num = num + n(k) * c(k) * zi.^n(k);
    den = den + c(k) * zi.^n(k);
end
g = real(num ./ den);
end
