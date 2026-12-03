function ref = mt417_leer_referencia_c(archivo)
%MT417_LEER_REFERENCIA_C Lee datos/p10_referencia_c.txt: Adler-32 que dio el programa en C (adpcm_pc info).
%   ref.<senal>.datos, ref.<senal>.pcm (texto hexadecimal), .bytes y .muestras. Si el archivo no existe,
%   devuelve una estructura vacia. Formato: lineas "senal,adler_datos,adler_pcm,bytes,muestras"; '#' = comentario.
ref = struct();
if exist(archivo, 'file') ~= 2, return; end
lin = regexp(fileread(archivo), '[^\r\n]+', 'match');
for i = 1:numel(lin)
    l = strtrim(lin{i});
    if isempty(l) || l(1) == '#' || strncmpi(l, 'senal', 5), continue; end
    p = strsplit(l, ',');
    if numel(p) < 5, continue; end
    ref.(strtrim(p{1})) = struct('datos', strtrim(p{2}), 'pcm', strtrim(p{3}), ...
                                 'bytes', str2double(p{4}), 'muestras', str2double(p{5}));
end
end
