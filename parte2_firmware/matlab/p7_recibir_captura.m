function [x, info] = p7_recibir_captura(leerLinea, leerBytes)
%P7_RECIBIR_CAPTURA Recibe una captura del firmware p7_audio_basico.
%   [x, info] = p7_recibir_captura(leerLinea, leerBytes)
%     leerLinea : funcion sin argumentos que devuelve la siguiente linea de
%                 texto (sin el terminador LF), p. ej. @() readline(s)
%     leerBytes : funcion leerBytes(n) que devuelve n bytes (uint8),
%                 p. ej. @(n) read(s, n, "uint8")
%     x         : matriz bloque x nbloques con las muestras en [-1, 1)
%                 (escala completa de 24 bits). Cada columna es un bloque
%                 CONTIGUO; entre bloques hay un hueco (el ESP32 deja de
%                 guardar mientras envia), asi que no se deben concatenar
%                 para analisis que supongan continuidad.
%     info      : fs, bloque, nbloques, formato, fuente, ranura, hpf, cabecera
%
%   Protocolo (ver comando_captura en main.c):
%     #CAPTURA fs=44100 bloque=16384 nbloques=N formato=s24le fuente=cruda ranura=0 hpf=20.0
%     #BLOQUE 0     seguido de 3*bloque bytes (24 bits, little endian, con signo)
%     ...
%     #FIN
%   Las lineas que no empiezan con '#' (eco del comando, mensajes) se ignoran.
%   Compatible con MATLAB R2021a y con GNU Octave (sin toolboxes).

cab = '';
for intento = 1:200
    linea = strtrim(char(leerLinea()));
    if startsWith_(linea, '#ERROR')
        error('El ESP32 respondio: %s', linea);
    end
    if startsWith_(linea, '#CAPTURA')
        cab = linea;
        break;
    end
end
if isempty(cab)
    error('No llego la cabecera #CAPTURA (revisar puerto, baudios y firmware).');
end

info.cabecera = cab;
info.fs       = campo_num(cab, 'fs');
info.bloque   = campo_num(cab, 'bloque');
info.nbloques = campo_num(cab, 'nbloques');
info.formato  = campo_txt(cab, 'formato');
info.fuente   = campo_txt(cab, 'fuente');
info.ranura   = campo_num(cab, 'ranura');
info.hpf      = campo_num(cab, 'hpf');
if ~strcmp(info.formato, 's24le')
    error('Formato no soportado: %s', info.formato);
end

x = zeros(info.bloque, info.nbloques);
for k = 0:info.nbloques-1
    linea = '';
    for intento = 1:50
        linea = strtrim(char(leerLinea()));
        if startsWith_(linea, '#')
            break;
        end
    end
    if startsWith_(linea, '#ERROR')
        error('El ESP32 respondio: %s', linea);
    end
    esperado = sprintf('#BLOQUE %d', k);
    if ~strcmp(linea, esperado)
        error('Se esperaba "%s" y llego "%s"', esperado, linea);
    end
    b = leerBytes(3*info.bloque);
    if numel(b) ~= 3*info.bloque
        error('Bloque %d incompleto: %d de %d bytes', k, numel(b), 3*info.bloque);
    end
    x(:, k+1) = s24le_a_double(b) / 2^23;
end

fin = '';
for intento = 1:20
    fin = strtrim(char(leerLinea()));
    if startsWith_(fin, '#')
        break;
    end
end
if ~strcmp(fin, '#FIN')
    warning('No llego #FIN (llego "%s"); los datos recibidos son validos.', fin);
end
end

% ======================================================================
function v = s24le_a_double(b)
% Bytes [b0 b1 b2 b0 b1 b2 ...] (little endian, complemento a 2) -> enteros.
b = double(reshape(b(:), 3, []));
v = b(1,:) + 256*b(2,:) + 65536*b(3,:);
v(v >= 2^23) = v(v >= 2^23) - 2^24;
v = v(:);
end

function v = campo_num(cab, nombre)
t = regexp(cab, [nombre '=([-+0-9.eE]+)'], 'tokens', 'once');
if isempty(t)
    error('Falta el campo %s en la cabecera: %s', nombre, cab);
end
v = str2double(t{1});
end

function v = campo_txt(cab, nombre)
t = regexp(cab, [nombre '=(\S+)'], 'tokens', 'once');
if isempty(t)
    error('Falta el campo %s en la cabecera: %s', nombre, cab);
end
v = t{1};
end

function tf = startsWith_(s, p)
% startsWith para char, valido tambien en Octave antiguo
tf = numel(s) >= numel(p) && strcmp(s(1:numel(p)), p);
end
