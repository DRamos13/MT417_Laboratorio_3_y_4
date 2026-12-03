%% MT417 - LABORATORIO 3-4 - PROBLEMA 10(e): memoria para grabar 5 s en RAM (grabar -> ecualizar -> reproducir)
% Compatible con MATLAB R2021a o superior. Sin toolboxes.
% - Memoria de 5 s en int16, float32 e IMA ADPCM a 16, 22.05 y 44.1 kHz.
% - RAM disponible MEDIDA en el ESP32 del grupo: regiones del heap del log de arranque del P7
%   (datos/p7_log_arranque_8b36ec6.txt, lineas "heap_init"). La placa es un WROOM-32 SIN PSRAM.
% - Decision: que formato y que frecuencia caben, y en que region de la SRAM interna.
close all; clear;
[raiz, rutaDatos] = mt417_raiz();
T = 5; fsv = [16000 22050 44100];

%% Regiones del heap al arrancar (medidas)
archLog = fullfile(rutaDatos, 'p7_log_arranque_8b36ec6.txt');
reg = struct('dir', {}, 'bytes', {}, 'tipo', {});
if exist(archLog, 'file') == 2
    lin = regexp(fileread(archLog), '[^\r\n]+', 'match');
    for i = 1:numel(lin)
        tk = regexp(lin{i}, 'heap_init: At ([0-9A-Fa-f]+) len ([0-9A-Fa-f]+) \((\d+) KiB\): (\S+)', 'tokens', 'once');
        if ~isempty(tk), reg(end+1) = struct('dir', tk{1}, 'bytes', hex2dec(tk{2}), 'tipo', tk{4}); end %#ok<SAGROW>
    end
end
if isempty(reg)
    warning('No se encontro el log de arranque: se usan las regiones tipicas de un ESP32 sin PSRAM con ESP-IDF 5.5');
    reg = struct('dir', {'3FFB4C28', '3FFE0440', '3FFE4350', '4008E6CC'}, 'bytes', {177112, 15072, 113840, 71988}, ...
                 'tipo', {'DRAM', 'D/IRAM', 'D/IRAM', 'IRAM'});
end
es8 = ~strcmp({reg.tipo}, 'IRAM');                   % IRAM solo admite accesos de 32 bits
tot8 = sum([reg(es8).bytes]); mayor = max([reg(es8).bytes]);
fprintf('PROBLEMA 10(e): grabar %d s en RAM. ESP32-WROOM-32 sin PSRAM.\n', T);
fprintf('  Heap al arrancar (log del P7, medido):\n');
for i = 1:numel(reg), fprintf('    %s  %7d B (%5.1f KiB)  %s\n', reg(i).dir, reg(i).bytes, reg(i).bytes/1024, reg(i).tipo); end
fprintf('  Total con acceso por byte: %d B (%.1f KiB); region contigua mas grande: %d B (%.1f KiB)\n', tot8, tot8/1024, mayor, mayor/1024);
fprintf('  (Antes de crear tareas, buffers DMA del I2S ni el buffer de captura: lo libre real es menor. Medirlo en la placa.)\n\n');

%% Memoria requerida
fmt = {'int16', 'float32', 'IMA ADPCM'};
Mreq = zeros(numel(fmt), numel(fsv));
for j = 1:numel(fsv)
    n = T * fsv(j);
    Mreq(:, j) = [2*n; 4*n; ceil(n / 505) * 256];
end
fprintf('  %-10s %-30s%-30s%-30s\n', 'formato', 'fs = 16 kHz', 'fs = 22.05 kHz', 'fs = 44.1 kHz');
for i = 1:numel(fmt)
    fprintf('  %-10s ', fmt{i});
    for j = 1:numel(fsv)
        if Mreq(i, j) <= mayor, v = 'cabe en 1 region'; elseif Mreq(i, j) <= tot8, v = 'solo partido'; else, v = 'NO cabe'; end
        fprintf('%-30s', sprintf('%7d B (%s)', Mreq(i, j), v));
    end
    fprintf('\n');
end
assert(Mreq(1, 3) > tot8, 'Se esperaba que 5 s a 44.1 kHz en int16 no quepan en la SRAM interna');
assert(Mreq(3, 3) <= mayor, 'Se esperaba que 5 s de ADPCM a 44.1 kHz quepan en la region DRAM mayor');
fprintf('\n  Conclusion: a 44.1 kHz, 5 s en int16 (%d B) superan TODA la SRAM con acceso por byte (%d B), y en float32\n', Mreq(1, 3), tot8);
fprintf('  el doble. Sin PSRAM, la grabacion de 5 s a 44.1 kHz se guarda en IMA ADPCM: %d B (%.1f %% de la region\n', Mreq(3, 3), 100*Mreq(3, 3)/mayor);
fprintf('  DRAM mayor), y se decodifica bloque a bloque al reproducir, aplicando el EQ en float sobre bloques de 256 muestras.\n');
fprintf('  Alternativa sin compresion: int16 a 16 kHz (%d B), que solo cabe si la region mayor sigue casi libre.\n', Mreq(1, 1));

%% Figura
fig = figure('Name', 'P10e memoria', 'Position', [60 60 900 450]);
hb = bar(Mreq.' / 1024); grid on; hold on;
set(gca, 'XTickLabel', {'16 kHz', '22.05 kHz', '44.1 kHz'});
plot([0.5 3.5], [mayor mayor] / 1024, 'k--', 'LineWidth', 1.3);
plot([0.5 3.5], [tot8 tot8] / 1024, 'r--', 'LineWidth', 1.3);
ylabel('Memoria para 5 s [KiB]'); xlabel('Frecuencia de muestreo');
legend([fmt, {sprintf('Region DRAM mayor (%.0f KiB)', mayor/1024), sprintf('SRAM total por byte (%.0f KiB)', tot8/1024)}], 'Location', 'northwest');
title('P10(e): grabacion de 5 s en RAM en un ESP32 sin PSRAM');
saveas(fig, fullfile(rutaDatos, 'p10e_memoria_grabacion.png'));
save(fullfile(rutaDatos, 'p10e_resultados.mat'), 'Mreq', 'fmt', 'fsv', 'reg', 'tot8', 'mayor');
fprintf('Guardado: datos/p10e_memoria_grabacion.png, p10e_resultados.mat\n');

%% Para sustentar
% - N = T*fs muestras: int16 = 2N bytes, float32 = 4N, IMA ADPCM = ceil(N/505)*256 (~N/2).
% - El ESP32 tiene 520 KB de SRAM, pero parte es cache, IRAM de codigo y datos estaticos; el heap libre al arrancar
%   esta repartido en regiones no contiguas (log del P7). Un malloc no puede pasar de la region libre mas grande.
% - La IRAM (70 KiB) solo admite accesos de 32 bits: serviria para float32 con MALLOC_CAP_32BIT, pero no alcanza.
% - Con PSRAM (modulo WROVER) 5 s en float32 a 44.1 kHz (882 kB) caben sin problema: es la razon del enunciado para
%   pedir justificar donde se aloja. En nuestra placa la respuesta de diseno es comprimir (ADPCM) o bajar fs.
% - El EQ se aplica al reproducir (sobre lo decodificado), asi se puede cambiar en tiempo real sin regrabar.
