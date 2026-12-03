%% MT417 - LABORATORIO 3-4 - P8(e) y P9(d): pruebas del firmware "sistema" desde MATLAB
% Compatible con MATLAB R2021a o superior (serialport). Sin toolboxes.
% Requiere el firmware parte2_firmware/sistema grabado en el ESP32 y el MONITOR SERIE CERRADO.
%   1) "bench": ciclos por muestra de dsps_fir_f32_ae32 / _ansi, dsps_biquad_f32_ae32 / _ansi,
%      un biquad en C propio y el EQ completo -> datos/p8e_bench.txt   (P8(e))
%   2) "prueba fir" y "prueba biquad": ruido blanco digital -> filtro del P8(d) en el ESP32 -> PC.
%      Se estima H(f) = Sxy/Sxx y se compara con el diseno de MATLAB (fs_diseno = 16 kHz)  (P8(e))
%   3) "prueba eq" con tres configuraciones (refuerzo de graves, recorte de medios, realce de
%      agudos): H(f) medida en el ESP32 contra la teorica de mt417_ecualizador  (P9(d))
% Salidas en datos/: p8e_bench.txt, p8e_p9d_resultados.mat, p8e_prueba_filtros.png, p9d_eq_medido.png
close all; clear;

%% Parametros
puerto   = "COM8";
baudios  = 921600;
nbloques = 16;                         % 16 x 8192 muestras por prueba (~9 s de transferencia)
configs  = [9 0 0; 0 -9 0; 0 0 9];     % ganancias [graves medios agudos] en dB
nfft     = 4096;

%% Rutas y puerto
aqui = fileparts(mfilename('fullpath')); if isempty(aqui), aqui = pwd; end
addpath(aqui);
[~, rutaDatos] = mt417_raiz();
s = serialport(puerto, baudios, "Timeout", 20);
configureTerminator(s, "LF");
limpiar = onCleanup(@() delete(s));
pause(2.5); flush(s);
writeline(s, "estado");
t0 = tic; resp = "";
while toc(t0) < 5
    if s.NumBytesAvailable > 0
        l = strtrim(readline(s));
        if contains(l, "fs =") && contains(l, "filtro"), resp = l; break; end
    else
        pause(0.05);
    end
end
if resp == "", error(['El ESP32 no respondio como firmware "sistema". Revisar que este grabado, ' ...
                      'el puerto (%s) y que el monitor serie este cerrado.'], puerto); end
fprintf('ESP32: %s\n', resp);
leerLinea = @() readline(s);
leerBytes = @(n) read(s, n, "uint8");

%% 1) Bench: ciclos por muestra (P8(e))
flush(s); writeline(s, "bench");
texto = strings(0); t0 = tic;
while toc(t0) < 60
    l = strtrim(readline(s));
    if strlength(l) == 0, continue, end
    texto(end+1) = l; %#ok<SAGROW>
    if l == "#FIN_BENCH", break, end
end
fprintf('%s\n', texto(startsWith(texto, "bench:") | startsWith(texto, "#BENCH")));
fid = fopen(fullfile(rutaDatos, 'p8e_bench.txt'), 'w');
fprintf(fid, '%s\r\n', texto); fclose(fid);

%% 2) Filtros del P8(d) en el ESP32
S = load(fullfile(rutaDatos, 'p8d_fir_biquad.mat'));       % h, bI, aI, fs (16 kHz) de p8d_fir_vs_biquad
R = struct();
fig1 = figure('Name', 'P8e filtros en el ESP32', 'Position', [40 40 1000 520]);
col = {'b', 'r'};
tipos = {'fir', 'biquad'};
for i = 1:2
    flush(s); writeline(s, sprintf("prueba %s %d", tipos{i}, nbloques));
    [x, y, info] = p8e_recibir_prueba(leerLinea, leerBytes);
    [He, f] = mt417_estimar_H(x(:), y(:), info.fs_diseno, nfft);
    if i == 1, Ht = mt417_resp(S.h.', 1, f, info.fs_diseno).'; else, Ht = mt417_resp(S.bI, S.aI, f, info.fs_diseno).'; end
    banda = 20*log10(abs(Ht)) > -50 & f > 0;           % donde la comparacion tiene sentido
    err = max(abs(20*log10(abs(He(banda))) - 20*log10(abs(Ht(banda)))));
    fprintf('P8(e) %-6s: error max |H| medido vs diseno (donde |H| > -50 dB) = %.3f dB\n', tipos{i}, err);
    R.(tipos{i}) = struct('f', f, 'H', He, 'Ht', Ht, 'err_dB', err, 'info', info);
    plot(f/1000, 20*log10(abs(He)), [col{i} '.'], f/1000, 20*log10(abs(Ht)), [col{i} '-']); hold on;
end
grid on; ylim([-90 5]); xlabel('Frecuencia [kHz]'); ylabel('|H| [dB]');
title('P8(e): filtros del P8(d) ejecutados con esp-dsp en el ESP32 (puntos) y diseno de MATLAB (linea)');
legend('FIR medido', 'FIR diseno', 'Biquad medido', 'Biquad diseno', 'Location', 'southwest');
saveas(fig1, fullfile(rutaDatos, 'p8e_prueba_filtros.png'));

%% 3) Ecualizador (P9(d))
fig2 = figure('Name', 'P9d EQ en el ESP32', 'Position', [60 60 1000 520]);
colr = [0.85 0.33 0.1; 0.2 0.6 0.2; 0.1 0.45 0.8];
R.eq = struct('g', {}, 'f', {}, 'H', {}, 'Ht', {}, 'err_dB', {});
for c = 1:size(configs, 1)
    g = configs(c, :);
    flush(s); writeline(s, sprintf("eq %g %g %g", g));
    pause(0.3);
    flush(s); writeline(s, sprintf("prueba eq %d", nbloques));
    [x, y, info] = p8e_recibir_prueba(leerLinea, leerBytes);
    fsx = info.fs_diseno;
    [He, f] = mt417_estimar_H(x(:), y(:), fsx, nfft);
    Ht = mt417_resp(mt417_ecualizador(info.g, fsx), [], f, fsx).';
    b = f >= 20 & f <= 20000;
    err = max(abs(20*log10(abs(He(b))) - 20*log10(abs(Ht(b)))));
    fprintf('P9(d) EQ [%+g %+g %+g] dB: error max 20 Hz-20 kHz = %.3f dB\n', info.g, err);
    R.eq(c) = struct('g', info.g, 'f', f, 'H', He, 'Ht', Ht, 'err_dB', err);
    semilogx(f(2:end), 20*log10(abs(He(2:end))), '.', 'Color', colr(c,:), 'MarkerSize', 4); hold on;
    semilogx(f(2:end), 20*log10(abs(Ht(2:end))), '-', 'Color', colr(c,:)*0.6, 'LineWidth', 1.5);
end
writeline(s, "eq 0 0 0"); pause(0.2); writeline(s, "eq off");
grid on; xlim([20 20000]); ylim([-12 12]); xlabel('Frecuencia [Hz]'); ylabel('|H| [dB]');
title('P9(d): ecualizador en el ESP32, H = S_{xy}/S_{xx} (puntos) y teorica (linea)');
legend('Graves medido', 'Graves teorico', 'Medios medido', 'Medios teorico', 'Agudos medido', 'Agudos teorico', 'Location', 'southwest');
saveas(fig2, fullfile(rutaDatos, 'p9d_eq_medido.png'));

save(fullfile(rutaDatos, 'p8e_p9d_resultados.mat'), 'R', 'texto', 'configs');
clear limpiar
fprintf('Guardado en datos/: p8e_bench.txt, p8e_p9d_resultados.mat, p8e_prueba_filtros.png, p9d_eq_medido.png\n');
