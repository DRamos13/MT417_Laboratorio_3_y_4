function thdlap(nivel)
%THDLAP P11(e) prueba cruzada: el ESP32 emite el tono de 1 kHz por el MAX98357A y se graba con el
%   MICROFONO DE LA LAPTOP (no con el INMP441). Si la laptop tambien ve los armonicos, vienen del
%   parlante/amplificador; si no, vienen de la cadena del INMP441. Guarda datos\P11\p11e_thd_mic_laptop_<nivel>.txt/.png
if nargin < 1, nivel = -20; end
s = serialport("COM8", 921600, "Timeout", 10); configureTerminator(s, "LF"); c = onCleanup(@() delete(s));
pause(2.5); flush(s);
writeline(s, "eq off"); writeline(s, "filtro ninguno"); writeline(s, "silencio"); pause(0.5);
fs = 44100; r = audiorecorder(fs, 16, 1);
recordblocking(r, 2); x0 = getaudiodata(r);                 % ruido de fondo sin tono
writeline(s, sprintf("tono 1000 %g", nivel)); pause(1);
recordblocking(r, 3); x = getaudiodata(r);
writeline(s, "silencio");
out = sprintf('C:\\MT417\\MT417_Laboratorio_3\\datos\\P11\\p11e_thd_mic_laptop_%gdBFS', nivel);
fid = fopen([out '.txt'], 'w');
fprintf(fid, 'P11(e) prueba cruzada: tono 1 kHz a %g dBFS por el MAX98357A grabado con el microfono de la LAPTOP | 29/11/2026\r\n', nivel);
fig = figure('Position', [60 60 1000 600]); X = {x0, x}; nom = {'Sin tono (fondo)', sprintf('Tono 1 kHz a %g dBFS', nivel)};
for k = 1:2
    v = X{k}; v = v(end-16383:end) - mean(v(end-16383:end)); N = numel(v);
    w = 0.5 - 0.5*cos(2*pi*(0:N-1)'/N); P = abs(fft(v .* w)).^2; P = P(1:N/2+1); f = (0:N/2)'*fs/N;
    b = @(fc) find(abs(f - fc) <= 3*fs/N); bb = b(1000); [~, i1] = max(P(bb)); f1 = f(bb(i1));
    P1 = sum(P(b(f1))); Ph = zeros(1, 9);
    for h = 2:10, Ph(h-1) = sum(P(b(h*f1))); end
    thd = sqrt(sum(Ph)/P1);
    lin = sprintf('%s: fundamental %.1f dBFS | H2..H10 [dBc] %s| THD %.2f %% (%.1f dB)', nom{k}, 10*log10(P1/sum(w)^2*4), ...
        sprintf('%.1f ', 10*log10(Ph/P1 + 1e-20)), 100*thd, 20*log10(thd));
    fprintf('%s\n', lin); fprintf(fid, '%s\r\n', lin);
    subplot(2,1,k); semilogx(f(2:end), 10*log10(P(2:end)/sum(w)^2*4 + 1e-20)); grid on; xlim([50 20000]);
    ylabel('dBFS'); title(sprintf('Microfono de la laptop - %s', nom{k}));
end
xlabel('Frecuencia [Hz]'); fclose(fid); exportgraphics(fig, [out '.png'], 'Resolution', 150);
end
