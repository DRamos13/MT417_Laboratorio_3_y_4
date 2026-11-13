function K = mt417_mdct_matriz(N)
% MT417_MDCT_MATRIZ  Matriz N x 2N de la MDCT, ecuacion (6) sin ventana.
% Autor: Daniel Ramos
%   K(k+1,n+1) = cos( pi/(4N) * (2n + 1 + N) * (2k + 1) ),  k = 0..N-1, n = 0..2N-1
%   X = K * (w .* z)            MDCT de un bloque de 2N muestras
%   y = (2/N) * K.' * X         IMDCT; luego se multiplica por w y se solapa/suma
n = 0:2*N-1;  k = (0:N-1).';
K = cos(pi/(4*N) * (2*n + 1 + N) .* (2*k + 1));
end
