%% MT417 - Ordenar datos/ en subcarpetas (se ejecuta UNA vez)
% Autor: Daniel Ramos
% Mueve los archivos sueltos de datos/ a:
%   datos/audio/                              senales WAV de prueba
%   datos/referencias/                        tablas y ventanas ISO + archivos de fuentes
%   datos/resultados/P1_banco_polifasico/     figuras y .mat del Problema 1
%   datos/resultados/P2_modelo_psicoacustico/ figuras y .mat del Problema 2
% Es seguro repetirlo: solo mueve lo que aun esta suelto en datos/.
clc; clear;
rutaScript = fileparts(mfilename('fullpath'));
if isempty(rutaScript), rutaScript = pwd; end
raiz = rutaScript;
while ~exist(fullfile(raiz,'datos'),'dir') && ~strcmp(raiz, fileparts(raiz))
    raiz = fileparts(raiz);
end
rutaDatos = fullfile(raiz,'datos');
destinos = {'audio', 'referencias', ...
            fullfile('resultados','P1_banco_polifasico'), ...
            fullfile('resultados','P2_modelo_psicoacustico')};
for k = 1:numel(destinos)
    if ~exist(fullfile(rutaDatos,destinos{k}),'dir'), mkdir(fullfile(rutaDatos,destinos{k})); end
end
reglas = {
    '*.wav',                      destinos{1}
    'fuentes_*.txt',              destinos{2}
    'mpeg_*.txt',                 destinos{2}
    'psy_data_*.txt',             destinos{2}
    'mpeg_C512_validacion.mat',   destinos{3}
    'p1*.png',                    destinos{3}
    'p1*.mat',                    destinos{3}
    'p2*.png',                    destinos{4}
    'p2*.mat',                    destinos{4}
    'psy_tablas_44k.mat',         destinos{4}
};
n = 0;
for r = 1:size(reglas,1)
    L = dir(fullfile(rutaDatos, reglas{r,1}));
    for j = 1:numel(L)
        if L(j).isdir, continue; end
        movefile(fullfile(rutaDatos,L(j).name), fullfile(rutaDatos,reglas{r,2},L(j).name));
        n = n + 1;
    end
end
fprintf('Archivos movidos: %d\n', n);
resto = dir(rutaDatos);  resto = resto(~[resto.isdir]);
if isempty(resto)
    fprintf('datos/ solo contiene subcarpetas. Orden completado.\n');
else
    fprintf('Quedan sueltos en datos/ (revisar a mano):\n');
    fprintf('   %s\n', resto.name);
end
