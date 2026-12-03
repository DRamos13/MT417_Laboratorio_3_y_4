function [x, fs, info] = p7_cargar_captura(rutaDatos, etiqueta, opciones)
%P7_CARGAR_CAPTURA Lee una captura hecha con p7_captura_serial.m y la deja en +-1.
%   [x, fs, info] = p7_cargar_captura(rutaDatos, etiqueta)
%   [x, fs, info] = p7_cargar_captura(rutaDatos, etiqueta, opciones)
%
%   Busca datos/p7_captura_<etiqueta>.mat; si no existe, usa el .wav con el mismo nombre.
%   Del .mat que escribe p7_captura_serial.m (variables x [bloque x nbloques, +-1], info, fs, etiqueta) toma:
%     fs      el escalar llamado fs, Fs, fs_hz o similar (si falta, opciones.fs, 44100 por defecto)
%     x       la variable llamada x, audio, muestras, senal, y, xf, datos o captura; si ninguna
%             existe, la matriz numerica con mas elementos. Se aplana por columnas (bloque a bloque).
%   Escala: si el maximo en valor absoluto supera 2, se interpretan como cuentas de 24 bits y se
%   dividen entre 2^23 (queda en +-1, como el medidor del firmware). Se imprime lo que se uso.
%
%   opciones.bloque  tamano de bloque continuo de la captura (16384 por defecto, ver firmware)
%   opciones.fs      frecuencia de muestreo si el archivo no la trae
%   info             struct con archivo, variable, escala, bloque, nBloques
%   Compatible con MATLAB R2021a.
if nargin < 3, opciones = struct(); end
if ~isfield(opciones, 'bloque'), opciones.bloque = 16384; end
if ~isfield(opciones, 'fs'),     opciones.fs = 44100;     end

base = fullfile(rutaDatos, ['p7_captura_' etiqueta]);
fs = [];
if exist([base '.mat'], 'file') == 2
    S = load([base '.mat']);
    campos = fieldnames(S);
    % frecuencia de muestreo
    for k = {'fs', 'Fs', 'fs_hz', 'FS', 'fsHz', 'frecuencia_muestreo'}
        n = k{1};
        if isfield(S, n) && isnumeric(S.(n)) && isscalar(S.(n)) && S.(n) > 1000
            fs = double(S.(n)); break
        end
    end
    % bloque continuo y fs del propio archivo (p7_captura_serial.m guarda x, info, fs, etiqueta)
    if isfield(S, 'info') && isstruct(S.info)
        if isfield(S.info, 'bloque') && isnumeric(S.info.bloque) && S.info.bloque > 0
            opciones.bloque = double(S.info.bloque);
        end
        if isempty(fs) && isfield(S.info, 'fs') && isnumeric(S.info.fs) && S.info.fs > 1000
            fs = double(S.info.fs);
        end
    end
    % senal
    nombre = '';
    for k = {'x', 'audio', 'muestras', 'senal', 'y', 'xf', 'datos', 'captura'}
        n = k{1};
        if isfield(S, n) && isnumeric(S.(n)) && numel(S.(n)) > 1000
            nombre = n; break
        end
    end
    if isempty(nombre)
        mejor = 0;
        for i = 1:numel(campos)
            v = S.(campos{i});
            if isnumeric(v) && numel(v) > mejor && numel(v) > 1000
                mejor = numel(v); nombre = campos{i};
            end
        end
    end
    if isempty(nombre)
        error('p7_cargar_captura: %s.mat no contiene un vector de muestras (variables: %s)', ...
            base, strjoin(campos', ', '));
    end
    x = double(S.(nombre)(:));
    origen = [base '.mat'];
elseif exist([base '.wav'], 'file') == 2
    [y, fsw] = audioread([base '.wav']);
    x = double(y(:, 1));
    fs = fsw;
    nombre = 'wav';
    origen = [base '.wav'];
else
    error('p7_cargar_captura: no existe %s.mat ni %s.wav', base, base);
end
if isempty(fs)
    fs = opciones.fs;
    warning('p7_cargar_captura: el archivo no trae fs; se usa %g Hz', fs);
end

pico = max(abs(x));
if pico > 2
    if pico > 2^23 * 1.001
        error('p7_cargar_captura: pico %g fuera de 24 bits; no se reconoce la escala', pico);
    end
    x = x / 2^23;
    escala = 'cuentas de 24 bits / 2^23';
else
    escala = 'ya normalizada a +-1';
end
nb = floor(numel(x) / opciones.bloque);
info = struct('archivo', origen, 'variable', nombre, 'escala', escala, ...
              'bloque', opciones.bloque, 'nBloques', nb);
fprintf('  captura %-28s var=%s | %d muestras (%.2f s, fs=%g Hz) | %s | %d bloques de %d\n', ...
    etiqueta, nombre, numel(x), numel(x)/fs, fs, escala, nb, opciones.bloque);
end
