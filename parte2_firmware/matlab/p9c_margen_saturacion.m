%% MT417 - LABORATORIO 3-4 - PROBLEMA 9(c): margen ante saturacion con +12 dB en una banda
% Compatible con MATLAB R2021a o superior. Sin toolboxes.
% Configuraciones: [0 0 0], [+6 0 -6], [+12 0 0] y la peor global [+12 +12 +12].
% Senal de prueba: datos/musica_densa.wav de la Parte I si existe (normalizada a pico -0.1 dBFS);
% si no, una senal sintetica con mucha energia en graves (bajo + bombo + ruido rosa) a pico -0.1 dBFS.
% EQ en la configuracion mas exigente para graves: [+12 0 0] y la peor global [+12 +12 +12].
% Estrategias comparadas (salida en float, se cuenta lo que pasaria al convertir a 16 bits):
%   A) Sin margen: se recorta lo que exceda 1.0
%   B) Preatenuacion fija de -12 dB (el peor caso del rango): nunca satura, pero todo suena 12 dB mas bajo
%   C) Ganancia compensada: g_c = -max_f |H(f)| en dB, recalculada cada vez que cambian los coeficientes
%   D) Limitador de picos (umbral -1 dBFS, ataque instantaneo, liberacion 50 ms) sin preatenuacion
%   E) C + D: compensacion y limitador de seguridad (propuesta)
close all; clear;
[raiz, rutaDatos] = mt417_raiz();
fs = 44100;
archivo = fullfile(rutaDatos, 'musica_densa.wav');
if exist(archivo, 'file') == 2
    [x, fsx] = audioread(archivo); x = x(:, 1);
    if fsx ~= fs, error('musica_densa.wav deberia estar a 44.1 kHz'); end
    x = x(1:min(end, 8*fs)); fuente = 'musica_densa.wav (Parte I)';
else
    rng(3); t = (0:round(6*fs)-1).' / fs;
    rosa = filter([0.049922035 -0.095993537 0.050612699 -0.004408786], [1 -2.494956002 2.017265875 -0.522189400], randn(size(t)));
    bombo = zeros(size(t)); for k0 = 1:round(fs/2):numel(t)-4000, n = (0:3999).'; bombo(k0+n) = bombo(k0+n) + sin(2*pi*60*n/fs) .* exp(-n/800); end
    x = 0.5*sin(2*pi*55*t) + 0.8*bombo + 0.3*rosa/std(rosa);
    fuente = 'sintetica (bajo 55 Hz + bombo + ruido rosa)';
end
x = 0.989 * x / max(abs(x));                         % pico -0.1 dBFS
fprintf('PROBLEMA 9(c): margen ante saturacion. Senal: %s, %.1f s, RMS %.1f dBFS\n\n', fuente, numel(x)/fs, 20*log10(sqrt(mean(x.^2))));

configs = [0 0 0; 6 0 -6; 12 0 0; 12 12 12];
thr = 10^(-1/20); rel = exp(-1 / (0.050 * fs));
fd = logspace(log10(10), log10(fs/2*0.999), 4000);
fprintf('%-14s %-34s %12s %12s %12s\n', 'EQ [dB]', 'Estrategia', 'Recortes %', 'Pico [dBFS]', 'RMS [dBFS]');
res = {};
for c = 1:size(configs, 1)
    sos = mt417_ecualizador(configs(c, :), fs);
    y = x; for k = 1:3, y = filter(sos(k,1:3), sos(k,4:6), y); end
    gmax = max(20*log10(abs(mt417_resp(sos, [], fd, fs))));
    gc = 10^(-max(gmax, 0)/20);
    est = {
      'A) sin margen',                     y
      'B) preatenuacion fija -12 dB',      y * 10^(-12/20)
      sprintf('C) compensada -%.1f dB', max(gmax,0)), y * gc
      'D) limitador -1 dBFS',              mt417_limitador(y, thr, rel)
      'E) compensada + limitador',         mt417_limitador(y * gc, thr, rel)
    };
    for e = 1:size(est, 1)
        z = est{e, 2};
        pr = 100 * mean(abs(z) > 1);
        fprintf('[%+3d %+3d %+3d]  %-34s %12.3f %12.2f %12.2f\n', configs(c,:), est{e,1}, pr, 20*log10(max(abs(z))), 20*log10(sqrt(mean(min(max(z,-1),1).^2))));
        res(end+1, :) = {configs(c,:), est{e,1}, pr, 20*log10(max(abs(z)))}; %#ok<SAGROW>
    end
    fprintf('\n');
end
fprintf('Lectura: A recorta; B nunca recorta pero baja 12 dB aunque el EQ este plano; C se adapta a la\n');
fprintf('configuracion (0 dB de atenuacion con el EQ plano o con cortes); D no recorta pero comprime;\n');
fprintf('E deja al limitador solo como seguridad (|H| maxima no acota el pico de salida: la fase puede\n');
fprintf('sumar componentes en el tiempo y superar el pico de entrada). En el ESP32: g_c se calcula junto con los coeficientes\n');
fprintf('(en el banco inactivo) y se aplica como una multiplicacion por muestra.\n');
sinRecorte = ~strncmp(res(:, 2), 'A)', 2) & ~strncmp(res(:, 2), 'C)', 2);
assert(all(cell2mat(res(sinRecorte, 3)) == 0), 'B, D y E no deberian recortar');
save(fullfile(rutaDatos, 'p9c_margen.mat'), 'res', 'fuente');
fprintf('\nGuardado: datos/p9c_margen.mat\n');
