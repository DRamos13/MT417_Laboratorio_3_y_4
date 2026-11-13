%% MT417 - LABORATORIO 3-4 - PROBLEMA 5(b) y 5(c): decodificador y comparacion con la reconstruccion local
% Autor: Daniel Ramos
% Compatible con MATLAB R2021a o superior y con Octave. No usa toolboxes.
% Requiere los archivos de p5a_formato_flujo.m (datos/resultados/P5_flujo/mp3/).
%
% Por que se hace: el decodificador solo ve el ARCHIVO. Si lee bit a bit lo mismo que se escribio, su
% salida debe ser identica a la reconstruccion local del codificador (recuantificar sus propios ix).
% mt417_decodificar_mp3 sigue el orden de 5(b):
%   sincronia y verificacion (cabecera y CRC) -> side info -> factores de escala -> Huffman ->
%   recuantificacion ec. (10) -> reordenamiento de cortos (3 m + l) -> alias (mt417_antialias inversa)
%   -> IMDCT con solape y suma + inversion de frecuencia (mt417_imdct_hibrida) -> sintesis polifasica.
%
% Pruebas:
%   V1  Todos los archivos se decodifican sin tramas ni granulos con error; CRC correcto
%   V2  5(c) Salida del decodificador = reconstruccion local del codificador (diferencia maxima)
%   V3  SNR de la salida frente a la senal original (retardo 1057 muestras)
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
assert(exist(fullfile(rutaRes, 'p5a_resultados.mat'), 'file') == 2, 'Ejecutar antes p5a_formato_flujo.m');
V = load(fullfile(raiz, 'datos', 'resultados', 'P1_banco_polifasico', 'mpeg_C512_validacion.mat'), 'D');
D = V.D(:);
[H, B] = mt417_p4_tablas(rutaRef);
A = load(fullfile(rutaRes, 'p5a_resultados.mat'));  res = A.res;
retardo = 1057;
fprintf('===== MT417 - PROBLEMA 5(b)-(c): DECODIFICADOR =====\n\n');
fprintf('    %-26s %7s %8s %6s %14s %10s %9s\n', 'archivo', 'tramas', 'errores', 'CRC', 'max|dec-local|', 'SNR [dB]', 'tiempo [s]');
tab = zeros(numel(res), 4);
for k = 1:numel(res)
    r = res(k);
    f = fopen(fullfile(rutaMp3, r.nombre), 'r'); bytes = fread(f, Inf, 'uint8=>uint8'); fclose(f);
    t0 = tic;
    [pcm, info] = mt417_decodificar_mp3(bytes, H, B, D);
    tDec = toc(t0);
    L = load(fullfile(rutaRes, strrep(r.nombre, '.mp3', '_local.mat')), 'yLocal');
    n = min(numel(pcm), numel(L.yLocal));
    dif = max(abs(pcm(1:n) - L.yLocal(1:n)));
    x = audioread(fullfile(rutaAudio, [r.senal '.wav']));
    m = (2000 : numel(x) - 2000).';
    e = pcm(retardo + m) - x(m);
    snr = 10*log10(sum(x(m).^2) / sum(e.^2));
    tab(k, :) = [info.errores, all(info.crcOk), dif, snr];
    fprintf('    %-26s %7d %8d %6s %14.2e %10.2f %9.1f\n', r.nombre, info.frames, info.errores, ...
        mat2str(all(info.crcOk)), dif, snr, tDec);
    if k == 1
        % figura: original y decodificada (fragmento)
        fig = figure('Name', 'P5b decodificador', 'Position', [60 60 1000 420]);
        ii = (1:min(numel(x), 4*44100)).';
        plot(ii/44100, x(ii), 'k'); hold on; plot(ii/44100, pcm(retardo + ii), 'r'); grid on;
        xlabel('Tiempo [s]'); ylabel('Amplitud'); title(sprintf('%s: original y salida del decodificador (retardo de %d muestras compensado)', ...
            strrep(r.nombre, '_', '\_'), retardo));
        legend({'original', 'decodificada'}, 'Location', 'southoutside');
        saveas(fig, fullfile(rutaRes, 'p5b_decodificada.png'));
        audiowrite(fullfile(rutaRes, strrep(r.nombre, '.mp3', '_dec.wav')), max(-1, min(1, pcm(retardo+1:end))), 44100);
    end
end
assert(all(tab(:,1) == 0) && all(tab(:,2) == 1), 'V1: hay errores al decodificar');
assert(all(tab(:,3) < 1e-9), 'V2: la salida del decodificador no coincide con la reconstruccion local');
fprintf('\nV1  %d archivos sin errores y con CRC correcto\n', numel(res));
fprintf('V2  Decodificador = reconstruccion local (diferencia maxima %.1e): el flujo se lee como se escribio\n', max(tab(:,3)));
fprintf('V3  SNR frente al original: ver tabla (64 kbit/s < 128 kbit/s)\n');
save(fullfile(rutaRes, 'p5b_resultados.mat'), 'tab', 'res');
fprintf('\nGuardado en datos/resultados/P5_flujo/: p5b_resultados.mat, p5b_decodificada.png  (%.0f s)\n', toc);
fprintf('P5(b) COMPLETADO\n');

%% Para sustentar
% - La side info dice cuantos bits ocupa cada granulo (part2_3_length) y con que tablas leerlo; los datos
%   principales empiezan main_data_begin bytes antes de la ranura de la trama.
% - Huffman: big_values pares con tres regiones (region0_count, region1_count), count1 cuadruplas con la
%   tabla A o B, el resto (rzero) son ceros. Valores >= 15 traen linbits y cada valor no nulo un bit de signo.
% - En bloques cortos el orden es por banda y ventana; se reordena a 3 m + l antes de la IMDCT.
% - La comparacion con la reconstruccion local valida el par escritor-lector bit a bit; la interoperabilidad
%   con otro decodificador se valida en p5c.
