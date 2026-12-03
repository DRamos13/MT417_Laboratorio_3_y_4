function varargout = mt417_wav_ima(accion, archivo, varargin)
%MT417_WAV_IMA Escribe y lee WAV IMA ADPCM (wFormatTag 0x0011) y PCM de 16 bits con la cabecera del P10(a).
%   mt417_wav_ima('escribir', archivo, by, fs, n)      by = bytes de mt417_adpcm_cod, n = muestras reales (fact)
%   mt417_wav_ima('escribir_pcm', archivo, x, fs)      x enteros de 16 bits
%   [y, fs, I] = mt417_wav_ima('leer', archivo)        IMA o PCM 16 bits -> y (double, enteros int16, mono)
%   I = mt417_wav_ima('info', archivo)                 cabecera: formato, fs, block_align, muestras, offset, bytes
%   La cabecera ocupa 512 bytes exactos (un chunk JUNK rellena hasta que los datos empiezan en el byte 512),
%   igual que wav_cabecera_ima()/wav_cabecera_pcm16() en componentes/mt417_codec/wav_io.c. El lector acepta
%   cualquier WAV estandar (con LIST, JUNK, etc.). Compatible con MATLAB R2021a, sin toolboxes.
switch lower(accion)
    case 'escribir'
        [by, fs, n] = varargin{1:3}; by = uint8(by(:));
        assert(mod(numel(by), 256) == 0, 'los datos IMA deben ser bloques completos de 256 bytes');
        bps = round(fs * 256 / 505);
        fmt = [u16(17) u16(1) u32(fs) u32(bps) u16(256) u16(4) u16(2) u16(505)];   % 20 bytes
        cuerpo = [uint8('fmt ') u32(20) fmt uint8('fact') u32(4) u32(n)];
        escribir(archivo, cuerpo, by);
    case 'escribir_pcm'
        [x, fs] = varargin{1:2}; x = double(x(:));
        assert(all(x == round(x)) && all(abs(x + 0.5) <= 32768), 'x debe ser enteros de 16 bits');
        v = mod(x, 65536); by = uint8([mod(v, 256) floor(v / 256)].'); by = by(:);
        fmt = [u16(1) u16(1) u32(fs) u32(2*fs) u16(2) u16(16)];
        escribir(archivo, [uint8('fmt ') u32(16) fmt], by);
    case {'leer', 'info'}
        fid = fopen(archivo, 'r'); assert(fid > 0, 'No se pudo abrir %s', archivo);
        b = fread(fid, Inf, 'uint8=>double'); fclose(fid);
        assert(numel(b) >= 12 && isequal(char(b(1:4).'), 'RIFF') && isequal(char(b(9:12).'), 'WAVE'), '%s no es RIFF/WAVE', archivo);
        I = struct('formato', 0, 'canales', 0, 'fs', 0, 'bits', 0, 'block_align', 0, 'muestras_bloque', 1, ...
                   'muestras', NaN, 'offset_datos', 0, 'bytes_datos', 0);
        p = 13;
        while p + 7 <= numel(b)
            id = char(b(p:p+3).'); tam = l32(b(p+4:p+7));
            switch id
                case 'fmt '
                    q = b(p+8:p+8+tam-1);
                    I.formato = l16(q(1:2)); I.canales = l16(q(3:4)); I.fs = l32(q(5:8));
                    I.block_align = l16(q(13:14)); I.bits = l16(q(15:16));
                    if I.formato == 17 && tam >= 20, I.muestras_bloque = l16(q(19:20)); end
                case 'fact'
                    I.muestras = l32(b(p+8:p+11));
                case 'data'
                    I.offset_datos = p + 7; I.bytes_datos = min(tam, numel(b) - (p + 7));
                    break
            end
            p = p + 8 + tam + mod(tam, 2);
        end
        assert(I.offset_datos > 0 && I.formato > 0, '%s: falta el chunk fmt o data', archivo);
        datos = b(I.offset_datos + (1:I.bytes_datos));
        if I.formato == 1
            assert(I.bits == 16, 'Solo PCM de 16 bits');
            v = datos(1:2:end) + 256 * datos(2:2:end); v(v >= 32768) = v(v >= 32768) - 65536;
            y = mean(reshape(v(1:I.canales*floor(numel(v)/I.canales)), I.canales, []), 1).';
            if I.canales == 2, y = floor(y); end                       % (L+R)/2 como el lector en C
            I.muestras = numel(y);
        elseif I.formato == 17
            assert(I.canales == 1, 'Solo IMA ADPCM mono');
            nb = floor(I.bytes_datos / I.block_align);
            if isnan(I.muestras), I.muestras = nb * I.muestras_bloque; end
            y = [];
            if strcmpi(accion, 'leer'), y = mt417_adpcm_dec(datos(1:nb*I.block_align), I.muestras, 'ima', I.block_align); end
        else
            error('Formato 0x%04X no soportado', I.formato);
        end
        if strcmpi(accion, 'info'), varargout = {I}; else, varargout = {y, I.fs, I}; end
    otherwise
        error('accion: escribir, escribir_pcm, leer o info');
end
end

function escribir(archivo, cuerpo, by)
% RIFF + cuerpo (fmt[, fact]) + JUNK hasta 504 + 'data' + tamano  => los datos empiezan en el byte 512
junk = 512 - 8 - (12 + numel(cuerpo)) - 8;
h = [uint8('RIFF') u32(512 - 8 + numel(by)) uint8('WAVE') cuerpo uint8('JUNK') u32(junk) zeros(1, junk, 'uint8') ...
     uint8('data') u32(numel(by))];
assert(numel(h) == 512);
fid = fopen(archivo, 'w'); assert(fid > 0, 'No se pudo crear %s', archivo);
fwrite(fid, h, 'uint8'); fwrite(fid, by, 'uint8'); fclose(fid);
end
function b = u16(v), b = uint8([mod(v, 256) floor(v / 256)]); end
function b = u32(v), b = uint8(mod(floor(v ./ 256.^(0:3)), 256)); end
function v = l16(b), v = b(1) + 256*b(2); end
function v = l32(b), v = b(1) + 256*b(2) + 65536*b(3) + 16777216*b(4); end
