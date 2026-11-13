function [e1, e2] = mt417_cond8(a, b)
% MT417_COND8  Condicion (8) en una zona de solapamiento de N muestras.
% Autor: Daniel Ramos
%   a : cola del bloque anterior, a(n) = wa[N+n], n = 0..N-1
%   b : cabeza del bloque siguiente, b(n) = wb[n]
%   e1 = max | a(n)^2 + b(n)^2 - 1 |
%   e2 = max | a(n) a(N-1-n) - b(n) b(N-1-n) |
a = a(:);  b = b(:);
e1 = max(abs(a.^2 + b.^2 - 1));
e2 = max(abs(a .* flipud(a) - b .* flipud(b)));
end
