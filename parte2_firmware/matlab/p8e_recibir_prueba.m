function [x, y, info] = p8e_recibir_prueba(leerLinea, leerBytes)
%P8E_RECIBIR_PRUEBA Recibe el resultado del comando "prueba" del firmware sistema.
%   [x, y, info] = p8e_recibir_prueba(@() readline(s), @(n) read(s, n, "uint8"))
%   x, y : matrices bloque x nbloques (entrada y salida del filtro, escala +-1). A diferencia de
%          las capturas del P7, aqui los bloques son CONTINUOS: el firmware genera el ruido y filtra
%          sin interrupciones, asi que x(:) e y(:) se pueden usar como una sola senal.
%   info : fs_diseno, bloque, nbloques, tipo ('fir' | 'biquad' | 'eq'), g (ganancias del EQ), cabecera
%   Protocolo (main.c, comando_prueba):
%     #PRUEBA fs_diseno=16000 bloque=8192 nbloques=16 formato=s24le canales=2 tipo=fir g=0.00,0.00,0.00
%     #BLOQUE k   seguido de 3*bloque bytes de x y 3*bloque bytes de y (24 bits, little endian)
%     #FIN
%   Compatible con MATLAB R2021a y GNU Octave.
cab = '';
for intento = 1:200
    linea = strtrim(char(leerLinea()));
    if strncmp(linea, '#ERROR', 6), error('El ESP32 respondio: %s', linea); end
    if strncmp(linea, '#PRUEBA', 7), cab = linea; break; end
end
if isempty(cab), error('No llego la cabecera #PRUEBA (revisar puerto, firmware sistema y comando).'); end
info.cabecera  = cab;
info.fs_diseno = campo(cab, 'fs_diseno', true);
info.bloque    = campo(cab, 'bloque', true);
info.nbloques  = campo(cab, 'nbloques', true);
info.tipo      = campo(cab, 'tipo', false);
info.g         = str2double(strsplit(campo(cab, 'g', false), ','));
if ~strcmp(campo(cab, 'formato', false), 's24le') || campo(cab, 'canales', true) ~= 2
    error('Formato no soportado: %s', cab);
end
B = info.bloque;
x = zeros(B, info.nbloques); y = x;
for k = 0:info.nbloques-1
    linea = '';
    for intento = 1:50
        linea = strtrim(char(leerLinea()));
        if strncmp(linea, '#', 1), break; end
    end
    if ~strcmp(linea, sprintf('#BLOQUE %d', k))
        error('Se esperaba "#BLOQUE %d" y llego "%s"', k, linea);
    end
    bx = leerBytes(3*B); by = leerBytes(3*B);
    if numel(bx) ~= 3*B || numel(by) ~= 3*B, error('Bloque %d incompleto', k); end
    x(:, k+1) = s24(bx); y(:, k+1) = s24(by);
end
for intento = 1:20
    fin = strtrim(char(leerLinea()));
    if strncmp(fin, '#', 1), break; end
end
if ~strcmp(fin, '#FIN'), warning('No llego #FIN (llego "%s"); los datos recibidos son validos.', fin); end
end

function v = s24(b)
b = double(reshape(b(:), 3, []));
v = b(1,:) + 256*b(2,:) + 65536*b(3,:);
v(v >= 2^23) = v(v >= 2^23) - 2^24;
v = v(:) / 2^23;
end

function v = campo(cab, nombre, numerico)
t = regexp(cab, ['(?:^|\s)' nombre '=(\S+)'], 'tokens', 'once');
if isempty(t), error('Falta el campo %s en la cabecera: %s', nombre, cab); end
v = t{1};
if numerico, v = str2double(v); end
end
