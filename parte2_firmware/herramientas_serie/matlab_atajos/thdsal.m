function thdsal(nivel)
%THDSAL P11(e) diagnostico: captura la SALIDA digital (lo que va al MAX98357A) con un tono de 1 kHz y
%   el MICROFONO al mismo tiempo, y calcula el THD de cada una en MATLAB. Guarda datos\P11\p11e_thd_salida_vs_mic.txt/.png
if nargin < 1, nivel = -20; end
addpath('C:\MT417\MT417_Laboratorio_3\parte2_firmware\matlab');
s = serialport("COM8", 921600, "Timeout", 10); configureTerminator(s, "LF"); c = onCleanup(@() delete(s));
pause(2.5); flush(s);
writeline(s, "eq off"); writeline(s, "filtro ninguno"); writeline(s, sprintf("tono 1000 %g", nivel)); pause(1); flush(s);
writeline(s, "captura 2 salida"); [xs, is] = p7_recibir_captura(@() readline(s), @(n) read(s, n, "uint8"));
flush(s); writeline(s, "captura 2 hpf"); [xm, im] = p7_recibir_captura(@() readline(s), @(n) read(s, n, "uint8"));
writeline(s, "silencio");
out = 'C:\MT417\MT417_Laboratorio_3\datos\P11\p11e_thd_salida_vs_mic';
fid = fopen([out '.txt'], 'w');
fprintf(fid, 'P11(e) diagnostico: tono 1 kHz a %g dBFS. THD calculado en MATLAB (Hann, N = %d) | 29/11/2026\r\n', nivel, is.bloque);
fig = figure('Position', [60 60 1000 600]);
nombres = {'Salida digital (al MAX98357A)', 'Microfono a 10 cm (tras el HPF)'}; X = {xs, xm}; I = {is, im};
for k = 1:2
    x = X{k}(:, 1) - mean(X{k}(:, 1)); N = numel(x); fs = I{k}.fs;
    w = 0.5 - 0.5*cos(2*pi*(0:N-1)'/N); P = abs(fft(x .* w)).^2; P = P(1:N/2+1);
    f = (0:N/2)' * fs / N; b = @(fc) find(abs(f - fc) <= 3*fs/N);
    [~, i1] = max(P(b(1000))); bb = b(1000); f1 = f(bb(i1));
    P1 = sum(P(b(f1))); Ph = zeros(1, 9);
    for h = 2:10, if h*f1 < fs/2, Ph(h-1) = sum(P(b(h*f1))); end, end
    Ptot = sum(P(f > 20 & f < 20000));
    thd = sqrt(sum(Ph) / P1); thdn = sqrt((Ptot - P1) / P1);
    lin = sprintf('%s: fundamental %.1f dBFS | H2..H10 [dBc] %s | THD %.3f %% (%.1f dB) | THD+N %.3f %% (%.1f dB)', nombres{k}, ...
        10*log10(P1/sum(w)^2*4), sprintf('%.1f ', 10*log10(Ph/P1 + 1e-20)), 100*thd, 20*log10(thd), 100*thdn, 20*log10(thdn));
    fprintf('%s\n', lin); fprintf(fid, '%s\r\n', lin);
    subplot(2, 1, k); semilogx(f(2:end), 10*log10(P(2:end)/sum(w)^2*4 + 1e-20)); grid on; xlim([20 22050]);
    ylabel('dBFS'); title(sprintf('%s: THD = %.2f %%', nombres{k}, 100*thd));
end
xlabel('Frecuencia [Hz]'); fclose(fid);
exportgraphics(fig, [out '.png'], 'Resolution', 150);
end
