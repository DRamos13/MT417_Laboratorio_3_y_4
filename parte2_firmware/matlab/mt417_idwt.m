function x = mt417_idwt(c, J, tipo, metodo)
%MT417_IDWT Inversa de mt417_dwt (mismo tipo, mismo J, extension periodica).
%   x = mt417_idwt(c, J, tipo)            por lifting (pasos de mt417_dwt al reves y con el signo cambiado)
%   x = mt417_idwt(c, J, tipo, 'conv')    por convolucion: x = W' c (la transformada es ortonormal)
%   c = [a_J; d_J; ...; d_1] como lo entrega mt417_dwt. Compatible con MATLAB R2021a, sin toolboxes.
if nargin < 4 || isempty(metodo), metodo = 'lifting'; end
c = c(:); N = numel(c);
assert(mod(N, 2^J) == 0, 'La longitud debe ser divisible por 2^J');
a = c(1:N/2^J);
for j = J:-1:1
    d = c(N/2^j + (1:N/2^j));
    if strcmpi(metodo, 'lifting'), a = nivel_lifting_inv(a, d, tipo); else, a = nivel_conv_inv(a, d, tipo); end
end
x = a;
end

function x = nivel_lifting_inv(a, d, tipo)
switch lower(tipo)
    case 'haar'
        s = a / sqrt(2); d = d * sqrt(2);
        e = s - d / 2; o = d + e;
    case 'db2'
        r3 = sqrt(3);
        s2 = a / ((r3 - 1)/sqrt(2)); d1 = d / ((r3 + 1)/sqrt(2));
        s1 = s2 + circshift(d1, -1);
        o = d1 + (r3/4) * s1 + ((r3 - 2)/4) * circshift(s1, 1);
        e = s1 - r3 * o;
    otherwise
        error('tipo: ''haar'' o ''db2''');
end
x = zeros(2*numel(a), 1); x(1:2:end) = e; x(2:2:end) = o;
end

function x = nivel_conv_inv(a, d, tipo)
[h, g, og] = mt417_filtros_wavelet(tipo);
N = 2*numel(a); n = (0:N/2-1).'; x = zeros(N, 1);
for m = 0:numel(h)-1                         % traspuesta del analisis: cada coeficiente reparte su filtro
    ia = mod(2*n + m, N) + 1;      x = x + accumarray(ia, h(m+1) * a, [N 1]);
    id = mod(2*n + og + m, N) + 1; x = x + accumarray(id, g(m+1) * d, [N 1]);
end
end
