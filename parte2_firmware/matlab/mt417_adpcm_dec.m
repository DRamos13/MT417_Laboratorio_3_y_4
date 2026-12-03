function y = mt417_adpcm_dec(by, n, variante, blockAlign)
%MT417_ADPCM_DEC Decodificador IMA ADPCM mono (referencia del P10(c)).
%   y = mt417_adpcm_dec(by, n)                     bytes del chunk data -> n muestras (double, enteros int16)
%   y = mt417_adpcm_dec(by, n, variante)           variante 'ima' (por defecto): cada termino truncado, como el
%                                                  estandar IMA, ima_adpcm.c y sox. 'conjunta': d = ((2|c|+1) D) >> 3,
%                                                  la ec. (11) con un solo redondeo, como el decodificador de ffmpeg.
%   y = mt417_adpcm_dec(by, n, variante, blockAlign)  otro nBlockAlign (por defecto 256)
%   Con n = [] se devuelven todas las muestras de los bloques (incluido el relleno del ultimo).
%   Compatible con MATLAB R2021a, sin toolboxes.
if nargin < 3 || isempty(variante), variante = 'ima'; end
if nargin < 4 || isempty(blockAlign), blockAlign = 256; end
conjunta = strcmpi(variante, 'conjunta');
assert(conjunta || strcmpi(variante, 'ima'), 'variante: ''ima'' o ''conjunta''');
[P, T] = mt417_ima_tablas();
by = double(by(:)); nb = floor(numel(by) / blockAlign);
MB = 1 + 2*(blockAlign - 4);
y = zeros(nb*MB, 1); m = 0;
for b = 1:nb
    q = by((b-1)*blockAlign + (1:blockAlign));
    pred = q(1) + 256*q(2); if pred >= 32768, pred = pred - 65536; end
    i = q(3); assert(i <= 88, 'Bloque %d: indice %d fuera de rango (archivo corrupto)', b, i);
    m = m + 1; y(m) = pred;
    cods = [mod(q(5:end), 16).'; floor(q(5:end) / 16).'];   % nibble bajo primero
    cods = cods(:);
    for j = 1:numel(cods)
        c = cods(j); D = P(i+1);
        if conjunta
            d = floor((2*mod(c, 8) + 1) * D / 8);
        else
            d = floor(D/8);
            if bitand(c, 4), d = d + D;          end
            if bitand(c, 2), d = d + floor(D/2); end
            if bitand(c, 1), d = d + floor(D/4); end
        end
        if c >= 8, pred = pred - d; else, pred = pred + d; end
        pred = min(max(pred, -32768), 32767);
        i = min(max(i + T(c+1), 0), 88);
        m = m + 1; y(m) = pred;
    end
end
if ~isempty(n), assert(n <= m, 'Se piden %d muestras y los bloques tienen %d', n, m); y = y(1:n); end
end
