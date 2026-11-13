function golpes = mt417_detectar_ataques(x, fs, cfg)
% MT417_DETECTAR_ATAQUES  Instantes de ataque por envolvente (mismo criterio que p3f0).
% Autor: Daniel Ramos
%   golpes = mt417_detectar_ataques(x, fs, cfg)
%   Envolvente = media movil de |x| en 10 ms (441 muestras); ataque = cruce ascendente del 10 %
%   del maximo de la envolvente, separados al menos 100 ms; luego se adelanta al primer |x| que supera
%   ese mismo umbral dentro de los 10 ms previos (la media movil retrasa el cruce). Indices base 1.
%   cfg.umbral (0.1), cfg.separacion (0.1 s), cfg.ventana (0.01 s).
if nargin < 3, cfg = struct(); end
if ~isfield(cfg, 'umbral'), cfg.umbral = 0.1; end
if ~isfield(cfg, 'separacion'), cfg.separacion = 0.1; end
if ~isfield(cfg, 'ventana'), cfg.ventana = 0.01; end
n = round(cfg.ventana*fs);
env = filter(ones(n,1)/n, 1, abs(x(:)));  umb = cfg.umbral*max(env);
cruce = find(env(2:end) > umb & env(1:end-1) <= umb);
golpes = cruce(diff([-Inf; cruce]) > cfg.separacion*fs);
% la media movil retrasa el cruce: se adelanta al primer |x| > umb dentro de los n previos
ax = abs(x(:));
for q = 1:numel(golpes)
    i0 = max(1, golpes(q) - n);
    k = find(ax(i0:golpes(q)) > umb, 1);
    if ~isempty(k), golpes(q) = i0 + k - 1; end
end
end
