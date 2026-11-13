function xr = mt417_mdct_reconstruir(z, w, K, N)
% MT417_MDCT_RECONSTRUIR  Autor: Daniel Ramos
% MDCT + IMDCT + ventana de sintesis + solapamiento y suma (salto N), con N ceros a cada lado.
L = numel(z);
zp = [zeros(N,1); z; zeros(N,1)];
acc = zeros(size(zp));
for b = 1:(numel(zp)/N - 1)
    idx = (b-1)*N + (1:2*N);
    X = K*(w .* zp(idx));
    acc(idx) = acc(idx) + w .* ((2/N) * (K.' * X));
end
xr = acc(N + (1:L));
end
