function [c, L] = mt417_dwt(x, J, tipo, metodo)
%MT417_DWT Transformada wavelet discreta de J niveles, extension periodica (Problema 13(b)).
%   [c, L] = mt417_dwt(x, J, tipo)            tipo 'haar' o 'db2' (Daubechies de 4 coeficientes), por lifting
%   [c, L] = mt417_dwt(x, J, tipo, 'conv')    la misma transformada por convolucion y diezmado (para comparar)
%   x: vector de longitud N divisible por 2^J (p. ej. una trama de 1024 con J = 5).
%   c = [a_J; d_J; d_(J-1); ...; d_1] (orden de Mallat, como wavedec);  L = [N/2^J, N/2^J, N/2^(J-1), ..., N/2, N].
%   Lifting (Daubechies y Sweldens, 1998), con e = x[2n], o = x[2n+1]:
%     Haar:  d = o - e;  s = e + d/2;               a = sqrt(2) s,  d = d / sqrt(2)
%     db2:   s1 = e + sqrt(3) o
%            d1 = o - (sqrt(3)/4) s1[n] - ((sqrt(3)-2)/4) s1[n-1]
%            s2 = s1 - d1[n+1]
%            a = (sqrt(3)-1)/sqrt(2) s2,   d = (sqrt(3)+1)/sqrt(2) d1
%   Convolucion equivalente (verificada al error de redondeo): a[n] = sum h[m] x[2n+m], d[n] = sum g[m] x[2n-2+m],
%     h = [1+r3, 3+r3, 3-r3, 1-r3]/(4 sqrt 2) (r3 = sqrt 3), g = [-h4, h3, -h2, h1];  Haar: h = [1 1]/sqrt2, g = [-1 1]/sqrt2.
%   La transformada es ortonormal: conserva la energia (Parseval) y su inversa es su traspuesta.
%   Compatible con MATLAB R2021a, sin toolboxes (no usa la Wavelet Toolbox).
if nargin < 4 || isempty(metodo), metodo = 'lifting'; end
x = x(:); N = numel(x);
assert(mod(N, 2^J) == 0, 'La longitud (%d) debe ser divisible por 2^J = %d', N, 2^J);
c = zeros(N, 1); a = x; L = zeros(J + 2, 1); L(end) = N;
for j = 1:J
    if strcmpi(metodo, 'lifting'), [a, d] = nivel_lifting(a, tipo); else, [a, d] = nivel_conv(a, tipo); end
    c(numel(a) + (1:numel(d))) = d;              % d_j ocupa [N/2^j + 1, N/2^(j-1)]
    L(J + 2 - j) = numel(d);
end
c(1:numel(a)) = a; L(1) = numel(a);
end

function [a, d] = nivel_lifting(x, tipo)
e = x(1:2:end); o = x(2:2:end);
switch lower(tipo)
    case 'haar'
        d = o - e; s = e + d / 2;
        a = sqrt(2) * s; d = d / sqrt(2);
    case 'db2'
        r3 = sqrt(3);
        s1 = e + r3 * o;
        d1 = o - (r3/4) * s1 - ((r3 - 2)/4) * circshift(s1, 1);    % s1[n-1]
        s2 = s1 - circshift(d1, -1);                                % d1[n+1]
        a = (r3 - 1)/sqrt(2) * s2; d = (r3 + 1)/sqrt(2) * d1;
    otherwise
        error('tipo: ''haar'' o ''db2''');
end
end

function [a, d] = nivel_conv(x, tipo)
[h, g, og] = mt417_filtros_wavelet(tipo);
N = numel(x); n = (0:N/2-1).';
a = zeros(N/2, 1); d = zeros(N/2, 1);
for m = 0:numel(h)-1
    a = a + h(m+1) * x(mod(2*n + m, N) + 1);
    d = d + g(m+1) * x(mod(2*n + og + m, N) + 1);
end
end
