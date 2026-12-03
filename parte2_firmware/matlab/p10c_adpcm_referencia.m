%% MT417 - LABORATORIO 3-4 - PROBLEMA 10(c): IMA ADPCM, referencia en MATLAB y verificacion del C
% Compatible con MATLAB R2021a o superior. Sin toolboxes.
% - Muestras por bloque y razon de compresion exactas con nBlockAlign = 256.
% - Codifica tono_1k, transitorios y musica_densa (Parte I) con mt417_adpcm_cod, decodifica con mt417_adpcm_dec
%   y escribe datos/p10/<senal>_ima.wav (IMA, se oye en cualquier reproductor) y <senal>_ima_dec.wav (PCM).
% - V1: el decodificador reproduce exactamente la reconstruccion interna del codificador (no se desincronizan).
% - V2: el archivo se lee de vuelta con el lector generico (cabecera de 512 bytes, fact = muestras reales).
% - V3: los Adler-32 de los datos IMA y del PCM decodificado coinciden con los del codigo C
%       (componentes/mt417_codec, programa adpcm_pc), guardados en datos/p10_referencia_c.txt.
% - V4: la variante 'conjunta' de la ec. (11) (un solo redondeo, la de ffmpeg) difiere de la IMA en pocos LSB.
close all; clear;
[raiz, rutaDatos] = mt417_raiz();
rutaP10 = fullfile(rutaDatos, 'p10'); if exist(rutaP10, 'dir') ~= 7, mkdir(rutaP10); end
nombres = {'tono_1k', 'transitorios', 'musica_densa'};

%% Formato del bloque (10(c))
nBlockAlign = 256; cab = 4;
MB = 1 + 2*(nBlockAlign - cab);                % 1 muestra en la cabecera + 2 por cada byte restante
razon = MB * 2 / nBlockAlign;                  % frente a PCM de 16 bits
bpm = 8 * nBlockAlign / MB;                    % bits por muestra efectivos (con la cabecera)
fprintf('PROBLEMA 10(c): IMA ADPCM mono, nBlockAlign = %d bytes\n', nBlockAlign);
fprintf('  muestras por bloque = 1 + 2*(%d - %d) = %d\n', nBlockAlign, cab, MB);
fprintf('  razon de compresion exacta = %d*2/%d = %.4f : 1  (%.4f bits/muestra; la cabecera cuesta %.2f %%)\n', ...
        MB, nBlockAlign, razon, bpm, 100 * (bpm/4 - 1));
for fs = [16000 22050 44100]
    fprintf('  a %5d Hz: %.2f kbit/s (PCM 16 bits: %.1f kbit/s)\n', fs, fs * bpm / 1000, fs * 16 / 1000);
end

%% Codificar, decodificar y verificar
refC = mt417_leer_referencia_c(fullfile(rutaDatos, 'p10_referencia_c.txt'));
R = struct('nombre', {}, 'n', {}, 'bytes', {}, 'archivo', {}, 'snr', {}, 'adler_datos', {}, 'adler_pcm', {}, 'max_dif_conjunta', {});
fprintf('\n%-13s %8s %8s %9s %9s %10s %10s %s\n', 'senal', 'muestras', 'bloques', 'datos [B]', 'arch. [B]', 'SNR [dB]', 'Adler data', 'Adler PCM  | C');
for s = 1:numel(nombres)
    [x, fs] = audioread(fullfile(rutaDatos, [nombres{s} '.wav']), 'native'); x = double(x(:, 1));
    t0 = tic; [by, info] = mt417_adpcm_cod(x); tcod = toc(t0);
    t0 = tic; y = mt417_adpcm_dec(by, numel(x)); tdec = toc(t0);
    assert(isequal(y, info.xr), 'V1: el decodificador no reproduce la reconstruccion del codificador (%s)', nombres{s});
    arch = fullfile(rutaP10, [nombres{s} '_ima.wav']);
    mt417_wav_ima('escribir', arch, by, fs, numel(x));
    mt417_wav_ima('escribir_pcm', fullfile(rutaP10, [nombres{s} '_ima_dec.wav']), y, fs);
    [y2, fs2, I] = mt417_wav_ima('leer', arch);
    d = dir(arch);
    assert(isequal(y2, y) && fs2 == fs && I.offset_datos == 512 && I.muestras == numel(x) && d.bytes == 512 + numel(by), ...
           'V2: el archivo %s no se lee de vuelta igual', arch);
    v = mod(y, 65536); b2 = [mod(v, 256) floor(v / 256)].';
    aD = mt417_adler32(by); aP = mt417_adler32(b2(:));
    yc = mt417_adpcm_dec(by, numel(x), 'conjunta');
    e = x - y;
    R(s) = struct('nombre', nombres{s}, 'n', numel(x), 'bytes', numel(by), 'archivo', d.bytes, ...
                  'snr', 10*log10(sum(x.^2) / sum(e.^2)), 'adler_datos', aD, 'adler_pcm', aP, 'max_dif_conjunta', max(abs(yc - y)));
    cmpC = '(sin referencia C)';
    if isfield(refC, nombres{s})
        rc = refC.(nombres{s});
        assert(strcmpi(rc.datos, aD) && strcmpi(rc.pcm, aP), 'V3: %s no coincide con el C (C: %s %s)', nombres{s}, rc.datos, rc.pcm);
        cmpC = 'igual al C';
    end
    fprintf('%-13s %8d %8d %9d %9d %10.2f %10s %10s | %s  (cod %.1f s, dec %.1f s)\n', nombres{s}, numel(x), info.nbloques, ...
            numel(by), d.bytes, R(s).snr, aD, aP, cmpC, tcod, tdec);
    if s == 2, xT = x; yT = y; iT = info; end
end
fprintf('V1  decodificador == reconstruccion del codificador en las 3 senales: OK\n');
fprintf('V2  archivos con cabecera de 512 bytes leidos de vuelta: OK (datos/p10/*_ima.wav)\n');
if isempty(fieldnames(refC)), fprintf('V3  sin datos/p10_referencia_c.txt: no se comparo con el C\n');
else, fprintf('V3  Adler-32 iguales a los del programa en C: el C y MATLAB dan los mismos bytes\n'); end
fprintf('V4  variante conjunta (ffmpeg) frente a IMA: max |diferencia| = %s LSB (se reinicia en cada bloque)\n', mat2str([R.max_dif_conjunta]));
assert(all([R.max_dif_conjunta] < 200), 'V4: la variante conjunta deberia diferir poco');

%% Figura: transitorio de castanuelas, original, decodificada, error y paso
fig = figure('Name', 'P10c ADPCM', 'Position', [60 60 1100 650]);
[~, k] = max(abs(diff(xT))); r = max(1, k - 600) : min(numel(xT), k + 1400); t = (r - 1) / fs * 1000;
subplot(3,1,1); plot(t, xT(r), 'b', t, yT(r), 'r--'); grid on; xlim(t([1 end]));
ylabel('Amplitud [LSB]'); legend('Original', 'IMA ADPCM decodificada', 'Location', 'northeast');
title('P10(c): ataque de castanuelas codificado con IMA ADPCM (4 bits/muestra)');
subplot(3,1,2); plot(t, xT(r) - yT(r), 'k'); grid on; xlim(t([1 end])); ylabel('Error [LSB]');
title('Error x - x_r: crece en el ataque (el paso todavia es chico) y luego sigue a la envolvente');
subplot(3,1,3); semilogy(t, iT.paso(r), 'm', 'LineWidth', 1.2); grid on; xlim(t([1 end]));
xlabel('Tiempo [ms]'); ylabel('Paso \Delta [LSB]'); legend('\Delta[n] de la tabla de pasos', 'Location', 'northeast');
title('Paso adaptativo: sube hasta x2.14 por muestra (codigo 7) y baja x0.91 (codigos 0-3)');
saveas(fig, fullfile(rutaDatos, 'p10c_adpcm_transitorio.png'));
save(fullfile(rutaDatos, 'p10c_resultados.mat'), 'R', 'MB', 'razon', 'bpm', 'nBlockAlign');
fprintf('Guardado: datos/p10c_adpcm_transitorio.png, p10c_resultados.mat y datos/p10/\n');

%% Para sustentar
% - Bloque de 256 bytes: 4 de cabecera (x[0] exacta, indice, 0) y 252 de datos = 504 codigos de 4 bits, mas la
%   muestra de la cabecera: 505 muestras. Razon 1010/256 = 3.945:1; la cabecera cuesta 1.4 % sobre 4 bits/muestra.
% - La cabecera de cada bloque limita la propagacion de errores: un bit errado o una diferencia de redondeo entre
%   codificador y decodificador solo afecta hasta el final del bloque (11.5 ms a 44.1 kHz), porque x[0] e i se
%   reinician. Por eso la variante 'conjunta' (ffmpeg) difiere solo en decenas de LSB y no diverge.
% - El codificador decodifica lo que acaba de codificar (bucle de realimentacion): predice con x_r[n-1], la MISMA
%   muestra que tendra el decodificador, no con x[n-1]. Si predijera con la original, el error se acumularia.
% - Codificar es buscar 3 bits por aproximaciones sucesivas de |e|/Delta con umbrales Delta, Delta/2, Delta/4: es
%   una conversion A/D de 3 bits "por software", sin multiplicaciones ni divisiones (solo desplazamientos).
