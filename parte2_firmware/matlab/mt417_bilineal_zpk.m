function sos = mt417_bilineal_zpk(za, pa, ka, fs)
%MT417_BILINEAL_ZPK Bilineal s = 2 fs (1 - z^-1)/(1 + z^-1) de un filtro analogico en forma
%   ceros-polos-ganancia y agrupacion en secciones de segundo orden (SOS).
%   za, pa: ceros y polos analogicos [rad/s] (la predistorsion se aplica al disenar pa con
%   Omega_c = 2 fs tan(pi fc / fs)); ka: ganancia analogica.
%   sos: L x 6, cada fila [b0 b1 b2 1 a1 a2]. La ganancia se reparte por igual entre secciones.
c  = 2 * fs;
za = za(:); pa = pa(:);
zd = (c + za) ./ (c - za);
pd = (c + pa) ./ (c - pa);
zd = [zd; -ones(numel(pa) - numel(za), 1)];          % ceros en el infinito -> z = -1
kd = real(ka * prod(c - za) / prod(c - pa));
pp = agrupar(pd); zz = agrupar(zd);
L  = size(pp, 1);
sos = zeros(L, 6);
g = abs(kd)^(1 / L);
for k = 1:L
    bq = real(poly(zz{k})); aq = real(poly(pp{k}));
    bq = [bq, zeros(1, 3 - numel(bq))]; aq = [aq, zeros(1, 3 - numel(aq))];
    sos(k, :) = [g * bq, aq];
end
sos(1, 1:3) = sign(kd) * sos(1, 1:3);
end

function grupos = agrupar(r)
% Junta raices conjugadas en pares y las reales de dos en dos (la ultima puede quedar sola).
tol = 1e-9;
cpx = r(imag(r) > tol);
rea = real(r(abs(imag(r)) <= tol));
[~, i] = sort(abs(cpx), 'descend'); cpx = cpx(i);   % primero las mas cercanas a |z| = 1
grupos = {};
for k = 1:numel(cpx), grupos{end+1} = [cpx(k); conj(cpx(k))]; end %#ok<AGROW>
rea = sort(rea);
k = 1;
while k <= numel(rea)
    if k < numel(rea), grupos{end+1} = rea(k:k+1); k = k + 2; %#ok<AGROW>
    else, grupos{end+1} = rea(k); k = k + 1; end %#ok<AGROW>
end
grupos = grupos(:);
end
