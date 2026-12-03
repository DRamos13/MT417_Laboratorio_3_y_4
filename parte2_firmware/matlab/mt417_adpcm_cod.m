function [by, info] = mt417_adpcm_cod(x)
%MT417_ADPCM_COD Codificador IMA ADPCM mono por bloques de 256 bytes (referencia del P10(c)).
%   [by, info] = mt417_adpcm_cod(x)
%     x    senal en enteros de 16 bits (int16 o double en [-32768, 32767]), vector
%     by   bytes del chunk data (uint8, columna): ceil(N/505) bloques de 256 bytes
%     info .n (muestras), .nbloques, .xr (reconstruccion del codificador = salida del decodificador),
%          .paso (Delta usado en cada muestra), .indice (i[n]), .codigo (c[n], NaN en las cabeceras),
%          .error (e[n] = x[n] - xr[n-1], el error de prediccion antes de cuantizar)
%   Mismo algoritmo, bit a bit, que ima_codificar_bloque() en componentes/mt417_codec/ima_adpcm.c:
%     cabecera de bloque = x[0] exacta (int16 LE), indice i, 0; luego 504 codigos de 4 bits, nibble bajo primero.
%     El ultimo bloque se rellena repitiendo la ultima muestra.
%   Ecuacion (11) con sgn(c3) = 1 - 2 c3 y cada termino truncado como en el estandar:
%     d = (1 - 2 c3) (D*c2 + floor(D/2)*c1 + floor(D/4)*c0 + floor(D/8))
%   Compatible con MATLAB R2021a, sin toolboxes.
[P, T] = mt417_ima_tablas();
x = double(x(:)); N = numel(x);
assert(N >= 1 && all(x == round(x)) && all(x >= -32768 & x <= 32767), 'x debe ser enteros de 16 bits');
MB = 505; nb = ceil(N / MB);
xp = [x; repmat(x(end), nb*MB - N, 1)];                 % relleno con la ultima muestra
by = zeros(256, nb);
xr = zeros(nb*MB, 1); paso = zeros(nb*MB, 1); ind = zeros(nb*MB, 1); cod = nan(nb*MB, 1); err = zeros(nb*MB, 1);
i = 0;                                                  % el indice pasa de un bloque al siguiente
for b = 1:nb
    k0 = (b-1)*MB;
    pred = xp(k0 + 1);
    v = mod(pred, 65536);                                % int16 -> dos bytes little endian
    by(1:4, b) = [mod(v, 256); floor(v / 256); i; 0];
    xr(k0 + 1) = pred; paso(k0 + 1) = P(i+1); ind(k0 + 1) = i;
    c = zeros(504, 1);
    for j = 2:MB
        D = P(i+1);
        e = xp(k0 + j) - pred; err(k0 + j) = e;
        cc = 0;
        if e < 0, cc = 8; e = -e; end
        if e >= D,           cc = cc + 4; e = e - D;           end
        if e >= floor(D/2),  cc = cc + 2; e = e - floor(D/2);  end
        if e >= floor(D/4),  cc = cc + 1;                      end
        % reconstruccion (identica a la del decodificador)
        d = floor(D/8);
        if bitand(cc, 4), d = d + D;          end
        if bitand(cc, 2), d = d + floor(D/2); end
        if bitand(cc, 1), d = d + floor(D/4); end
        if cc >= 8, pred = pred - d; else, pred = pred + d; end
        pred = min(max(pred, -32768), 32767);
        paso(k0 + j) = D; ind(k0 + j) = i; cod(k0 + j) = cc; xr(k0 + j) = pred;
        i = min(max(i + T(cc+1), 0), 88);
        c(j-1) = cc;
    end
    by(5:256, b) = c(1:2:end) + 16 * c(2:2:end);        % nibble bajo = muestra par (la primera)
end
by = uint8(by(:));
info = struct('n', N, 'nbloques', nb, 'xr', xr(1:N), 'paso', paso(1:N), 'indice', ind(1:N), ...
              'codigo', cod(1:N), 'error', err(1:N));
end
