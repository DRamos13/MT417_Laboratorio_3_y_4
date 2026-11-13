%% MT417 - LABORATORIO 3-4 - PROBLEMA 5(a): formateo del flujo MPEG-1 Layer III
% Autor: Daniel Ramos
% Compatible con MATLAB R2021a o superior y con Octave. No usa toolboxes.
%
% Por que se hace: hasta el P4 el codificador produce numeros (global_gain, factores de escala, valores
% cuantificados, tablas). Un .mp3 es esos numeros empaquetados en tramas que cualquier decodificador
% sepa leer: cabecera de 32 bits, CRC-16 opcional, informacion lateral (side info, 17 bytes en mono) y
% datos principales (factores de escala + codigos de Huffman), con la reserva de bits (main_data_begin).
%
% Archivos: transitorios.wav y musica_densa.wav a 64 y 128 kbit/s (conmutacion adaptativa, con reserva),
% mas transitorios a 128 kbit/s CON CRC. Se guardan en datos/resultados/P5_flujo/mp3/.
%
% Pruebas:
%   V1  Regla de padding: bytes por trama = 144 R / fs (no entero); el padding reparte la fraccion y la
%       longitud media medida es 144 R / fs
%   V2  Estructura: recorrer el archivo cabecera a cabecera llega exactamente al final; todas las tramas
%       son MPEG-1, Layer III, mono, a la tasa pedida; protection_bit = 0 solo en el archivo con CRC
%   V3  main_data_begin dentro de 0..511 bytes y coherente con la reserva del codificador (lo verifica
%       mt417_escribir_mp3 en cada trama)
%   V4  CRC-16 (x^16 + x^15 + x^2 + 1): el CRC escrito coincide con el recalculado en todas las tramas
%   V5  Tamano, razon de compresion frente a PCM de 16 bits y tasa efectiva
clc; clear; close all;
tic;

%% 1. Rutas (sube hasta la carpeta que contiene datos/)
raiz = fileparts(mfilename('fullpath')); if isempty(raiz), raiz = pwd; end
while ~exist(fullfile(raiz, 'datos'), 'dir')
    padre = fileparts(raiz);
    if strcmp(padre, raiz), error('No se encontro la carpeta datos/ en la ruta del script'); end
    raiz = padre;
end
addpath(genpath(fullfile(raiz, 'parte1_mp3', 'funciones')));
rutaAudio = fullfile(raiz, 'datos', 'audio');
rutaRef = fullfile(raiz, 'datos', 'referencias');
rutaRes = fullfile(raiz, 'datos', 'resultados', 'P5_flujo');
rutaMp3 = fullfile(rutaRes, 'mp3');
if ~exist(rutaMp3, 'dir'), mkdir(rutaMp3); end
P = mt417_cargar_psy_data(rutaRef);
V = load(fullfile(raiz, 'datos', 'resultados', 'P1_banco_polifasico', 'mpeg_C512_validacion.mat'), 'C', 'D');
C = V.C(:);  D = V.D(:);
[H, B] = mt417_p4_tablas(rutaRef);
fs = 44100;
casos = struct('senal', {'transitorios', 'transitorios', 'musica_densa', 'musica_densa', 'transitorios'}, ...
               'kbps',  {64, 128, 64, 128, 128}, 'crc', {false, false, false, false, true});
fprintf('===== MT417 - PROBLEMA 5(a): FORMATEO DEL FLUJO =====\n\n');

%% V1. Regla de padding
fprintf('V1  Bytes por trama = 144 R / fs:\n');
for R = [64 128]
    bpt = 144*R*1000/fs;
    [bpf, ~, pad] = mt417_longitud_trama(R, fs, 1000);
    fprintf('    %3d kbit/s: 144 R / fs = %.4f bytes -> tramas de %d u %d bytes, padding en %.1f %% (fraccion %.4f); media medida %.4f\n', ...
        R, bpt, floor(bpt), floor(bpt) + 1, 100*mean(pad), bpt - floor(bpt), mean(bpf)/8);
    assert(abs(mean(bpf)/8 - bpt) < 0.01, 'V1: la media no es 144 R / fs');
end

%% 2. Codificar y escribir
Z = struct();  res = [];
for c = 1:numel(casos)
    cs = casos(c);
    if ~isfield(Z, cs.senal)
        x = audioread(fullfile(rutaAudio, [cs.senal '.wav']));
        G = ceil(numel(x)/576) + 2;
        Z.(cs.senal) = mt417_codificar_cadena(x, P, C, struct('G', G));
        Z.(cs.senal).x = x;
    end
    Zs = Z.(cs.senal);
    E = mt417_codificar_senal(Zs, cs.kbps, H, B, struct('reserva', true, 'crc', cs.crc));
    [bytes, inf] = mt417_escribir_mp3(E, H, B, struct('crc', cs.crc));        % V3 se verifica dentro
    nombre = sprintf('%s_%d%s.mp3', cs.senal, cs.kbps, repmat('_crc', 1, cs.crc));
    f = fopen(fullfile(rutaMp3, nombre), 'w'); fwrite(f, bytes, 'uint8'); fclose(f);
    % reconstruccion local del codificador (para comparar en 5(c))
    XR = zeros(576, E.G);
    for g = 1:E.G
        XR(:, g) = mt417_dequantize(E.signo(:, g) .* E.ix(:, g), E.global_gain(g), E.scalefac_l(:, g), ...
            E.scalefac_s(:, :, g), E.preflag(g), 0, E.tipo(g), B, [0 0 0]);
    end
    yLocal = mt417_reconstruir_granulos(XR, E.tipo, D);
    % V2 y V4
    T = mt417_recorrer_tramas(bytes);
    finOK = (T(end).pos + T(end).len - 1 == numel(bytes));
    okCab = all([T.version] == 3 & [T.capa] == 1 & [T.modo] == 3 & [T.kbps] == cs.kbps & [T.proteccion] == ~cs.crc);
    crcOK = true;
    if cs.crc
        for k = 1:numel(T)
            p = T(k).pos; cab = double(bytes(p+2:p+3)); si = double(bytes(p+6:p+22));
            bitsC = [reshape(dec2bin(cab, 8)' - '0', 1, []), reshape(dec2bin(si, 8)' - '0', 1, [])];
            crcOK = crcOK && (mt417_crc16(bitsC) == double(bytes(p+4))*256 + double(bytes(p+5)));
        end
    end
    assert(finOK && okCab && crcOK, 'V2/V4: estructura o CRC incorrectos en %s', nombre);
    dur = numel(Zs.x)/fs;
    r = struct('nombre', nombre, 'senal', cs.senal, 'kbps', cs.kbps, 'crc', cs.crc, 'bytes', numel(bytes), ...
        'tramas', numel(T), 'dur', dur, 'mdbMax', max(inf.main_data_begin), 'padding', sum([T.padding]));
    res = [res, r]; %#ok<AGROW>
    save(fullfile(rutaRes, strrep(nombre, '.mp3', '_local.mat')), 'yLocal', 'E');
end
fprintf('\nV2  Las %d tramas de cada archivo se recorren cabecera a cabecera hasta el ultimo byte; MPEG-1, Layer III, mono: OK\n', res(1).tramas);
fprintf('V3  main_data_begin en 0..511 y coherente con la reserva en todas las tramas: OK (maximo %d bytes)\n', max([res.mdbMax]));
fprintf('V4  CRC-16 escrito = CRC recalculado en las %d tramas del archivo con CRC: OK\n', res(end).tramas);

%% V5. Tabla
fprintf('\nV5  %-26s %8s %7s %10s %11s %12s\n', 'archivo', 'bytes', 'tramas', 'padding', 'compresion', 'tasa [kbit/s]');
for r = res
    pcmBytes = r.dur*fs*2;
    tasa = 8*r.bytes / (r.tramas*1152/fs) / 1000;
    fprintf('    %-26s %8d %7d %10d %10.1f:1 %12.2f\n', r.nombre, r.bytes, r.tramas, r.padding, pcmBytes/r.bytes, tasa);
end
save(fullfile(rutaRes, 'p5a_resultados.mat'), 'res');
fprintf('\nGuardado en datos/resultados/P5_flujo/: mp3/*.mp3, *_local.mat, p5a_resultados.mat  (%.0f s)\n', toc);
fprintf('P5(a) COMPLETADO\n');

%% Para sustentar
% - Cabecera (32 bits): sync 0xFFF, ID = 1 (MPEG-1), capa 01 (Layer III), protection_bit (0 = hay CRC),
%   indice de tasa (4 bits), frecuencia (00 = 44.1 kHz), padding, bit privado, modo (11 = mono), extension
%   de modo, copyright, original y enfasis.
% - Bytes por trama = 1152/8 * R / fs = 144 R / fs: a 128 kbit/s son 417.96 bytes; como la trama tiene
%   bytes enteros, la mayoria lleva 418 (padding = 1) y algunas 417, de modo que la media es exacta.
% - Side info mono (136 bits): main_data_begin (9), privados (5), scfsi (4) y por granulo part2_3_length,
%   big_values, global_gain, scalefac_compress, ventana (tipo, tablas, subblock_gain) o regiones, preflag,
%   scalefac_scale y count1table_select.
% - Reserva de bits: los datos principales de una trama pueden empezar main_data_begin bytes ANTES de su
%   propia ranura, en el espacio que dejaron libre las tramas anteriores.
% - CRC-16 sobre los bits 16..31 de la cabecera y la side info: detecta errores en la parte critica
%   (si la side info esta mal, todo el granulo se lee mal); no protege los datos principales.
