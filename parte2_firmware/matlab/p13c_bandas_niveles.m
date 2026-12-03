%% MT417 - LABORATORIO 3-4 - PROBLEMA 13(c): banda de cada nivel y energia por nivel
% Compatible con MATLAB R2021a o superior. Sin toolboxes.
% - Banda nominal de cada nivel de detalle d_j = [fs/2^(j+1), fs/2^j] y de la aproximacion a_J = [0, fs/2^(J+1)],
%   para fs = 16 kHz (la del enunciado) y 44.1 kHz (la de nuestro sistema), y relacion con las bandas del EQ (P9).
% - Respuesta en frecuencia EQUIVALENTE de cada nivel (cascada de h y g iterados) a fs = 16 kHz: cuanto se solapan.
% - Energia por nivel en el tiempo para musica_densa (tramas de 1024, db2, J = 5): lo que el ESP32 mostrara en vivo.
close all; clear;
[raiz, rutaDatos] = mt417_raiz();
J = 5; N = 1024;
eq = [200 1000 8000];                         % f0 del EQ del P9: low-shelf, peaking, high-shelf

%% Bandas nominales
for fs = [16000 44100]
    fprintf('PROBLEMA 13(c): bandas de la DWT con J = %d a fs = %g Hz\n', J, fs);
    fprintf('  %-6s %16s %10s %18s\n', 'nivel', 'banda [Hz]', 'muestras', 'banda(s) del EQ');
    for j = 1:J
        f1 = fs / 2^(j+1); f2 = fs / 2^j;
        k = eq(eq >= f1 & eq <= f2); se = '-'; if ~isempty(k), se = sprintf('%g Hz ', k); end
        fprintf('  d%-5d %7.0f - %6.0f %10d %18s\n', j, f1, f2, N / 2^j, strtrim(se));
    end
    k = eq(eq <= fs / 2^(J+1)); se = '-'; if ~isempty(k), se = sprintf('%g Hz ', k); end
    fprintf('  a%-5d %7.0f - %6.0f %10d %18s\n\n', J, 0, fs / 2^(J+1), N / 2^J, strtrim(se));
end
fprintf('  A 16 kHz: el low-shelf de 200 Hz cae en a5 (0-250 Hz), el peaking de 1 kHz justo en el borde d4/d3 y el\n');
fprintf('  high-shelf de 8 kHz en el limite superior de d1 (Nyquist, el mismo problema del 9(b)).\n');
fprintf('  Bandas de octava (ancho relativo constante) frente a las del EQ, que tienen Q fijo: tambien son de ancho\n');
fprintf('  relativo constante, pero centradas donde las pone el usuario, no en potencias de 2 de fs.\n\n');

%% Respuesta equivalente de cada nivel a 16 kHz (impulso por la inversa: columnas de W')
fs = 16000; Nf = 4096; f = (0:Nf/2) * fs / Nf;
fig1 = figure('Name', 'P13c bandas', 'Position', [60 60 1150 450]);
for t = 1:2
    tipo = {'haar', 'db2'}; subplot(1, 2, t); hold on; grid on;
    for nivel = 0:J
        c = zeros(Nf, 1); base = Nf / 2^J;
        if nivel == 0, k = base/2; else, k = Nf / 2^nivel + Nf / 2^(nivel+1); end   % un coeficiente del centro
        c(k + 1) = 1;
        y = mt417_idwt(c, J, tipo{t});
        Y = abs(fft(y)); Y = Y(1:Nf/2+1);
        plot(f(2:end), 20*log10(max(Y(2:end) / max(Y), 1e-4)), 'LineWidth', 1.2);   % sin f = 0 (eje logaritmico)
    end
    for e = eq, plot([e e], [-60 5], 'k:'); end
    set(gca, 'XScale', 'log'); xlim([20 8000]); ylim([-50 3]);
    xlabel('Frecuencia [Hz]'); ylabel('|respuesta| normalizada [dB]');
    legend({'a5', 'd1', 'd2', 'd3', 'd4', 'd5', 'EQ 200 Hz / 1 kHz / 8 kHz'}, 'Location', 'southwest');
    title(sprintf('%s a fs = 16 kHz: bandas de octava (filtros cortos: mucho solapamiento)', tipo{t}));
end
saveas(fig1, fullfile(rutaDatos, 'p13c_bandas_niveles.png'));

%% Energia por nivel en el tiempo (musica_densa, 44.1 kHz, db2)
[x, fsx] = audioread(fullfile(rutaDatos, 'musica_densa.wav')); x = x(:, 1);
nt = floor(numel(x) / N); E = zeros(J + 1, nt);
for q = 1:nt
    c = mt417_dwt(x((q-1)*N + (1:N)), J, 'db2');
    E(1, q) = sum(c(1:N/2^J).^2);
    for j = 1:J, E(j + 1, q) = sum(c(N/2^j + (1:N/2^j)).^2); end
end
Erel = 100 * E ./ repmat(sum(E, 1), J + 1, 1);
etiq = {'a5', 'd1', 'd2', 'd3', 'd4', 'd5'};
fprintf('  Energia media por nivel en musica_densa (db2, 44.1 kHz): ');
for k = 1:J+1, fprintf('%s %.1f %%  ', etiq{k}, mean(Erel(k, :), 'omitnan')); end
fprintf('(%d de %d tramas en silencio digital se excluyen del promedio)', sum(sum(E, 1) == 0), nt);
fprintf('\n  Se actualiza cada %.1f ms (%d muestras): es lo que el ESP32 imprimira por el puerto serie.\n', 1000*N/fsx, N);
fig2 = figure('Name', 'P13c energia', 'Position', [60 60 1000 420]);
t = ((1:nt) - 0.5) * N / fsx;
plot(t, 10*log10(E.' + 1e-12), 'LineWidth', 1.1); grid on;
xlabel('Tiempo [s]'); ylabel('Energia por trama [dB]');
legend({sprintf('a5 (0-%.0f Hz)', fsx/64), sprintf('d1 (%.0f-%.0f Hz)', fsx/4, fsx/2), sprintf('d2 (%.0f-%.0f Hz)', fsx/8, fsx/4), ...
        sprintf('d3 (%.0f-%.0f Hz)', fsx/16, fsx/8), sprintf('d4 (%.0f-%.0f Hz)', fsx/32, fsx/16), sprintf('d5 (%.0f-%.0f Hz)', fsx/64, fsx/32)}, ...
       'Location', 'eastoutside');
title('P13(c): energia por nivel de la DWT (db2, J = 5) en musica densa, tramas de 1024');
saveas(fig2, fullfile(rutaDatos, 'p13c_energia_niveles.png'));
save(fullfile(rutaDatos, 'p13c_resultados.mat'), 'E', 'Erel', 'J', 'N');
fprintf('Guardado: datos/p13c_bandas_niveles.png, p13c_energia_niveles.png, p13c_resultados.mat\n');

%% Para sustentar
% - Cada nivel parte la banda que queda en dos mitades y se queda con la de arriba como detalle: d1 es la octava
%   mas alta (fs/4 a fs/2) con N/2 coeficientes; d5 es mucho mas angosta y tiene solo N/32 (resolucion temporal
%   peor, frecuencial mejor). Es la particion "de octavas", parecida a la del oido en graves y medios.
% - A 44.1 kHz la DWT de 5 niveles deja todo lo que esta por debajo de 689 Hz en a5: para separar graves de medios
%   como el EQ habria que usar mas niveles (J = 7 da a7 = 0-172 Hz).
% - Los filtros de 2 y 4 coeficientes se solapan mucho: a 16 kHz un tono de 1 kHz aparece en d3 y en d4. No sirven como un
%   ecualizador por bandas precisas, pero son baratos y conservan la energia (Parseval).

