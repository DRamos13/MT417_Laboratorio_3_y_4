%% MT417 - P10(f): calidad del LC3 ejecutado en el ESP32 sobre tu voz (GRAB0006.WAV)
% Compara LC3_0001/2/3.WAV (128/96/64 kbit/s, decodificados en el ESP32) con el original GRAB0006.WAV:
% alinea el retardo por correlacion, y calcula SNR global y SNR segmentada (tramas de 20 ms con voz,
% limitadas a [-10, 35] dB). Agrega IMA ADPCM (referencia bit a bit, mt417_adpcm_cod/dec) para comparar.
% Salidas: datos\P10\p10f_lc3_voz.txt y .png. Sin toolboxes.
close all; clear;
aqui = fileparts(mfilename('fullpath'));
sd = fullfile(aqui, '..', '..', 'datos', 'P10', 'microsd');
dest = fullfile(aqui, '..', '..', 'datos', 'P10');
diario = fullfile(dest, 'p10f_lc3_voz.txt'); if exist(diario, 'file'), delete(diario); end; diary(diario);
[x, fs] = audioread(fullfile(sd, 'GRAB0006.WAV'), 'native'); x = double(x(:));
arch = {'LC3_0001.WAV', 'LC3_0002.WAV', 'LC3_0003.WAV'}; tasas = [128 96 64];
L = round(0.02*fs); umbral = 10^(-50/20) * 32768;
fprintf('P10(f) LC3 en el ESP32 sobre GRAB0006 (voz propia, %d muestras, %d Hz)\n\n', numel(x), fs);
fprintf('%-14s %8s %9s %10s %12s\n', 'Codec', 'kbit/s', 'Retardo', 'SNR [dB]', 'SNRseg [dB]');
R = zeros(4, 3);
fig = figure('Position', [60 60 1000 650]);
for k = 1:4
    if k <= 3
        [y, fy] = audioread(fullfile(sd, arch{k}), 'native'); y = double(y(:)); assert(fy == fs);
        nombre = sprintf('LC3 %d', tasas(k)); kb = tasas(k);
    else
        [by, ~] = mt417_adpcm_cod(x); y = mt417_adpcm_dec(by, numel(x)); y = y(:);
        nombre = 'IMA ADPCM'; kb = fs*256*8/505/1000;
    end
    n = min(numel(x), numel(y)); best = 0; mejor = -Inf;
    for d = 0:600                                   % el LC3 retrasa la salida
        c = sum(x(1:n-d) .* y(1+d:n)); if c > mejor, mejor = c; best = d; end
    end
    xa = x(1:n-best); ya = y(1+best:n); e = xa - ya;
    snr = 10*log10(sum(xa.^2) / sum(e.^2));
    s = [];
    for t = 1:floor(numel(xa)/L)
        i = (t-1)*L + (1:L);
        if sqrt(mean(xa(i).^2)) > umbral, s(end+1) = min(max(10*log10(sum(xa(i).^2)/max(sum(e(i).^2), eps)), -10), 35); end %#ok<SAGROW>
    end
    R(k, :) = [kb, snr, mean(s)];
    fprintf('%-14s %8.1f %6d mu %10.2f %12.2f\n', nombre, kb, best, snr, mean(s));
    subplot(4, 1, k); plot((0:numel(e)-1)/fs, e/32768); grid on; ylim([-0.05 0.05]);
    title(sprintf('%s: error (SNR %.1f dB, SNRseg %.1f dB)', nombre, snr, mean(s))); ylabel('FS');
end
xlabel('Tiempo [s]');
exportgraphics(fig, fullfile(dest, 'p10f_lc3_voz.png'), 'Resolution', 150);
fprintf(['\nNota: la SNR mide la fidelidad de forma de onda. LC3 es perceptual (MDCT + modelado del ruido), ' ...
         'por eso puede tener menor SNR que ADPCM y aun asi sonar igual o mejor. La NMR necesita el modelo ' ...
         'psicoacustico de la Parte I.\n']);
diary off;
