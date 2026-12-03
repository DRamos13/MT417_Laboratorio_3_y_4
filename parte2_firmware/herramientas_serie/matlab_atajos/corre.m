function corre(n)
%CORRE Atajo para ejecutar las pruebas del ESP32 (guiones en MT417_Laboratorio_3\herramientas_serie).
h = 'C:\MT417\MT417_Laboratorio_3\herramientas_serie';
d = 'C:\MT417\MT417_Laboratorio_3\datos';
addpath(h);
switch n
    case 0, mt417_correr('guion_prueba.txt', fullfile(h, 'prueba_conexion.txt'));
    otherwise
        t = readlines(fullfile(h, 'tabla_pruebas.txt'));
        for k = 1:numel(t)
            c = strsplit(strtrim(t(k)), '|');
            if numel(c) >= 3 && str2double(c(1)) == n
                fondo = numel(c) >= 4 && strtrim(c(4)) == "fondo";
                mt417_correr(char(strtrim(c(2))), fullfile(d, char(strtrim(c(3)))), fondo);
                return
            end
        end
        error('Prueba %d no definida en tabla_pruebas.txt', n);
end
end
