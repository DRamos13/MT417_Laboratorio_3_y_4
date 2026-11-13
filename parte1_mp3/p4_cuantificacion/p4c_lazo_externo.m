%% MT417 - LABORATORIO 3-4 - PROBLEMA 4(c): lazo externo, control del ruido (P4-4)
% Autor: Daniel Ramos
% Origen: Problema 4 del grupo (W. G. Taipe), validado contra dist10; adaptado al repositorio de D. Ramos.
% Compatible con MATLAB R2021a o superior. No usa toolboxes.
%
% El lazo externo amplifica las bandas cuyo ruido de cuantificacion supera el permitido (xmin, del
% modelo psicoacustico) y vuelve a llamar al lazo interno, hasta que se cumple alguna de las tres
% condiciones de parada de la norma (ISO 11172-3, C.1.5.4.3): (1) ninguna banda supera xmin; (2) todas
% las bandas ya fueron amplificadas; (3) algun factor de escala excede lo que permiten slen1/slen2.
%
% Archivo nuevo: mt417_outer_loop.m (calc_noise, preemphasis, amp_scalefac_bands, loop_break,
% scale_bitcount, part2_length). Referencias: datos/p4_vectores_dist10_ref.txt (xr, xmin y max_bits
% de entrada; ix de salida) y datos/p4_loop_dist10_ref.txt (global_gain, scalefac, preflag,
% scalefac_compress, part2_length, part2_3_length, n_outer, n_inner, n_binaria).
%
% Pruebas:
%   V1  PRUEBA CLAVE: con xr, xmin y max_bits de dist10, mt417_outer_loop da global_gain, scalefac
%       (largos o cortos), preflag, scalefac_compress, part2_length, part2_3_length, ix y los tres
%       contadores (n_outer, n_inner, n_binaria) IDENTICOS a dist10 en los 31 granulos
%   V2  Efecto del lazo: bandas por encima de la mascara en la iteracion 1 y al final
%   V3  Condiciones de parada: cuantos granulos terminan por cada una
%   V4  Hallazgo V: el resultado es el de la ULTIMA iteracion, no el de la mejor
%   V5  Hallazgo T: granulos que terminan por el limite de scalefac (condicion 3): candidatos a
%       scalefac_scale = 1, que dist10 nunca usa
clc; close all; clear;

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
H = mt417_cargar_huffman(rutaRef); B = mt417_cargar_sfb(rutaRef);
R = mt417_cargar_ref_loop(rutaRef); G = R.G; nV = numel(R.V);
cfg = struct('orden_count1', 'dist10');           % para cotejar con dist10 (hallazgo R)
fprintf('P4(c): lazo externo\n\n');

%% V1. Prueba clave
nombres = {'global_gain', 'scalefac', 'preflag', 'scalefac_compress', 'part2_length', 'part2_3_length', ...
           'ix', 'n_outer', 'n_inner', 'n_binaria'};
ok = false(nV, numel(nombres)); tipos = zeros(nV,1); SS = cell(nV,1);
for i = 1:nV
    v = R.V(i); j = find(G.senal == v.senal & G.tasa == v.tasa & G.g == v.g, 1); bt = G.block_type(j);
    tipos(i) = bt;
    S = mt417_outer_loop(v.xr, v.xmin_l, v.xmin_s, v.max_bits, bt, H, B, cfg); SS{i} = S;
    if bt == 2, sfOK = isequal(S.scalefac_s, squeeze(G.scalefac_s(j,:,:)));
    else,       sfOK = isequal(S.scalefac_l(:)', G.scalefac_l(j,:)); end
    ok(i,:) = [S.global_gain == G.global_gain(j), sfOK, S.preflag == G.preflag(j), ...
               S.scalefac_compress == G.scalefac_compress(j), S.part2_length == G.part2_length(j), ...
               S.part2_3_length == G.part2_3_length(j), isequal(S.ix, v.ix), S.n_outer == G.n_outer(j), ...
               S.n_inner == G.n_inner(j), S.n_bin == G.n_binaria(j)];
end
todos = all(ok, 2);
fprintf('V1  mt417_outer_loop vs dist10: %d de %d granulos con los 10 campos identicos\n', sum(todos), nV);
for k = 1:numel(nombres), fprintf('    %-18s %d de %d\n', nombres{k}, sum(ok(:,k)), nV); end
for bt = 0:3, fprintf('    tipo %d: %d de %d\n', bt, sum(todos & tipos == bt), sum(tipos == bt)); end
assert(all(todos), 'V1: el lazo externo no coincide con dist10');
nOut = cellfun(@(s) s.n_outer, SS);
fprintf('    iteraciones externas: %d a %d (media %.1f); preflag = 1 en %d granulos\n\n', min(nOut), max(nOut), mean(nOut), ...
    sum(cellfun(@(s) s.preflag, SS)));

%% V2. Efecto del lazo sobre las bandas fuera de la mascara
over1 = zeros(nV,1); overF = zeros(nV,1); nmrMax1 = zeros(nV,1); nmrMaxF = zeros(nV,1);
for i = 1:nV
    h = SS{i}.hist; bt = tipos(i);
    if bt == 2, f = @(x) x.nmr_s(:); else, f = @(x) x.nmr_l(:); end
    a = f(h(1)); z = f(h(end));
    over1(i) = sum(a > 1); overF(i) = sum(z > 1);
    nmrMax1(i) = 10*log10(max(a)); nmrMaxF(i) = 10*log10(max(z));
end
fprintf('V2  Bandas con ruido > mascara (NMR > 0 dB): iteracion 1 = %.1f, ultima = %.1f (media por granulo)\n', mean(over1), mean(overF));
fprintf('    NMR maximo por granulo: iteracion 1 = %.1f dB (media), ultima = %.1f dB\n', mean(nmrMax1), mean(nmrMaxF));
fprintf('    granulos que terminan sin ninguna banda fuera: %d de %d\n\n', sum(overF == 0), nV);

%% V3. Condiciones de parada
c1 = cellfun(@(s) s.parada.sin_exceso, SS); c2 = cellfun(@(s) s.parada.todas_amplificadas, SS);
c3 = cellfun(@(s) s.parada.limite_scalefac, SS);
fprintf('V3  Parada: (1) ninguna banda fuera %d | (2) todas amplificadas %d | (3) limite de scalefac %d (de %d; puede cumplirse mas de una)\n\n', ...
    sum(c1), sum(c2), sum(c3), nV);

%% V4. Ultima iteracion frente a la mejor
peor = 0; nPeor = 0; mejorIt = zeros(nV,1);
for i = 1:nV
    ov = [SS{i}.hist.over]; [mn, im] = min(ov); mejorIt(i) = im;
    if ov(end) > mn, nPeor = nPeor + 1; peor = max(peor, ov(end) - mn); end
end
fprintf('V4  Hallazgo V: el resultado es el de la ultima iteracion (LAME guarda la mejor). En %d de %d granulos una iteracion\n', nPeor, nV);
fprintf('    anterior habia dejado menos bandas fuera de la mascara (maximo %d). Aqui no hay degradacion porque %d de %d terminan\n', peor, sum(overF == 0), nV);
fprintf('    con 0 bandas fuera; el riesgo esta en los que paran por (2) o (3), donde se restauran los scalefac de la ultima vuelta.\n\n');

%% V5. Limite de scalefac
fprintf('V5  Hallazgo T: %d granulo(s) terminan por el limite de scalefac (condicion 3). Con scalefac_scale = 1 cada unidad de\n', sum(c3));
fprintf('    scalefac valdria 6 dB en lugar de 3 dB, lo que ampliaria el rango de ajuste. dist10 nunca lo usa (0 de 5528 granulos).\n');

%% Figuras
c = [0 0.447 0.741; 0.85 0.325 0.098; 0.466 0.674 0.188];
fig1 = figure('Name', 'P4c NMR', 'Position', [60 60 1150 780]);
elegidos = [find(tipos == 0, 1), find(tipos == 1, 1), find(tipos == 3, 1), find(tipos == 2, 1)];
for k = 1:numel(elegidos)
    i = elegidos(k); h = SS{i}.hist; bt = tipos(i);
    subplot(2,2,k);
    if bt == 2
        a = reshape(h(1).nmr_s, [], 1); z = reshape(h(end).nmr_s, [], 1); x = (1:36)';
        xl_ = 'Banda corta x ventana (sfb + 12 w)';
    else
        a = h(1).nmr_l; z = h(end).nmr_l; x = (0:20)'; xl_ = 'Banda larga sfb';
    end
    plot(x, 10*log10(a), 'o-', 'Color', c(2,:), 'MarkerSize', 4); hold on;
    plot(x, 10*log10(z), 's-', 'Color', c(1,:), 'MarkerSize', 4); plot([x(1) x(end)], [0 0], 'k--');
    grid on; xlabel(xl_); ylabel('Ruido / mascara, NMR (dB)');
    title(sprintf('Granulo %d, tipo %d: %d iteraciones', i, bt, SS{i}.n_outer));
    if k == 1, legend('iteracion 1', 'ultima', 'mascara (0 dB)', 'Location', 'best'); end
end
mt417_p4_sgtitle(fig1, 'P4(c): ruido de cuantificacion respecto a la mascara, antes y despues del lazo externo');
saveas(fig1, fullfile(rutaRes, 'p4c_nmr_por_banda.png'));

fig2 = figure('Name', 'P4c iteraciones', 'Position', [60 60 1150 460]);
subplot(1,3,1); hold on;
for i = 1:nV, plot(1:numel(SS{i}.hist), [SS{i}.hist.over], '.-', 'Color', [0.6 0.6 0.9]); end
grid on; xlabel('Iteracion externa'); ylabel('Bandas por encima de la mascara'); title('Bandas fuera por iteracion');
subplot(1,3,2); hold on;
for i = 1:nV, plot(1:numel(SS{i}.hist), [SS{i}.hist.paso] - SS{i}.hist(1).paso, '.-', 'Color', [0.9 0.6 0.6]); end
grid on; xlabel('Iteracion externa'); ylabel('Paso - paso de la iteracion 1 (x 1.5 dB)'); title('El paso solo sube');
subplot(1,3,3); bar(1:3, [sum(c1) sum(c2) sum(c3)], 'FaceColor', c(3,:)); grid on;
set(gca, 'XTick', 1:3, 'XTickLabel', {'sin exceso', 'todas amplif.', 'limite scalefac'});
ylabel('Granulos'); title('Condiciones de parada (de 31)');
mt417_p4_sgtitle(fig2, 'P4(c): iteraciones del lazo externo, 31 granulos de dist10 (128 kbit/s)');
saveas(fig2, fullfile(rutaRes, 'p4c_iteraciones.png'));

save(fullfile(rutaRes, 'p4c_resultados.mat'), 'ok', 'nombres', 'tipos', 'nOut', 'over1', 'overF', 'nmrMax1', 'nmrMaxF', ...
    'c1', 'c2', 'c3', 'mejorIt');
fprintf('\nGuardado en datos/resultados/P4_cuantificacion/: p4c_resultados.mat, p4c_nmr_por_banda.png, p4c_iteraciones.png\n');

%% Para sustentar
% - Por que dos lazos: el interno hace que quepa en los bits (ajusta el paso global); el externo
%   hace que el ruido quede bajo la mascara banda por banda (amplifica las bandas malas, lo que afina
%   su paso efectivo); cada amplificacion sube los bits y obliga al interno a subir el paso global.
% - Amplificar la banda por 2^(0.5 scalefac) equivale a dividir su paso por 2^(0.5 scalefac): 3 dB de
%   menos ruido por unidad (scalefac_scale = 0; 6 dB con 1). xmin se multiplica por 2^(2 sfm) porque el
%   ruido medido en el dominio amplificado crece con el cuadrado.
% - Preenfasis (pretab): si las bandas 17 a 20 superan xmin tras la primera llamada, se amplifican con
%   la tabla B.6 sin gastar scalefac (preflag = 1).
% - No converge siempre: puede que no baje de la mascara con los bits dados; para eso las condiciones
%   (2) y (3) y el limite de iteraciones. El resultado es el de la ultima iteracion (hallazgo V).
% - Subir global_gain en 1 y subir todos los scalefac en 2 (con scalefac_scale = 0) se compensan en el decodificador: ec. (10).


