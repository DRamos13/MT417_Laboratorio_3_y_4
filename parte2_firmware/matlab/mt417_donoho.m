function [y, info] = mt417_donoho(x, opciones)
%MT417_DONOHO Eliminacion de ruido por umbralado suave de coeficientes wavelet (Donoho y Johnstone [39, 40]).
%   y = mt417_donoho(x)                  db2, J = 5, tramas de 1024, umbral universal, bordes por solapamiento
%   [y, info] = mt417_donoho(x, opciones)
%     opciones.tipo      'db2' (por defecto) o 'haar'
%     opciones.J         niveles (5)          opciones.N   longitud de trama (1024)
%     opciones.borde     'periodica'  tramas independientes con extension periodica (la mas simple)
%                        'simetrica'  cada trama se refleja: [x; flip(x)] (2N) y se queda la primera mitad
%                        'solapada'   tramas con 50 % de solapamiento, ventana de Hann en la sintesis y suma
%                                     (Hann periodica a 50 % suma exactamente 1: sin umbral, reconstruccion perfecta)
%     opciones.umbral    'universal'  lambda = s * sqrt(2 ln N), s = mediana(|d1|)/0.6745, el mismo en todos los
%                                     niveles de detalle (supone ruido BLANCO) - la del enunciado
%                        'por_nivel'  s_j = mediana(|d_j|)/0.6745 en cada nivel (ruido coloreado)
%     opciones.alfa      factor sobre lambda (1 = umbral universal; < 1 = umbral mas bajo, quita menos senal)
%     opciones.sigma     vector de J desviaciones del RUIDO por nivel [s_1 ... s_J], medidas antes en silencio
%                        (perfil de ruido; ver mt417_perfil_ruido). Si se da, lambda_j = alfa s_j sqrt(2 ln N).
%   El umbral se aplica solo a los detalles d1..dJ (la aproximacion a_J no se toca), con la regla suave
%   eta(c) = sign(c) max(|c| - lambda, 0).   info.lambda: umbral medio por trama; info.cero: % de detalles anulados.
%   Compatible con MATLAB R2021a, sin toolboxes.
if nargin < 2, opciones = struct(); end
def = struct('tipo', 'db2', 'J', 5, 'N', 1024, 'borde', 'solapada', 'umbral', 'universal', 'alfa', 1, 'sigma', []);
for c = fieldnames(def).', if ~isfield(opciones, c{1}), opciones.(c{1}) = def.(c{1}); end, end
x = x(:); L = numel(x); N = opciones.N; J = opciones.J;
lam = []; cero = [];
switch lower(opciones.borde)
    case 'periodica'
        nt = ceil(L / N); xp = [x; zeros(nt*N - L, 1)]; y = zeros(size(xp));
        for q = 1:nt
            i = (q-1)*N + (1:N);
            [y(i), l, z] = trama(xp(i), opciones, N); lam(end+1) = l; cero(end+1) = z; %#ok<AGROW>
        end
    case 'simetrica'
        nt = ceil(L / N); xp = [x; zeros(nt*N - L, 1)]; y = zeros(size(xp));
        for q = 1:nt
            i = (q-1)*N + (1:N);
            [v, l, z] = trama([xp(i); flipud(xp(i))], opciones, N); y(i) = v(1:N); lam(end+1) = l; cero(end+1) = z; %#ok<AGROW>
        end
    case 'solapada'
        H = N/2; w = 0.5 - 0.5*cos(2*pi*(0:N-1).'/N);              % Hann periodica: w(n) + w(n + N/2) = 1
        xp = [zeros(H, 1); x; zeros(N, 1)]; nt = floor((numel(xp) - N) / H) + 1; y = zeros(size(xp));
        for q = 1:nt
            i = (q-1)*H + (1:N);
            [v, l, z] = trama(xp(i), opciones, N); y(i) = y(i) + w .* v; lam(end+1) = l; cero(end+1) = z; %#ok<AGROW>
        end
        y = y(H + 1 : end);
    otherwise
        error('borde: periodica, simetrica o solapada');
end
y = y(1:L);
info = struct('lambda', mean(lam), 'cero', mean(cero), 'tramas', numel(lam));
end

function [y, lam, cero] = trama(x, o, N)
% DWT, umbral suave en los detalles, IDWT. N es la longitud de la trama ORIGINAL (para lambda).
M = numel(x); c = mt417_dwt(x, o.J, o.tipo);
nA = M / 2^o.J; d1 = c(M/2 + 1 : M);
s = median(abs(d1)) / 0.6745;
lam = o.alfa * s * sqrt(2 * log(N)); tot = 0; nz = 0;
for j = 1:o.J
    i = M/2^j + (1:M/2^j);
    if ~isempty(o.sigma), lj = o.alfa * o.sigma(j) * sqrt(2 * log(N));
    elseif strcmpi(o.umbral, 'por_nivel'), lj = o.alfa * median(abs(c(i))) / 0.6745 * sqrt(2 * log(N));
    else, lj = lam; end
    c(i) = sign(c(i)) .* max(abs(c(i)) - lj, 0);
    tot = tot + numel(i); nz = nz + sum(c(i) == 0);
end
assert(nA >= 1);
y = mt417_idwt(c, o.J, o.tipo); cero = 100 * nz / tot;
end
