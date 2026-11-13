function [H, B] = mt417_p4_tablas(rutaRef)
%MT417_P4_TABLAS Tablas de Huffman (H) y limites de bandas de factores de escala (B), con cache.
%   [H, B] = mt417_p4_tablas()          busca datos/referencias subiendo desde esta funcion
%   [H, B] = mt417_p4_tablas(rutaRef)   usa esa carpeta (huffman_iso.txt y sfb_44k_iso.txt)
%   Las tablas se leen una sola vez (variable persistente): las funciones de interfaz del P4 se
%   llaman por cada granulo y no conviene releer los archivos cada vez.
% Autor: Daniel Ramos. Compatible con MATLAB R2021a y Octave.
persistent Hc Bc
if isempty(Hc)
    if nargin < 1 || isempty(rutaRef)
        r = fileparts(mfilename('fullpath'));
        while ~exist(fullfile(r, 'datos', 'referencias'), 'dir')
            p = fileparts(r);
            if strcmp(p, r), error('mt417_p4_tablas: no se encontro datos/referencias'); end
            r = p;
        end
        rutaRef = fullfile(r, 'datos', 'referencias');
    end
    Hc = mt417_cargar_huffman(rutaRef);
    Bc = mt417_cargar_sfb(rutaRef);
end
H = Hc; B = Bc;
end
