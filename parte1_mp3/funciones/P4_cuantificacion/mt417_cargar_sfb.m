function B = mt417_cargar_sfb(rutaDatos, archivo)
%MT417_CARGAR_SFB Limites de las bandas de factores de escala (44.1 kHz).
%   B = mt417_cargar_sfb(rutaDatos)          lee datos/referencias/sfb_44k_iso.txt
%   B = mt417_cargar_sfb(rutaDatos, archivo) lee otro archivo con el mismo
%                                            formato (p. ej. sfb_44k_pdmp3.txt)
%   B.largo (23 x 1): limites en lineas MDCT, base 0 (0, 4, ..., 576)
%   B.corto (14 x 1): limites por ventana corta, base 0 (0, 4, ..., 192)
%   La banda sfb (base 1) ocupa las lineas B.largo(sfb)+1 .. B.largo(sfb+1).
%   Extraidos automaticamente de dist10 (herramientas/extraer_sfb_iso.py).
%   Compatible con MATLAB R2021a.
% Origen: Problema 4 del grupo (W. G. Taipe), validado contra dist10; adaptado al repositorio de D. Ramos.
if nargin < 2, archivo = 'sfb_44k_iso.txt'; end
ruta = fullfile(rutaDatos, archivo);
fid = fopen(ruta, 'r');
if fid < 0
    error('No se encuentra %s (ver herramientas/extraer_sfb_iso.py).', ruta);
end
B = struct('largo', [], 'corto', []);
while true
    linea = fgetl(fid);
    if ~ischar(linea), break; end
    linea = strtrim(linea);
    if isempty(linea) || linea(1) == '#', continue; end
    [nombre, resto] = strtok(linea);
    v = sscanf(resto, '%d');
    switch nombre
        case 'largo', B.largo = v(:);
        case 'corto', B.corto = v(:);
    end
end
fclose(fid);
if numel(B.largo) ~= 23 || numel(B.corto) ~= 14
    error('%s: tamanos incorrectos', archivo);
end
end
