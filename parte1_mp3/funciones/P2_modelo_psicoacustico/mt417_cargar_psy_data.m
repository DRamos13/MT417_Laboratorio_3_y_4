function P = mt417_cargar_psy_data(rutaRef)
%MT417_CARGAR_PSY_DATA Carga las tablas del modelo psicoacustico II
%   (Layer III, fs = 44.1 kHz) extraidas del software de referencia ISO
%   dist10 y calcula la funcion de dispersion s3 como lo hace dist10.
%   Compatible con MATLAB R2021a o superior. No usa toolboxes.
%
%   P = mt417_cargar_psy_data(rutaRef)
%     rutaRef : carpeta datos/referencias/ (donde estan psy_data_44k_*.txt)
%
%   Archivos que lee (creados por herramientas/extraer_psy_data.py, sin
%   copiar nada a mano; ver datos/fuentes_psy_data.txt):
%     psy_data_44k_largo.txt      63 particiones de bloque largo
%     psy_data_44k_corto.txt      39 particiones de bloque corto
%     psy_data_44k_sfb_largo.txt  21 bandas de factores de escala largas
%     psy_data_44k_sfb_corto.txt  12 bandas de factores de escala cortas
%
%   CONVENCION DE INDICES: en los archivos los indices estan en base 0
%   (como en dist10). En la estructura P se pasan a base 1 (MATLAB):
%   la particion b de dist10 es la fila b+1; la linea FFT k es k+1.
%
%   Campos de P:
%     P.fs                     44100
%     P.largo.numlines (63x1)  lineas FFT de 1024 en cada particion
%     P.largo.minval           SNR minima exigida (dB)
%     P.largo.qthr             umbral en silencio (escala interna de dist10)
%     P.largo.norm             normalizacion de la energia dispersada
%     P.largo.bval             posicion de la particion (Bark)
%     P.largo.ini, P.largo.fin primera y ultima linea FFT (base 1)
%     P.largo.particion (513x1) particion (1..63) de cada linea FFT;
%                              0 = linea no cubierta por la tabla
%     P.corto.(numlines, qthr, norm, SNR, bval, ini, fin)  39 particiones
%     P.corto.particion (129x1) idem para la FFT de 256
%     P.sfb_l.(cbw, bu, bo, w1, w2) 21 bandas (bu, bo en base 1)
%     P.sfb_s.(cbw, bu, bo, w1, w2) 12 bandas (bu, bo en base 1)
%     P.s3_l (63x63), P.s3_s (39x39)  funcion de dispersion de dist10:
%                              s3(b,k) = dispersion de la particion k
%                              sobre la particion b (energia, no dB)
%
%   LINEAS NO CUBIERTAS: las tablas de 44.1 kHz cubren 465 de las 513
%   lineas de la FFT larga (hasta ~20.0 kHz) y 109 de las 129 de la corta
%   (hasta ~18.8 kHz). En dist10 el vector partition_l es "static" y vale
%   0 donde la tabla no escribe, de modo que esas lineas acaban sumadas a
%   la particion 0, aunque el bucle de l3psy.c comprueba "if (tp >= 0)",
%   lo que sugiere que la intencion era excluirlas. Aqui se marcan con 0
%   y los scripts del Problema 2 las EXCLUYEN (decision documentada).

if nargin < 1 || isempty(rutaRef)
    error('Uso: P = mt417_cargar_psy_data(rutaRef)');
end

P.fs = 44100;

%% Particiones de bloque largo (FFT de 1024 -> 513 lineas)
M = leer_tabla(fullfile(rutaRef,'psy_data_44k_largo.txt'), 6);
comprobar_indices(M(:,1), 'psy_data_44k_largo.txt');
P.largo.numlines = M(:,2);
P.largo.minval   = M(:,3);
P.largo.qthr     = M(:,4);
P.largo.norm     = M(:,5);
P.largo.bval     = M(:,6);
[P.largo.ini, P.largo.fin, P.largo.particion] = mapa_lineas(P.largo.numlines, 513);

%% Particiones de bloque corto (FFT de 256 -> 129 lineas)
M = leer_tabla(fullfile(rutaRef,'psy_data_44k_corto.txt'), 6);
comprobar_indices(M(:,1), 'psy_data_44k_corto.txt');
P.corto.numlines = M(:,2);
P.corto.qthr     = M(:,3);
P.corto.norm     = M(:,4);
P.corto.SNR      = M(:,5);
P.corto.bval     = M(:,6);
[P.corto.ini, P.corto.fin, P.corto.particion] = mapa_lineas(P.corto.numlines, 129);

%% Bandas de factores de escala
M = leer_tabla(fullfile(rutaRef,'psy_data_44k_sfb_largo.txt'), 6);
comprobar_indices(M(:,1), 'psy_data_44k_sfb_largo.txt');
P.sfb_l = sfb_struct(M);
M = leer_tabla(fullfile(rutaRef,'psy_data_44k_sfb_corto.txt'), 6);
comprobar_indices(M(:,1), 'psy_data_44k_sfb_corto.txt');
P.sfb_s = sfb_struct(M);

%% Funcion de dispersion (L3para_read de dist10)
P.s3_l = dispersion_dist10(P.largo.bval);
P.s3_s = dispersion_dist10(P.corto.bval);
end

% ======================================================================
function M = leer_tabla(ruta, ncol)
% Lee un archivo de texto con una fila de encabezado y ncol columnas.
fid = fopen(ruta,'r');
if fid < 0
    error(['No se encuentra %s. Ejecute herramientas/extraer_psy_data.py ' ...
        '(ver datos/fuentes_psy_data.txt).'], ruta);
end
fgetl(fid);                                   % encabezado
C = textscan(fid, repmat('%f',1,ncol));
fclose(fid);
M = [C{:}];
if isempty(M) || any(~isfinite(M(:)))
    error('%s: datos vacios o no numericos', ruta);
end
end

function comprobar_indices(idx, nombre)
% Misma comprobacion que L3para_read: indices 0, 1, 2, ... en orden.
if ~isequal(idx(:)', 0:numel(idx)-1)
    error('%s: indices fuera de orden', nombre);
end
end

function [ini, fin, particion] = mapa_lineas(numlines, nLineas)
fin = cumsum(numlines);                 % ultima linea (base 1)
ini = fin - numlines + 1;               % primera linea (base 1)
particion = zeros(nLineas,1);           % 0 = linea no cubierta
for b = 1:numel(numlines)
    particion(ini(b):fin(b)) = b;
end
end

function S = sfb_struct(M)
S.cbw = M(:,2);
S.bu  = M(:,3) + 1;                     % base 0 -> base 1
S.bo  = M(:,4) + 1;
S.w1  = M(:,5);
S.w2  = M(:,6);
end

function s3 = dispersion_dist10(bval)
% Copia directa de L3para_read (dist10/lsf/encoder/l3psy.c):
%   tempx = (bval(i)-bval(j)) * 3.0   si j >= i  (enmascaramiento hacia
%                                                  frecuencias bajas)
%         = (bval(i)-bval(j)) * 1.5   si j <  i  (hacia frecuencias altas)
%   x     = 8((tempx-0.5)^2 - 2(tempx-0.5))  si 0.5 <= tempx <= 2.5
%   tempx = tempx + 0.474
%   tempy = 15.811389 + 7.5 tempx - 17.5 sqrt(1 + tempx^2)   [dB]
%   s3    = 10^((x + tempy)/10), o 0 si tempy <= -60 dB
% Nota: en dist10, LN_TO_LOG10 = ln(10)/10, asi que exp((x+tempy)*LN_TO_LOG10)
% es 10^((x+tempy)/10).
n = numel(bval);
s3 = zeros(n,n);
for i = 1:n
    for j = 1:n
        if j >= i
            tempx = (bval(i) - bval(j)) * 3.0;
        else
            tempx = (bval(i) - bval(j)) * 1.5;
        end
        if tempx >= 0.5 && tempx <= 2.5
            t = tempx - 0.5;
            x = 8.0 * (t*t - 2.0*t);
        else
            x = 0.0;
        end
        tempx = tempx + 0.474;
        tempy = 15.811389 + 7.5*tempx - 17.5*sqrt(1.0 + tempx*tempx);
        if tempy > -60.0
            s3(i,j) = 10^((x + tempy)/10);
        end
    end
end
end
