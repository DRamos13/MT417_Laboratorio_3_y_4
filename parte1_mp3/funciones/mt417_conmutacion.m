function [tipoUsado, tipoOld] = mt417_conmutacion(pe, tipoOld, umbral)
% MT417_CONMUTACION  Maquina de estados de conmutacion de ventanas (l3psy.c, dist10).
% Autor: Daniel Ramos
%   [tipoUsado, tipoOld] = mt417_conmutacion(pe, tipoOld, umbral)
%   Tipos: 0 = larga (normal), 1 = inicio, 2 = corta, 3 = parada.
%   tipoOld : tipo decidido en el granulo anterior (0 al comenzar)
%   tipoUsado: tipo de ventana que se aplica a la MDCT de ESTE granulo
% Reglas (umbral = 1800 en la norma):
%   PE < umbral : old larga o parada -> decide larga; old corta -> decide parada
%   PE >= umbral: decide corta; si old era larga pasa a inicio (se usa inicio);
%                 si old era parada pasa a corta
% El tipo usado es el 'old' (corregido); el decidido pasa a ser el 'old' siguiente.
if nargin < 3 || isempty(umbral), umbral = 1800; end
if pe < umbral
    switch tipoOld
        case {0, 3}, decidido = 0;
        case 2,      decidido = 3;
        otherwise,   error('Secuencia de bloques invalida: inicio seguido de PE baja.');
    end
else
    decidido = 2;
    if tipoOld == 0, tipoOld = 1; end
    if tipoOld == 3, tipoOld = 2; end
end
tipoUsado = tipoOld;
tipoOld   = decidido;
end
