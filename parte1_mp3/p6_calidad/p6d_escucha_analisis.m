%% MT417 - LABORATORIO 3-4 - PROBLEMA 6(d): analisis de la prueba de escucha MUSHRA
% Autor: Daniel Ramos
% Compatible con MATLAB R2021a o superior. No usa toolboxes.
% Analiza por separado las dos versiones de la prueba (p6d_escucha_gui):
%   corta     datos/resultados/P6_calidad/escucha/resultados_corta/*.csv  -> p6d_mushra_corta.png, p6d_resultados_corta.mat
%   completa  datos/resultados/P6_calidad/escucha/resultados/*.csv        -> p6d_mushra.png, p6d_resultados.mat
% Por fragmento y global: media e intervalo de confianza del 95 % (t de Student) de cada condicion.
% Filtrado posterior de MUSHRA (ITU-R BS.1534): se excluye al oyente que puntua la referencia oculta < 90 en
% mas del 15 % de los items (con un solo item, basta un puntaje < 90). Se informa a quien se excluye.
% Los puntajes se usan tal como los dio cada oyente: no se corrigen ni se completan.
clc; close all; clear;
aplicarFiltro = true;
raiz = fileparts(mfilename('fullpath')); if isempty(raiz), raiz = pwd; end
while ~exist(fullfile(raiz, 'datos'), 'dir')
    padre = fileparts(raiz);
    if strcmp(padre, raiz), error('No se encontro la carpeta datos/ en la ruta del script'); end
    raiz = padre;
end
rutaRes = fullfile(raiz, 'datos', 'resultados', 'P6_calidad');
todas = {'ref_oculta', 'ancla_3k5', 'propio_64', 'propio_128', 'lame_64', 'lame_128'};   % orden de presentacion
pruebas = struct('carpeta', {'resultados_corta', 'resultados'}, 'nombre', {'corta', 'completa'}, ...
                 'sufijo', {'_corta', ''});
tq = [12.706 4.303 3.182 2.776 2.571 2.447 2.365 2.306 2.262 2.228 2.201 2.179 2.160 2.145 2.131 2.120 2.110 2.101 2.093 2.086];
tcrit = @(df) tq(min(max(df, 1), 20));   % para > 20 oyentes se usa el valor de 20 gl (ligeramente conservador)

for p = 1:numel(pruebas)
    rutaR = fullfile(rutaRes, 'escucha', pruebas(p).carpeta);
    arch = dir(fullfile(rutaR, '*.csv'));
    fprintf('===== P6(d), prueba %s =====\n', pruebas(p).nombre);
    if isempty(arch)
        fprintf('  Sin resultados en escucha/%s/ (cada oyente: p6d_escucha_gui(''Nombre''%s)).\n\n', ...
                pruebas(p).carpeta, repmat(', ''completa''', 1, strcmp(pruebas(p).nombre, 'completa')));
        continue;
    end
    T = cell(0, 4);
    for q = 1:numel(arch)
        lin = regexp(fileread(fullfile(rutaR, arch(q).name)), '[^\r\n]+', 'match');
        for j = 2:numel(lin)
            c = strsplit(lin{j}, ',');
            if numel(c) == 4, T(end+1, :) = {c{1}, c{2}, c{3}, str2double(c{4})}; end %#ok<SAGROW>
        end
    end
    oyentes = unique(T(:, 1));  frags = unique(T(:, 2));
    conds = todas(ismember(todas, T(:, 3)));             % condiciones presentes, en el orden de presentacion
    nO = numel(oyentes);  nF = numel(frags);  nC = numel(conds);
    Y = nan(nO, nF, nC);
    for r = 1:size(T, 1)
        Y(strcmp(oyentes, T{r,1}), strcmp(frags, T{r,2}), strcmp(conds, T{r,3})) = T{r,4};
    end
    fprintf('  %d oyentes, %d fragmento(s), %d condiciones\n', nO, nF, nC);

    % Filtrado posterior: referencia oculta
    iRef = find(strcmp(conds, 'ref_oculta'));  malos = false(nO, 1);
    for o = 1:nO
        ref = squeeze(Y(o, :, iRef));  malos(o) = mean(ref < 90) > 0.15;
        if malos(o), nota = '   <-- no pasa el criterio (se excluye)'; else, nota = ''; end
        fprintf('  %-14s referencia oculta: %-10s ancla: %s%s\n', oyentes{o}, mat2str(ref), ...
                mat2str(squeeze(Y(o, :, strcmp(conds, 'ancla_3k5')))), nota);
    end
    validos = oyentes(~malos);
    fprintf('  Oyentes que pasan el criterio: %d de %d\n', sum(~malos), nO);
    % Si quedan menos de 5 validos, se reportan TODOS los oyentes sin filtrar y el resultado se rotula como
    % INDICATIVO (no cumple el criterio de la norma). Los puntajes no se modifican en ningun caso.
    indicativo = aplicarFiltro && sum(~malos) < 5;
    if aplicarFiltro && ~indicativo, Y = Y(~malos, :, :); end
    if indicativo
        fprintf('  Menos de 5 oyentes validos: se reportan los %d SIN FILTRAR, como resultado INDICATIVO\n', nO);
    end
    nV = size(Y, 1);

    % Medias e intervalos de confianza
    M = zeros(nF + (nF > 1), nC);  CI = M;
    for f = 1:size(M, 1)
        if f <= nF, V = reshape(Y(:, f, :), nV, nC); else, V = reshape(mean(Y, 2), nV, nC); end
        M(f, :) = mean(V, 1);
        if nV > 1, CI(f, :) = tcrit(nV - 1) * std(V, 0, 1) / sqrt(nV); else, CI(f, :) = NaN; end
    end
    etiq = frags(:)';  if nF > 1, etiq{end+1} = 'global'; end %#ok<AGROW>
    fprintf('\n  %-14s %s\n', 'fragmento', sprintf('%16s', conds{:}));
    for f = 1:size(M, 1), fprintf('  %-14s %s\n', etiq{f}, sprintf('%9.1f +-%4.1f', [M(f, :); CI(f, :)])); end
    fprintf('  Comprobaciones: ref_oculta %.1f (esperado ~100); ancla %.1f (esperado bajo)\n\n', ...
            M(end, iRef), M(end, strcmp(conds, 'ancla_3k5')));

    % Figura
    fig = figure('Name', ['P6d MUSHRA ' pruebas(p).nombre], 'Position', [60 60 900 430]);
    h0 = errorbar(1:nC, M(end, :), CI(end, :));
    set(h0, 'LineStyle', 'none', 'Marker', 's', 'Color', 'k', 'MarkerFaceColor', 'k', 'LineWidth', 1.3); hold on; grid on;
    leg = etiq(end);
    if nF > 1
        for f = 1:nF, hf = errorbar((1:nC) + 0.1*f, M(f, :), CI(f, :)); set(hf, 'LineStyle', 'none', 'Marker', 'o', 'LineWidth', 1); end
        leg = [leg, etiq(1:nF)]; %#ok<AGROW>
    end
    set(gca, 'XTick', 1:nC, 'XTickLabel', strrep(conds, '_', '\_'), 'XLim', [0.5 nC + 0.5], 'YLim', [0 105]);
    xlabel('Condicion'); ylabel('Puntaje MUSHRA (0-100)');
    if indicativo, eti = sprintf('%d oyentes, sin filtrar: INDICATIVO', nV); else, eti = sprintf('%d oyentes validos', nV); end
    title(sprintf('Prueba de escucha (%s): media e IC 95 %% (%s)', pruebas(p).nombre, eti));
    legend(strrep(leg, '_', '\_'), 'Location', 'southwest');
    saveas(fig, fullfile(rutaRes, ['p6d_mushra' pruebas(p).sufijo '.png']));
    save(fullfile(rutaRes, ['p6d_resultados' pruebas(p).sufijo '.mat']), 'M', 'CI', 'Y', 'oyentes', 'validos', ...
         'malos', 'frags', 'conds', 'indicativo');
    fprintf('  Guardado: p6d_resultados%s.mat, p6d_mushra%s.png\n\n', pruebas(p).sufijo, pruebas(p).sufijo);
end

%% Para sustentar
% - La referencia oculta debe recibir ~100 y el ancla de 3.5 kHz poco: si un oyente puntua la oculta < 90 a menudo,
%   no distingue bien y se excluye (filtrado posterior de MUSHRA).
% - Con 5 oyentes el intervalo de confianza es ancho (t = 2.776 para 4 grados de libertad): las diferencias
%   pequenas pueden no ser significativas.
