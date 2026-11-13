function L = mt417_p4d_huffman_longitudes(p)
% Longitudes de un codigo de Huffman optimo para las probabilidades p (vector, todas > 0).
n = numel(p);
if n == 1, L = 1; return; end
peso = p(:)'; padre = zeros(1, 2*n - 1); activo = true(1, 2*n - 1); activo(n+1:end) = false;
peso = [peso zeros(1, n - 1)];
for m = n+1:2*n-1
    idx = find(activo); [~, o] = sort(peso(idx)); a = idx(o(1)); b = idx(o(2));
    peso(m) = peso(a) + peso(b); padre(a) = m; padre(b) = m; activo(a) = false; activo(b) = false; activo(m) = true;
end
L = zeros(n, 1);
for i = 1:n
    j = i; d = 0; while padre(j) ~= 0, j = padre(j); d = d + 1; end
    L(i) = d;
end
end
