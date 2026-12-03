function a = mt417_adler32(by)
%MT417_ADLER32 Suma de verificacion Adler-32 (zlib, RFC 1950) de un vector de bytes, como texto hexadecimal.
%   Sirve para comparar la salida de MATLAB con la del C (adpcm_pc info) sin mover archivos binarios.
%   A = 1 + sum(b) mod 65521,  B = sum_{k=1..n} (1 + b(1) + ... + b(k)) mod 65521,  Adler = B*65536 + A.
%   Vectorizado en tramos de 5000 bytes para que las sumas sean exactas en doble precision.
by = double(by(:)); A = 1; B = 0;
for k0 = 1:5000:numel(by)
    q = by(k0 : min(k0 + 4999, numel(by)));
    B = mod(B + numel(q) * A + sum(cumsum(q)), 65521);
    A = mod(A + sum(q), 65521);
end
a = sprintf('%08X', B * 65536 + A);
end
