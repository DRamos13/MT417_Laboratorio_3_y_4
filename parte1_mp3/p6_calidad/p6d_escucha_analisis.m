%% MT417 - LABORATORIO 3-4 - PROBLEMA 6(d): analisis de la prueba de escucha MUSHRA
% Autor: Daniel Ramos
% Compatible con MATLAB R2021a o superior y con Octave. No usa toolboxes.
% Lee datos/resultados/P6_calidad/escucha/resultados/*.csv (de p6d_escucha_prueba). Por fragmento y global: media
% e intervalo de confianza del 95 % (t de Student) de cada condicion; filtrado posterior de MUSHRA (referencia
% oculta < 90 en mas del 15 % de los items: se REPORTA, y se excluye solo si aplicarFiltro = true).
% PEAQ/ODG: no implementado (opcional); la comparacion objetiva usa la NMR de p6b y p6e.
clc; close all; clear;
aplicarFiltro = false;
raiz = fileparts(mfilename('fullpath')); if isempty(raiz), raiz = pwd; end
while ~exist(fullfile(raiz, 'datos'), 'dir')
    padre = fileparts(raiz);
    if strcmp(padre, raiz), error('No se encontro la carpeta datos/ en la ruta del script'); end
    raiz = padre;
end
rutaRes = fullfile(raiz, 'datos', 'resultados', 'P6_calidad'); rutaR = fullfile(rutaRes, 'escucha', 'resultados');
arch = dir(fullfile(rutaR, '*.csv'));
if isempty(arch)
    fprintf('P6(d): aun no hay resultados en datos/resultados/P6_calidad/escucha/resultados/. Ejecutar p6d_escucha_preparar y luego p6d_escucha_prueba(''nombre'') con >= 5 oyentes.\n');
    return;
end
T = cell(0, 4);
for q = 1:numel(arch)
    lin = regexp(fileread(fullfile(rutaR, arch(q).name)), '[^\r\n]+', 'match');
    for j = 2:numel(lin), c = strsplit(lin{j}, ','); if numel(c) == 4, T(end+1, :) = {c{1}, c{2}, c{3}, str2double(c{4})}; end, end %#ok<SAGROW>
end
oyentes = unique(T(:, 1)); frags = unique(T(:, 2)); conds = {'ref_oculta', 'ancla_3k5', 'propio_64', 'propio_128', 'lame_64', 'lame_128'};
nO = numel(oyentes); nF = numel(frags);
fprintf('P6(d): %d oyentes, %d fragmentos\n\n', nO, nF);
if nO < 5, fprintf('AVISO: el enunciado pide al menos 5 oyentes (hay %d).\n', nO); end
Y = nan(nO, nF, 6);
for r = 1:size(T, 1)
    Y(strcmp(oyentes, T{r,1}), strcmp(frags, T{r,2}), strcmp(conds, T{r,3})) = T{r,4};
end
% filtrado posterior: referencia oculta
malos = false(nO, 1);
for o = 1:nO
    ref = squeeze(Y(o, :, 1)); malos(o) = mean(ref < 90) > 0.15;
    if malos(o), nota = '   <-- falla el criterio (< 90 en > 15 % de los items)'; else, nota = ''; end
    fprintf('  %-12s referencia oculta: %s%s\n', oyentes{o}, mat2str(ref), nota);
end
if aplicarFiltro, Y = Y(~malos, :, :); nO = size(Y, 1); fprintf('  Se excluyen %d oyentes.\n', sum(malos)); end
% medias e intervalos
tq = [12.706 4.303 3.182 2.776 2.571 2.447 2.365 2.306 2.262 2.228 2.201 2.179 2.160 2.145 2.131 2.120 2.110 2.101 2.093 2.086];
tcrit = @(df) tq(min(max(df, 1), 20));   % para > 20 oyentes se usa el valor de 20 gl (2.086, ligeramente conservador)
M = zeros(nF + 1, 6); CI = zeros(nF + 1, 6);
for f = 1:nF + 1
    if f <= nF, V = squeeze(Y(:, f, :)); else, V = squeeze(mean(Y, 2)); end
    if nO == 1, V = reshape(V, 1, 6); end
    M(f, :) = mean(V, 1); CI(f, :) = tcrit(nO - 1) * std(V, 0, 1) / sqrt(nO);
end
etiq = [frags(:)', {'global'}];
fprintf('\n  %-14s %s\n', 'fragmento', sprintf('%14s', conds{:}));
for f = 1:nF + 1, fprintf('  %-14s %s\n', etiq{f}, sprintf('%8.1f +-%4.1f', [M(f, :); CI(f, :)])); end
% orden esperado: referencia > codecs > ancla; y LAME frente a propio
fprintf('\n  Comprobaciones: ref_oculta %.1f (esperado ~100); ancla %.1f (esperado bajo)\n', M(end, 1), M(end, 2));
fig = figure('Name', 'P6d MUSHRA', 'Position', [60 60 1000 430]);
h0 = errorbar(1:6, M(end, :), CI(end, :)); set(h0, 'LineStyle', 'none', 'Marker', 's', 'Color', 'k', 'MarkerFaceColor', 'k', 'LineWidth', 1.3); hold on; grid on;
for f = 1:nF, hf = errorbar((1:6) + 0.1*f, M(f, :), CI(f, :)); set(hf, 'LineStyle', 'none', 'Marker', 'o', 'LineWidth', 1); end
set(gca, 'XTick', 1:6, 'XTickLabel', strrep(conds, '_', '\_'), 'XLim', [0.5 6.5], 'YLim', [0 105]);
ylabel('Puntaje MUSHRA (0-100)'); title(sprintf('Prueba de escucha: media e IC 95 %% (%d oyentes)', nO));
legend([{'global'}, strrep(frags(:)', '_', '\_')], 'Location', 'southwest');
saveas(fig, fullfile(rutaRes, 'p6d_mushra.png'));
save(fullfile(rutaRes, 'p6d_resultados.mat'), 'M', 'CI', 'Y', 'oyentes', 'frags', 'conds', 'malos');
fprintf('\nGuardado en datos/resultados/P6_calidad/: p6d_resultados.mat, p6d_mushra.png\n');

%% Para sustentar
% - La referencia oculta debe recibir ~100 y el ancla de 3.5 kHz poco: si un oyente puntua la oculta < 90 a menudo,
%   no distingue bien y sus datos se revisan (filtrado posterior de MUSHRA).
% - Con 5 oyentes el intervalo de confianza es ancho (t = 2.776 para 4 grados de libertad): las diferencias
%   pequenas entre propio y LAME pueden no ser significativas.
