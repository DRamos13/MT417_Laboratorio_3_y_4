function ix = mt417_quantize(xr, paso, block_type, mixed, subblock_gain, cfg)
%MT417_QUANTIZE Cuantificador no uniforme de Layer III: ix = nint((|xr|/Delta)^0.75 - 0.0946).
%   ix = mt417_quantize(xr, paso)                      bloque largo
%   ix = mt417_quantize(xr, paso, block_type, mixed, subblock_gain, cfg)
%
%   xr             576 x 1 en el orden de dist10: bloque largo 18*sb + k; bloque corto 3*k + w
%                  (k = 0..191 por ventana w = 0..2). Ya con los factores de escala aplicados
%                  (ver mt417_aplicar_escalas): el lazo externo amplifica xr, no cambia el paso.
%   paso           quantizerStepSize = global_gain - 210 (entero). Delta = 2^(paso/4).
%   block_type     0 normal, 1 inicio, 2 corto, 3 parada (por defecto 0)
%   mixed          0 (por defecto). Los bloques mixtos no se usan (dist10 tampoco los genera).
%   subblock_gain  1 x 3, solo para bloque corto (por defecto [0 0 0])
%   cfg.offset     0.0946 por defecto (el valor de la norma: umbral 0.5 -> 0.5946 en el dominio
%                  comprimido); se puede cambiar para el experimento del inciso 4(a)
%   cfg.potencia   0.75 por defecto
%
%   Devuelve la MAGNITUD |ix| (columna 576 x 1), como el quantize() de dist10; el signo de xr
%   se transmite aparte (un bit por valor distinto de cero en el flujo, ver Huffman).
%
%   Subblock_gain: el decodificador (ec. 10 y decode.c) multiplica por 2^(-2*sbg), es decir,
%   el paso de reconstruccion de la ventana w es 2^((global_gain-210-8*sbg(w))/4). Aqui se
%   usa ese signo (-8). El quantize() de dist10 usa +8 (hallazgo X): es una inconsistencia
%   latente, porque dist10 siempre deja subblock_gain = 0. cfg.signo_sbg = +8 la reproduce.
%   Compatible con MATLAB R2021a.
% Origen: Problema 4 del grupo (W. G. Taipe), validado contra dist10; adaptado al repositorio de D. Ramos.
if nargin < 3 || isempty(block_type), block_type = 0; end
if nargin < 4 || isempty(mixed), mixed = 0; end
if nargin < 5 || isempty(subblock_gain), subblock_gain = [0 0 0]; end
if nargin < 6, cfg = struct(); end
if ~isfield(cfg, 'offset'),     cfg.offset = 0.0946;  end
if ~isfield(cfg, 'potencia'),   cfg.potencia = 0.75;  end
if ~isfield(cfg, 'signo_sbg'),  cfg.signo_sbg = -8;   end
assert(numel(xr) == 576, 'mt417_quantize: xr debe tener 576 lineas');
assert(mixed == 0, 'mt417_quantize: bloques mixtos no implementados (ni dist10 los usa)');
xr = xr(:);
ix = zeros(576, 1);
if block_type ~= 2
    ix = redondear(abs(xr) / 2^(paso/4), cfg);
else
    for w = 0:2
        idx = (0:191)' * 3 + w + 1;                       % lineas de la ventana w
        delta = 2^((paso + cfg.signo_sbg * subblock_gain(w+1)) / 4);
        ix(idx) = redondear(abs(xr(idx)) / delta, cfg);
    end
end
end

function q = redondear(y, cfg)
% nint de dist10: redondeo al entero mas cercano (mitades hacia arriba en magnitud)
q = round(y.^cfg.potencia - cfg.offset);
q(q < 0) = 0;                       % evita -0 y valores negativos (no ocurren con offset <= 0.5)
end
