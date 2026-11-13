%% MT417 - LABORATORIO 3-4 - PROBLEMA 4(a): cuantificador no uniforme de Layer III
% Autor: Daniel Ramos
% Origen: Problema 4 del grupo (W. G. Taipe), validado contra dist10; adaptado al repositorio de D. Ramos.
% Compatible con MATLAB R2021a o superior. No usa toolboxes.
%
% Cuantificador de la norma (ISO 11172-3, 2.4.3.4.7 y el enunciado, inciso 4(a)):
%       ix = nint( (|xr| / Delta)^(3/4) - 0.0946 ),      Delta = 2^((global_gain-210)/4)
% y recuantificacion del decodificador, ecuacion (10):
%       xr' = sgn(ix) |ix|^(4/3) Delta
% El exponente 3/4 comprime las amplitudes grandes antes de redondear: el paso
% efectivo crece con la amplitud (ruido proporcional a |x|^(1/4)), que es lo que
% conviene porque el oido enmascara mas el ruido bajo una senal fuerte.
%
% Archivos nuevos: mt417_quantize.m, mt417_dequantize.m, mt417_aplicar_escalas.m,
% mt417_pretab.m. Referencias: datos/p4_vectores_dist10_ref.txt (codificador
% dist10 compilado; 31 granulos a 128 kbit/s, tipos de bloque 0, 1, 2 y 3).
%
% Pruebas:
%   V1  Propiedades del cuantificador: ix(0) = 0, monotono, simetrico, umbral
%       0 -> 1 en (0.5946)^(4/3) = 0.5 Delta, niveles de reconstruccion k^(4/3)
%   V2  Bloques cortos: con subblock_gain la ventana w usa el paso 2^((paso-8 sbg)/4)
%       (signo del decodificador); sin sbg, igual que bloque largo
%   V3  Cotejo con dist10: con el global_gain final y los scalefac (y preflag x
%       pretab) de R.G aplicados a xr, mt417_quantize reproduce R.V.ix en los
%       31 granulos, IDENTICO linea a linea (tipos 0, 1, 2 y 3)
%   V4  Ida y vuelta con la ec. (10): el error por linea nunca excede un paso local
%   V5  Hallazgo W (matiz del enunciado): el -0.0946 solo reduce el ECM cuando
%       |xr|/Delta es pequeno. Laplaciana simulada y granulos reales
clc; clear; close all;
rng('default');                       % sale del generador antiguo si una corrida previa lo activo

%% 1. Rutas (sube hasta la carpeta que contiene datos/)
raiz = fileparts(mfilename('fullpath')); if isempty(raiz), raiz = pwd; end
while ~exist(fullfile(raiz, 'datos'), 'dir')
    padre = fileparts(raiz);
    if strcmp(padre, raiz), error('No se encontro la carpeta datos/ en la ruta del script'); end
    raiz = padre;
end
addpath(genpath(fullfile(raiz, 'parte1_mp3', 'funciones')));
rutaAudio = fullfile(raiz, 'datos', 'audio');                                  %#ok<NASGU>
rutaRef = fullfile(raiz, 'datos', 'referencias');
rutaRes = fullfile(raiz, 'datos', 'resultados', 'P4_cuantificacion');
if ~exist(rutaRes, 'dir'), mkdir(rutaRes); end
R = mt417_cargar_ref_loop(rutaRef);
B = mt417_cargar_sfb(rutaRef);
fprintf('P4(a): cuantificador no uniforme de Layer III\n\n');

%% V1. Propiedades
x = linspace(0, 60, 600001)';                       % |xr|/Delta con paso unitario (paso = 0)
xx = [x; zeros(576 - mod(numel(x),576), 1)];        % se procesa por bloques de 576
ixAll = zeros(size(xx));
for i0 = 1:576:numel(xx)
    ixAll(i0:i0+575) = mt417_quantize(xx(i0:i0+575), 0);
end
ixAll = ixAll(1:numel(x));
assert(all(diff(ixAll) >= 0), 'V1: el cuantificador no es monotono');
assert(ixAll(1) == 0, 'V1: ix(0) debe ser 0');
umbral0 = 0.5946^(4/3);                             % ISO: 0 -> 1
assert(all(ixAll(x < umbral0 - 1e-5) == 0) && all(ixAll(x > umbral0 + 1e-5 & x < 1.5) == 1), 'V1: umbral 0 -> 1');
% umbrales k -> k+1 (primer x con ix = k+1) y niveles de reconstruccion
kmax = 8; umbrales = zeros(kmax,1); 
for k = 1:kmax, umbrales(k) = x(find(ixAll >= k, 1)); end
umbralesTeor = ((0:kmax-1)' + 0.5946).^(4/3);
assert(max(abs(umbrales - umbralesTeor)) < 2e-4, 'V1: umbrales distintos de (k+0.5946)^(4/3)');
nivel = (0:kmax)'.^(4/3);
puntoMedio = (nivel(1:end-1) + nivel(2:end)) / 2;   % umbral del vecino mas cercano (dominio lineal)
fprintf('V1  Umbrales de decision (en unidades de Delta), niveles k^(4/3) y punto medio lineal\n');
fprintf('    k->k+1   umbral ISO   punto medio   dif. relativa del paso\n');
for k = 1:kmax
    fprintf('    %d->%d     %8.4f     %8.4f     %+6.2f %%\n', k-1, k, umbrales(k), puntoMedio(k), ...
        100*(umbrales(k) - puntoMedio(k)) / (nivel(k+1) - nivel(k)));
end
% simetria: el signo se transmite aparte, mt417_quantize devuelve la magnitud
fprintf('V1  OK: monotono, ix(0) = 0, umbral 0 -> 1 en %.4f Delta, umbrales k -> k+1 en (k+0.5946)^(4/3)\n\n', umbral0);

%% V2. Bloques cortos y subblock_gain
rng(4417, 'twister');
xs = 40 * (rand(576,1) - 0.5) .* exp(2*rand(576,1));
p = -3;
ixC0 = mt417_quantize(xs, p, 2, 0, [0 0 0]);
ixC1 = mt417_quantize(xs, p, 2, 0, [1 2 0]);
% referencia directa por ventana con la formula del decodificador (paso - 8 sbg)
for w = 0:2
    idx = (0:191)' * 3 + w + 1; sbg = [1 2 0];
    ref = round((abs(xs(idx)) / 2^((p - 8*sbg(w+1))/4)).^0.75 - 0.0946); ref(ref<0) = 0;
    assert(isequal(ixC1(idx), ref), 'V2: ventana %d', w);
    ref0 = round((abs(xs(idx)) / 2^(p/4)).^0.75 - 0.0946); ref0(ref0<0) = 0;
    assert(isequal(ixC0(idx), ref0), 'V2: ventana %d sin sbg', w);
end
% subblock_gain > 0 amplifica ix (paso mas fino) en la ventana: consistente con el decodificador
assert(sum(ixC1(((0:191)'*3+0)+1)) > sum(ixC0(((0:191)'*3+0)+1)), 'V2: sbg=1 debe afinar el paso');
fprintf('V2  OK: bloque corto por ventana; subblock_gain afina el paso con el signo del decodificador (-8)\n\n');

%% V3. Cotejo con los vectores de dist10
G = R.G; nV = numel(R.V);
iguales = false(nV,1); lineasDif = zeros(nV,1); tipos = zeros(nV,1);
xaCell = cell(nV,1); ixCell = cell(nV,1); ggV = zeros(nV,1); 
for i = 1:nV
    v = R.V(i);
    k = find(G.senal == v.senal & G.tasa == v.tasa & G.g == v.g, 1);
    assert(numel(k) == 1, 'V3: vector sin linea G');
    bt = G.block_type(k);
    sfl = G.scalefac_l(k, :)'; sfs = squeeze(G.scalefac_s(k, :, :));
    xa  = mt417_aplicar_escalas(v.xr, sfl, sfs, G.preflag(k), G.scalefac_scale(k), bt, B);
    ix  = mt417_quantize(xa, G.global_gain(k) - 210, bt, 0, [0 0 0]);
    lineasDif(i) = sum(ix ~= v.ix);
    iguales(i) = lineasDif(i) == 0;
    tipos(i) = bt; xaCell{i} = xa; ixCell{i} = ix; ggV(i) = G.global_gain(k);
end
fprintf('V3  Cotejo con dist10 (xr * escalas -> mt417_quantize vs R.V.ix): %d de %d granulos identicos\n', sum(iguales), nV);
for bt = 0:3
    fprintf('    tipo %d: %d de %d identicos\n', bt, sum(iguales & tipos == bt), sum(tipos == bt));
end
assert(all(iguales), 'V3: mt417_quantize no coincide con dist10');
fprintf('    (%d lineas comparadas, 0 diferencias)\n\n', 576*nV);

%% V4. Ida y vuelta con la ecuacion (10)
snr = zeros(nV,1);
for i = 1:nV
    v = R.V(i);
    k = find(G.senal == v.senal & G.tasa == v.tasa & G.g == v.g, 1); bt = G.block_type(k);
    sfl = G.scalefac_l(k, :)'; sfs = squeeze(G.scalefac_s(k, :, :));
    xq = mt417_dequantize(sign(v.xr) .* ixCell{i}, G.global_gain(k), sfl, sfs, G.preflag(k), G.scalefac_scale(k), bt, B);
    e = xq - v.xr(:);
    snr(i) = 10*log10(sum(v.xr.^2) / max(sum(e.^2), eps));
end
% el error en el dominio amplificado no debe pasar de un paso local (k+1)^(4/3)-k^(4/3)
okErr = true;
for i = 1:nV
    Delta = 2^((ggV(i) - 210)/4);
    d = abs(ixCell{i}.^(4/3) * Delta - abs(xaCell{i}));
    pl = ((ixCell{i}+1).^(4/3) - ixCell{i}.^(4/3)) * Delta;
    okErr = okErr && all(d <= pl + 1e-9 * Delta);
end
assert(okErr, 'V4: error por linea mayor que un paso local');
fprintf('V4  OK: |xq - xa| <= paso local (k+1)^(4/3)-k^(4/3) (x Delta) en todas las lineas\n');
fprintf('    SNR de recuantificacion por granulo: largos %.1f a %.1f dB (media %.1f), cortos %.1f a %.1f dB\n\n', ...
    min(snr(tipos~=2)), max(snr(tipos~=2)), mean(snr(tipos~=2)), min(snr(tipos==2)), max(snr(tipos==2)));

%% V5. Hallazgo W: efecto del -0.0946 en el ECM
rng(2026, 'twister');
N = 4e5;
bs = [0.5 1 2 5 20];
offsets = 0:0.005:0.5;
mse = zeros(numel(bs), numel(offsets));
for ib = 1:numel(bs)
    u = rand(N,1) - 0.5;
    xL = -bs(ib) * sign(u) .* log(1 - 2*abs(u));    % Laplace(0, b) en unidades de Delta
    for io = 1:numel(offsets)
        m = round(abs(xL).^0.75 - offsets(io)); m(m<0) = 0;
        mse(ib, io) = mean((abs(xL) - m.^(4/3)).^2);
    end
end
offOpt = zeros(numel(bs),1);
% valor exacto de 0.0946 (no esta en la malla): se evalua aparte con las mismas muestras
rng(2026, 'twister');
mseISO = zeros(numel(bs),1); mse0 = zeros(numel(bs),1);
for ib = 1:numel(bs)
    u = rand(N,1) - 0.5;
    xL = -bs(ib) * sign(u) .* log(1 - 2*abs(u));
    m = round(abs(xL).^0.75 - 0.0946); m(m<0) = 0; mseISO(ib) = mean((abs(xL) - m.^(4/3)).^2);
    m = round(abs(xL).^0.75);          m(m<0) = 0; mse0(ib)   = mean((abs(xL) - m.^(4/3)).^2);
    [~, jo] = min(mse(ib, :)); offOpt(ib) = offsets(jo);
end
dB_ISO_vs_0 = 10*log10(mseISO ./ mse0);
fprintf('V5  Laplaciana (b = escala en unidades de Delta), ECM en el dominio reconstruido:\n');
fprintf('    b      ECM(0.0946)/ECM(0)   offset que minimiza el ECM\n');
for ib = 1:numel(bs)
    fprintf('    %-5.1f  %+7.2f dB            %.3f\n', bs(ib), dB_ISO_vs_0(ib), offOpt(ib));
end
assert(dB_ISO_vs_0(1) < 0 && dB_ISO_vs_0(end) > 0, 'V5: el signo del efecto debe cambiar con b');
% granulos reales (solo largos): |xa|/Delta y su ECM con y sin el offset
dReal = nan(nV,1); fraccionPeq = nan(nV,1); dRealPeq = nan(nV,1);
for i = 1:nV
    if tipos(i) == 2, continue; end
    Delta = 2^((ggV(i) - 210)/4); y = abs(xaCell{i}) / Delta;
    mI = round(y.^0.75 - 0.0946); mI(mI<0) = 0; m0 = round(y.^0.75); 
    eI = (y - mI.^(4/3)).^2; e0 = (y - m0.^(4/3)).^2;
    dReal(i) = 10*log10(sum(eI) / sum(e0));
    pq = y < 8;                                     % lineas "pequenas": |xr| < 8 Delta
    fraccionPeq(i) = mean(pq);
    dRealPeq(i) = 10*log10(sum(eI(pq)) / sum(e0(pq)));
end
fprintf('    Granulos reales (128 kbit/s, tipos 0, 1 y 3, n = %d): ECM(0.0946)/ECM(0) = %+.2f dB (media);\n', sum(~isnan(dReal)), mean(dReal(~isnan(dReal))));
fprintf('    solo en las lineas con |xr| < 8 Delta (%.0f %% de las lineas): %+.2f dB (media)\n', 100*mean(fraccionPeq(~isnan(fraccionPeq))), mean(dRealPeq(~isnan(dRealPeq))));
fprintf('    Lectura: 0.0946 = 0.5^0.75 - 0.5 coloca el umbral 0 -> 1 en el punto medio de los niveles 0 y 1 (0.5 Delta);\n');
fprintf('    para k >= 1 el umbral ISO queda entre 7 y 9 %% del paso por encima del punto medio, y el ECM sube.\n');

%% Figuras
c1 = [0 0.447 0.741]; c2 = [0.85 0.325 0.098]; c3 = [0.466 0.674 0.188];
fig1 = figure('Name', 'P4a cuantificador', 'Position', [60 60 1150 780]);
xp = linspace(0, 12, 12001)';
ixp = zeros(size(xp));
for i0 = 1:576:numel(xp)
    blk = zeros(576,1); n = min(576, numel(xp)-i0+1); blk(1:n) = xp(i0:i0+n-1);
    t = mt417_quantize(blk, 0); ixp(i0:i0+n-1) = t(1:n);
end
subplot(2,2,1);
plot(xp, ixp.^(4/3), 'Color', c1, 'LineWidth', 1.4); hold on;
plot(xp, round(xp), '--', 'Color', c2, 'LineWidth', 1.2);
plot(xp, xp, ':', 'Color', [0.4 0.4 0.4]);
grid on; xlabel('|x| / \Delta (entrada)'); ylabel('Valor reconstruido |ix|^{4/3} \Delta / \Delta');
title('Escalera del cuantificador'); legend('Layer III (no uniforme)', 'Uniforme (redondeo)', 'Identidad', 'Location', 'northwest');
subplot(2,2,2);
k = (1:60)';
semilogy(k, (k+1).^(4/3) - k.^(4/3), 'o-', 'Color', c1, 'MarkerSize', 4); hold on;
semilogy(k, (4/3) * (k+0.5).^(1/3), '--', 'Color', c2, 'LineWidth', 1.2);
grid on; xlabel('Nivel k = |ix|'); ylabel('Paso local entre niveles (en unidades de \Delta)');
title('Paso local = (k+1)^{4/3} - k^{4/3} \approx (4/3) k^{1/3}');
legend('Exacto', 'Aproximacion (4/3)(k+0.5)^{1/3}', 'Location', 'southeast');
subplot(2,2,3);
xe = linspace(0, 40, 40001)'; ixe = zeros(size(xe));
for i0 = 1:576:numel(xe)
    blk = zeros(576,1); n = min(576, numel(xe)-i0+1); blk(1:n) = xe(i0:i0+n-1);
    t = mt417_quantize(blk, 0); ixe(i0:i0+n-1) = t(1:n);
end
ee = ixe.^(4/3) - xe;
plot(xe, ee, 'Color', c1); hold on;
kk = (0:ceil(max(ixe)))'; plot(kk.^(4/3), zeros(size(kk)), 'k.', 'MarkerSize', 8);
env = 0.5 * (4/3) * max(xe, 0.5).^(1/4);
plot(xe, env, '--', 'Color', c2, 'LineWidth', 1.2); plot(xe, -env, '--', 'Color', c2, 'LineWidth', 1.2);
grid on; xlabel('|x| / \Delta'); ylabel('Error x_q - x (unidades de \Delta)');
title('Error de cuantificacion: crece con la amplitud'); 
legend('Error', 'Niveles k^{4/3}', 'Envolvente \pm(2/3)|x|^{1/4}', 'Location', 'northwest');
subplot(2,2,4);
plot(1:nV, snr, 'o', 'Color', c1, 'MarkerFaceColor', c1, 'MarkerSize', 4); hold on;
plot(find(tipos == 2), snr(tipos == 2), 's', 'Color', c2, 'MarkerSize', 7);
grid on; xlabel('Granulo de referencia (128 kbit/s)'); ylabel('SNR de recuantificacion (dB)');
title('SNR xr vs ec. (10) en los 31 granulos de dist10'); legend('Largos/inicio/parada', 'Cortos', 'Location', 'best');
mt417_p4_sgtitle(fig1, 'P4(a): cuantificador no uniforme de Layer III');
saveas(fig1, fullfile(rutaRes, 'p4a_cuantificador.png'));

fig2 = figure('Name', 'P4a laplaciana', 'Position', [60 60 1150 460]);
subplot(1,2,1); cols = lines(numel(bs)); 
for ib = 1:numel(bs)
    plot(offsets, 10*log10(mse(ib,:) ./ mse(ib,1)), 'Color', cols(ib,:), 'LineWidth', 1.3); hold on;
end
plot([0.0946 0.0946], ylim, 'k--'); grid on;
xlabel('Desplazamiento del redondeo (la norma usa 0.0946)'); ylabel('ECM relativo al de desplazamiento 0 (dB)');
title('ECM vs desplazamiento, fuente Laplaciana'); 
legend([arrayfun(@(b) sprintf('b = %g \\Delta', b), bs, 'UniformOutput', false), {'0.0946 (norma)'}], 'Location', 'best');
subplot(1,2,2);
bb = logspace(log10(0.3), log10(40), 25); dd = zeros(size(bb));
rng(99, 'twister');
for j = 1:numel(bb)
    u = rand(2e5,1) - 0.5; xL = -bb(j) * sign(u) .* log(1 - 2*abs(u));
    mI = round(abs(xL).^0.75 - 0.0946); mI(mI<0) = 0; m0 = round(abs(xL).^0.75);
    dd(j) = 10*log10(mean((abs(xL) - mI.^(4/3)).^2) / mean((abs(xL) - m0.^(4/3)).^2));
end
semilogx(bb, dd, 'o-', 'Color', c1, 'MarkerSize', 4); hold on; plot(xlim, [0 0], 'k:');
grid on; xlabel('Escala b de la Laplaciana (unidades de \Delta)'); ylabel('ECM(0.0946) / ECM(0) (dB)');
title('Por debajo de b \approx 1.5 \Delta el offset ayuda; por encima, perjudica');
mt417_p4_sgtitle(fig2, 'P4(a): efecto del 0.0946 en el error cuadratico medio (hallazgo W)');
saveas(fig2, fullfile(rutaRes, 'p4a_laplaciana.png'));

%% Guardar
save(fullfile(rutaRes, 'p4a_resultados.mat'), 'umbrales', 'puntoMedio', 'nivel', 'bs', 'dB_ISO_vs_0', ...
    'offOpt', 'offsets', 'mse', 'iguales', 'lineasDif', 'tipos', 'snr', 'dReal', 'dRealPeq', 'bb', 'dd');
fprintf('\nGuardado en datos/resultados/P4_cuantificacion/: p4a_resultados.mat, p4a_cuantificador.png, p4a_laplaciana.png\n');

%% Para sustentar
% - Por que 3/4: comprime la dinamica antes de redondear; el decodificador expande con 4/3. El paso
%   efectivo crece como |x|^(1/4): el ruido sigue a la senal (enmascaramiento) y los ix grandes
%   cuestan menos bits que con un cuantificador uniforme de la misma SNR en las lineas fuertes.
% - Por que 0.0946: es 0.5^(3/4) - 0.5. Con el redondeo nint(y - 0.0946) el umbral 0 -> 1 queda en
%   y = 0.5946, es decir en x = 0.5 Delta, justo a mitad de camino entre los niveles 0 y 1. Para k
%   >= 1 el umbral ISO queda 7 a 9 % del paso por encima del punto medio (zona de ix menor).
% - El factor de escala NO cambia Delta: amplifica xr en su banda (2^(sfm*scalefac)) antes de
%   cuantificar, lo que afina el paso para esa banda; el decodificador lo deshace en la ec. (10).
% - Orden de las lineas en bloque corto: 3k + w (k = linea de la ventana, w = ventana), como dist10.
% - subblock_gain: dist10 lo deja siempre en 0 (y su quantize() usa +8 mientras que su decodificador
%   usa -8: inconsistencia latente, nunca ejercitada).


