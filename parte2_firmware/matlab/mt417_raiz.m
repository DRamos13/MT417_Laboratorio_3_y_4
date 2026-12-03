function [raiz, rutaDatos] = mt417_raiz()
%MT417_RAIZ Carpeta raiz del repositorio y carpeta datos (las crea si falta), calculadas desde
%   la ubicacion de este archivo (parte2_firmware/matlab), asi el codigo corre desde cualquier carpeta.
aqui = fileparts(mfilename('fullpath'));
raiz = fileparts(fileparts(aqui));
rutaDatos = fullfile(raiz, 'datos');
if exist(rutaDatos, 'dir') ~= 7, mkdir(rutaDatos); end
end
