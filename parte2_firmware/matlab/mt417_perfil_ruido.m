function sigma = mt417_perfil_ruido(r, J, tipo, N)
%MT417_PERFIL_RUIDO Desviacion del ruido en cada nivel de detalle de la DWT, medida en una grabacion SIN senal.
%   sigma = mt417_perfil_ruido(r, J, tipo, N)  ->  [s_1 ... s_J], s_j = mediana(|d_j|)/0.6745 sobre todas las tramas.
%   Es la calibracion que haria el equipo en silencio (como la captura del P7(d)): con ruido coloreado (el de la casa
%   esta debajo de 4 kHz) cada nivel tiene su propia desviacion y d1 sola no la representa.
%   Compatible con MATLAB R2021a, sin toolboxes.
if nargin < 2, J = 5; end
if nargin < 3, tipo = 'db2'; end
if nargin < 4, N = 1024; end
r = r(:); nt = floor(numel(r) / N); D = cell(1, J);
for q = 1:nt
    c = mt417_dwt(r((q-1)*N + (1:N)), J, tipo);
    for j = 1:J, D{j} = [D{j}; c(N/2^j + (1:N/2^j))]; end
end
sigma = zeros(1, J);
for j = 1:J, sigma(j) = median(abs(D{j})) / 0.6745; end
end
