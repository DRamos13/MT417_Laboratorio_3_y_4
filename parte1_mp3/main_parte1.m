function main_parte1(problemas)
%MAIN_PARTE1  Regenera todas las figuras y tablas de la Parte I (Problemas 1 a 6) a partir de /datos.
% MT417 - Laboratorio 3-4 (2026-II). Autor: Daniel Ramos
%
%   main_parte1          corre los Problemas 1 a 6 en orden
%   main_parte1(4:6)     corre solo los Problemas 4, 5 y 6 (necesitan los .mat de los anteriores)
%
% Se puede ejecutar desde cualquier carpeta: cada script ubica la raiz del proyecto (la carpeta que
% contiene datos/) a partir de su propia ruta. Las figuras (.png) y los resultados (.mat) quedan en
% datos/resultados/P<n>_*/. La bitacora completa queda en datos/resultados/main_parte1_log.txt.
%
% No se ejecutan:
%   p0_preparacion        crea las senales de prueba (las senales ya estan en datos/audio)
%   p6d_escucha_prueba    es interactiva: se corre una vez por oyente, p6d_escucha_prueba('Nombre')
% p5c_interoperabilidad necesita ffmpeg en el PATH; si no lo encuentra, avisa y sigue.

if nargin < 1, problemas = 1:6; end

raiz = fileparts(fileparts(mfilename('fullpath')));       % parte1_mp3/.. = raiz del proyecto
p1 = fullfile(raiz, 'parte1_mp3');

lista = {
    1, 'p1_banco_polifasico', {'p1a_verificacion', 'p1b0_validar_ventana_iso', 'p1b_analisis_tramas', ...
                               'p1c_respuesta_32subbandas', 'p1d_energia_subbandas', 'p1e_sintesis_reconstruccion'}
    2, 'p2_modelo_psicoacustico', {'p2a_modelo_psicoacustico', 'p2b0_validar_tablas_psy', 'p2b_impredictibilidad', ...
                               'p2c_particiones_tonalidad', 'p2d_umbral_smr', 'p2e_pe_conmutacion', 'p2f_figuras_tres_senales'}
    3, 'p3_mdct',             {'p3a_mdct_tdac', 'p3b_ventanas_transiciones', 'p3c_mdct_hibrida', 'p3d_reduccion_alias', ...
                               'p3e_resolucion_tiempo_frecuencia', 'p3f0_cadena_adaptativa', 'p3f_preeco_real'}
    4, 'p4_cuantificacion',   {'p4a_cuantificador_no_uniforme', 'p4b_busqueda_global_gain', 'p4c_lazo_externo', ...
                               'p4d0_validar_tablas_huffman', 'p4d1_conteo_bits_huffman', 'p4d_huffman_entropia', ...
                               'p4e_scfsi', 'p4f_reserva_bits', 'p4g_interfaz_granulo'}
    5, 'p5_flujo',            {'p5a_formato_flujo', 'p5b_decodificador', 'p5c_interoperabilidad', 'p5d_errores_bit'}
    6, 'p6_calidad',          {'p6a_tasas', 'p6b_metricas', 'p6c_espectrogramas', 'p6e_comparacion_lame', ...
                               'p6d_escucha_preparar', 'p6d_escucha_analisis', 'p6d_nmr_estimulos', 'p6f_perfilado'}
    };

% La bitacora completa solo la escribe la corrida completa; una parcial usa otro archivo para no borrarla.
if isequal(sort(problemas(:))', 1:6)
    archLog = fullfile(raiz, 'datos', 'resultados', 'main_parte1_log.txt');
else
    archLog = fullfile(raiz, 'datos', 'resultados', ['main_parte1_log_P' sprintf('%d', problemas) '.txt']);
end
if exist(archLog, 'file'), delete(archLog); end
diary(archLog);  limpiar = onCleanup(@() diary('off'));
fprintf('main_parte1 | %s | MATLAB %s\n', datestr(now, 'yyyy-mm-dd HH:MM'), version);

resumen = {};
tTotal = tic;
for f = 1:size(lista, 1)
    if ~ismember(lista{f, 1}, problemas), continue; end
    for s = 1:numel(lista{f, 3})
        nombre = lista{f, 3}{s};
        archivo = fullfile(p1, lista{f, 2}, [nombre '.m']);
        fprintf('\n==================== %s ====================\n', nombre);
        t = tic;
        [ok, msj] = correr_script(archivo);
        dt = toc(t);
        close all;
        if ok
            resumen(end+1, :) = {nombre, 'OK', dt, ''};                                         %#ok<AGROW>
        else
            fprintf(2, 'ERROR en %s: %s\n', nombre, msj);
            resumen(end+1, :) = {nombre, 'ERROR', dt, msj};                                     %#ok<AGROW>
        end
    end
end

fprintf('\n==================== RESUMEN ====================\n');
for r = 1:size(resumen, 1)
    fprintf('%-36s %-6s %8.1f s  %s\n', resumen{r, 1}, resumen{r, 2}, resumen{r, 3}, resumen{r, 4});
end
nErr = sum(strcmp(resumen(:, 2), 'ERROR'));
fprintf('%d scripts, %d con error, %.1f min en total\n', size(resumen, 1), nErr, toc(tTotal)/60);
end

function [ok, msj] = correr_script(archivo)
% Cada script hace "clear": al correrlo dentro de esta funcion solo borra este espacio de trabajo.
% Por eso ok y msj se asignan DESPUES de run (antes se borrarian).
try
    run(archivo);
    ok = true;  msj = '';
catch err
    ok = false;  msj = err.message;
end
end
