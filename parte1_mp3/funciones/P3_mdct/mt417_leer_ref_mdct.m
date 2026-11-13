function ref = mt417_leer_ref_mdct(archivo)
% MT417_LEER_REF_MDCT  Lee datos/referencias/mdct_ref_dist10.txt (ver fuentes_mdct_dist10.txt).
% Autor: Daniel Ramos
%   ref.entrada (12 x 36), ref.tipo (12 x 1), ref.salida (12 x 18) : mdct() de dist10
%   ref.maripEnt, ref.maripSal (32 x 18, banda-mayor)               : mariposas de dist10
fid = fopen(archivo, 'r');
if fid < 0, error('No se pudo abrir %s', archivo); end
cleanup = onCleanup(@() fclose(fid));
filas = {};
while true
    l = fgetl(fid);
    if ~ischar(l), break; end
    if isempty(l) || l(1) == '#', continue; end
    filas{end+1} = sscanf(l, '%f').'; %#ok<AGROW>
end
assert(numel(filas) == 13, 'El archivo de referencia debe tener 13 filas de datos.');
M = vertcat(filas{1:12});
ref.entrada = M(:,1:36);  ref.tipo = M(:,37);  ref.salida = M(:,38:55);
v = filas{13};  assert(numel(v) == 1152);
ref.maripEnt = reshape(v(1:576), 18, 32).';
ref.maripSal = reshape(v(577:1152), 18, 32).';
end
