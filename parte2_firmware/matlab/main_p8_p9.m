function main_p8_p9()
%MAIN_P8_P9 MT417 Lab 3-4: ejecuta la parte MATLAB de los Problemas 8 y 9 y resume.
%   Compatible con MATLAB R2021a o superior. Sin toolboxes. Corre desde cualquier carpeta.
%   Genera en datos/: figuras .png, resultados .mat, la cabecera C p8d_coef_filtros.h y la salida
%   de texto completa en datos/main_p8_p9_salida.txt.
%   Lo que falta de P8 y P9 se mide en el ESP32: P8(e), P9(b) en tiempo real, P9(d) medido, P9(e).
aqui = fileparts(mfilename('fullpath'));
addpath(aqui);
scripts = {'p8a_filtros_fundamentales', 'p8b_formas_realizacion', 'p8c_lowshelf_precision', ...
           'p8d_fir_vs_biquad', 'p9a_ecualizador_3bandas', 'p9c_margen_saturacion', 'p9d_estimador_respuesta'};
[~, rutaDatos] = mt417_raiz();
salida = fullfile(rutaDatos, 'main_p8_p9_salida.txt');
if exist(salida, 'file') == 2, delete(salida); end
diary(salida);
estado = cell(numel(scripts), 2);
for i = 1:numel(scripts)
    fprintf('\n==================== %s ====================\n', scripts{i});
    t0 = tic;
    try
        correr(fullfile(aqui, [scripts{i} '.m']));
        estado(i, :) = {'OK', sprintf('%.1f s', toc(t0))};
    catch err
        estado(i, :) = {'FALLO', err.message};
    end
    close all;
end
fprintf('\n==================== RESUMEN P8/P9 ====================\n');
for i = 1:numel(scripts), fprintf('%-28s %-6s %s\n', scripts{i}, estado{i, 1}, estado{i, 2}); end
fprintf('%d/%d correctos. Salida completa en datos/main_p8_p9_salida.txt\n', sum(strcmp(estado(:,1), 'OK')), numel(scripts));
diary off;
end

function correr(ruta)
% Cada script corre en el espacio de trabajo de esta funcion: no pisa las variables del bucle.
run(ruta);
end
