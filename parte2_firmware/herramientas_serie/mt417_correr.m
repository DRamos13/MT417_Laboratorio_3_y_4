function mt417_correr(guion, salida, enSegundoPlano)
%MT417_CORRER Ejecuta un guion de comandos para el ESP32 (COM8) y guarda la respuesta.
%   mt417_correr('guion_x.txt', 'C:\...\salida.txt')        espera a que termine
%   mt417_correr('guion_x.txt', 'C:\...\salida.txt', true)  lo lanza en una ventana aparte
aqui = fileparts(mfilename('fullpath'));
py = 'C:\Espressif\python_env\idf5.5_py3.11_env\Scripts\python.exe';
cmd = sprintf('"%s" "%s" "%s" "%s" COM8', py, fullfile(aqui, 'mt417_serie.py'), fullfile(aqui, guion), salida);
if nargin > 2 && enSegundoPlano
    system(['start "MT417 ESP32" cmd /c "' cmd ' & pause"']);
    fprintf('Lanzado en otra ventana. Registro: %s\n', salida);
else
    [st, out] = system(cmd);
    fprintf('%s\n(estado %d)\n', out, st);
end
end
