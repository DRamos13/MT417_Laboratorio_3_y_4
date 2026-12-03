%% MT417 - LABORATORIO 3-4 - PROBLEMA 9(d), preparacion: estimador H(f) = Sxy/Sxx validado por simulacion
% Compatible con MATLAB R2021a o superior. Sin toolboxes.
% Antes de medir el ESP32 se valida el estimador con el EQ simulado: ruido blanco a traves de las tres
% configuraciones del enunciado (refuerzo de graves, recorte de medios, realce de agudos), mas ruido de
% medicion en la salida (-60 dB). La estimacion debe coincidir con la teorica dentro de 0.5 dB en 50 Hz-18 kHz.
% Cuando el firmware tenga el modo de medicion, este mismo script se usa con las capturas reales
% (x = ruido que el ESP32 inyecta, y = salida del EQ), sin cambiar el estimador.
close all; clear;
[raiz, rutaDatos] = mt417_raiz();
fs = 44100; nfft = 4096;
conf = {[9 0 0], 'Refuerzo de graves [+9 0 0]'; [0 -9 0], 'Recorte de medios [0 -9 0]'; [0 0 9], 'Realce de agudos [0 0 +9]'};
rng(11);
x = 0.25 * randn(5 * fs, 1);
fig = figure('Name', 'P9d', 'Position', [40 40 1000 520]);
col = [0.85 0.33 0.1; 0.2 0.6 0.2; 0.1 0.45 0.8];
fprintf('PROBLEMA 9(d): validacion del estimador Sxy/Sxx con el EQ simulado (5 s de ruido blanco, nfft = %d)\n', nfft);
for c = 1:3
    sos = mt417_ecualizador(conf{c, 1}, fs);
    y = x; for k = 1:3, y = filter(sos(k,1:3), sos(k,4:6), y); end
    y = y + 1e-3 * 0.25 * randn(size(y));             % ruido de medicion -60 dB respecto a la entrada
    [He, f, coh] = mt417_estimar_H(x, y, fs, nfft);
    Ht = mt417_resp(sos, [], f, fs).';
    b = f >= 50 & f <= 18000;
    err = max(abs(20*log10(abs(He(b))) - 20*log10(abs(Ht(b)))));
    fprintf('  %-30s error maximo 50 Hz-18 kHz = %.3f dB, coherencia minima = %.4f\n', conf{c, 2}, err, min(coh(b)));
    assert(err < 0.5, 'El estimador no reproduce la respuesta teorica');
    semilogx(f(2:end), 20*log10(abs(He(2:end))), '.', 'Color', col(c,:), 'MarkerSize', 4); hold on;
    semilogx(f(2:end), 20*log10(abs(Ht(2:end))), '-', 'Color', col(c,:)*0.6, 'LineWidth', 1.6);
end
grid on; xlim([20 20000]); ylim([-12 12]); xlabel('Frecuencia [Hz]'); ylabel('|H| [dB]');
title('Respuesta del EQ: estimada (puntos, S_{xy}/S_{xx}) y teorica (linea)');
legend('Graves estimada', 'Graves teorica', 'Medios estimada', 'Medios teorica', 'Agudos estimada', 'Agudos teorica', 'Location', 'southwest');
saveas(fig, fullfile(rutaDatos, 'p9d_validacion_estimador.png'));
fprintf('Guardado: datos/p9d_validacion_estimador.png\n');
