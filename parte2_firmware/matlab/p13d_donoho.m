%% MT417 - LABORATORIO 3-4 - PROBLEMA 13(d): eliminacion de ruido por umbralado wavelet (Donoho)
% Compatible con MATLAB R2021a o superior. Sin toolboxes.
% Senales limpias: musica_densa y transitorios (Parte I) y, si existen, datos/voz*.wav (p10_grabar_voz).
% Ruido: (1) blanco gaussiano, el caso de la teoria; (2) ruido REAL del INMP441 y de la habitacion: la captura de 10 s
% en silencio del P7 (datos/p7_captura_silencio_10s.mat, bloques de 16384 concatenados), reescalada. Se suma a la
% senal limpia con SNR de entrada de 10 y 20 dB, asi se conoce la referencia y se puede medir la SNR de salida.
% Metodos (db2, J = 5, tramas de 1024, umbral universal lambda = s sqrt(2 ln N), s = mediana(|d1|)/0.6745):
%   Entrada         la senal ruidosa sin procesar (referencia)
%   LP 4 kHz        Butterworth N = 4 del P8(a) (filtrado lineal, referencia del enunciado)
%   D-periodica     tramas independientes, extension periodica
%   D-simetrica     extension simetrica de cada trama
%   D-solapada      50 % de solapamiento y suma con ventana de Hann
%   D-perfil J=8    solapada, J = 8 y umbral por nivel con el PERFIL de ruido medido en silencio (calibracion):
%                   s_j de los primeros 2 s de la captura de ruido; la contaminacion usa los 8 s restantes
%   (Probado y descartado: s_j estimado en la propia senal ruidosa por nivel; anula el 99 % de los detalles.)
%   D-sol a=0.3     solapada con lambda reducido a 0.3 lambda (ver el barrido de alfa)
% Barrido: SNR de salida en funcion de alfa (lambda = alfa * universal) para SNR de entrada de 0, 10 y 20 dB.
% Metricas: SNR global y SNR segmentada de salida, y el error en los bordes de trama frente al centro (artefacto).
% Escucha: datos/p13/*.wav (ruidosa, LP y Donoho) para musica_densa con ruido real a 10 dB.
close all; clear;
[raiz, rutaDatos] = mt417_raiz();
rutaP13 = fullfile(rutaDatos, 'p13'); if exist(rutaP13, 'dir') ~= 7, mkdir(rutaP13); end
FS = 44100; N = 1024;

%% Senales y ruidos
lista = {'musica_densa', 'transitorios'};
voces = dir(fullfile(rutaDatos, 'voz*.wav')); for k = 1:numel(voces), [~, nm] = fileparts(voces(k).name); lista{end+1} = nm; end %#ok<SAGROW>
[ruidoReal, fsR] = p7_cargar_captura(rutaDatos, 'silencio_10s'); ruidoReal = ruidoReal(:) - mean(ruidoReal(:));
ruidoCal = ruidoReal(1:2*FS); ruidoReal = ruidoReal(2*FS + 1 : end);         % calibracion y contaminacion separadas
assert(fsR == FS, 'La captura de ruido deberia estar a 44.1 kHz');
F8 = load(fullfile(rutaDatos, 'p8a_filtros.mat')); sosLP = F8.F(1).sos;      % Butterworth LP N = 4, 4 kHz
assert(F8.fs == FS && ~isempty(strfind(F8.F(1).nombre, 'Butterworth LP')), 'p8a_filtros.mat: se esperaba el Butterworth LP');
metodos = {'Entrada', 'LP 4 kHz (P8)', 'D-periodica', 'D-simetrica', 'D-solapada', 'D-perfil J=8', 'D-sol a=0.3'};
nM = numel(metodos);
rng(7);
fprintf('PROBLEMA 13(d): umbralado suave de Donoho (db2, J = 5, N = %d)\n', N);
fprintf('  Ruido real: captura en silencio del P7, %.1f s, RMS %.1f dBFS antes de reescalar\n\n', numel(ruidoReal)/FS, 20*log10(std(ruidoReal)));
R = struct('senal', {}, 'ruido', {}, 'snr_in', {}, 'snr', {}, 'snrseg', {}, 'borde', {}, 'lambda', {}, 'cero', {});
for s = 1:numel(lista)
    [x, fsx] = audioread(fullfile(rutaDatos, [lista{s} '.wav'])); x = x(:, 1); assert(fsx == FS);
    for tr = 1:2
        if tr == 1, r0 = randn(size(x)); rc0 = randn(2*FS, 1); nomR = 'blanco';
        else, r0 = repmat(ruidoReal, ceil(numel(x) / numel(ruidoReal)), 1); r0 = r0(1:numel(x)); rc0 = ruidoCal; nomR = 'INMP441 real'; end
        for snrIn = [10 20]
            g = sqrt(mean(x.^2) / mean(r0.^2) / 10^(snrIn/10)); r = r0 * g;
            sig8 = mt417_perfil_ruido(rc0 * g, 8, 'db2', N);       % perfil medido "en silencio" con la misma ganancia
            xn = x + r;
            Y = cell(1, nM); inf5 = cell(1, nM);
            Y{1} = xn;
            Y{2} = xn; for k = 1:size(sosLP, 1), Y{2} = filter(sosLP(k, 1:3), sosLP(k, 4:6), Y{2}); end
            [Y{3}, inf5{3}] = mt417_donoho(xn, struct('borde', 'periodica'));
            [Y{4}, inf5{4}] = mt417_donoho(xn, struct('borde', 'simetrica'));
            [Y{5}, inf5{5}] = mt417_donoho(xn, struct('borde', 'solapada'));
            [Y{6}, inf5{6}] = mt417_donoho(xn, struct('borde', 'solapada', 'J', 8, 'sigma', sig8, 'alfa', 0.5));
            [Y{7}, inf5{7}] = mt417_donoho(xn, struct('borde', 'solapada', 'alfa', 0.3));
            sn = zeros(1, nM); sg = zeros(1, nM); bo = nan(1, nM); la = nan(1, nM); ce = nan(1, nM);
            for m = 1:nM
                [sn(m), sg(m)] = mt417_snr_seg(x, Y{m});
                bo(m) = mt417_error_borde(x, Y{m}, N);
                if ~isempty(inf5{m}), la(m) = inf5{m}.lambda; ce(m) = inf5{m}.cero; end
            end
            R(end+1) = struct('senal', lista{s}, 'ruido', nomR, 'snr_in', snrIn, 'snr', sn, 'snrseg', sg, 'borde', bo, 'lambda', la, 'cero', ce); %#ok<SAGROW>
            if s == 1 && tr == 2 && snrIn == 10
                esc = @(v) max(-1, min(1, v));
                audiowrite(fullfile(rutaP13, 'musica_ruido_real_10dB.wav'), esc(xn), FS);
                audiowrite(fullfile(rutaP13, 'musica_ruido_real_10dB_lp4k.wav'), esc(Y{2}), FS);
                audiowrite(fullfile(rutaP13, 'musica_ruido_real_10dB_donoho.wav'), esc(Y{5}), FS);
                audiowrite(fullfile(rutaP13, 'musica_ruido_real_10dB_donoho_a03.wav'), esc(Y{7}), FS);
                xs = x; xns = xn; ys = Y;
            end
        end
    end
end

%% Tabla
for s = 1:numel(lista)
    fprintf('%s\n  %-13s %6s | %s\n', lista{s}, 'ruido', 'SNRin', sprintf('%-16s', metodos{:}));
    for q = find(strcmp({R.senal}, lista{s}))
        fprintf('  %-13s %4d dB | %s   SNR [dB]\n', R(q).ruido, R(q).snr_in, sprintf('%-16.1f', R(q).snr));
        fprintf('  %-13s %7s | %s   SNR seg. [dB]\n', '', '', sprintf('%-16.1f', R(q).snrseg));
    end
end
fprintf('\n  Error en los bordes de trama (32 muestras a cada lado) / error en el centro, musica, ruido blanco 20 dB:\n');
q = find(strcmp({R.senal}, 'musica_densa') & strcmp({R.ruido}, 'blanco') & [R.snr_in] == 20, 1);
fprintf('  %s\n  %s\n', sprintf('%-16s', metodos{3:5}), sprintf('%-16.2f', R(q).borde(3:5)));
q2 = find(strcmp({R.senal}, 'musica_densa') & strcmp({R.ruido}, 'INMP441 real') & [R.snr_in] == 10, 1);
fprintf('  Detalles anulados (musica, ruido real 10 dB): %.0f %% universal, %.0f %% perfil J=8, %.0f %% con 0.3 lambda\n', ...
        R(q2).cero(5), R(q2).cero(6), R(q2).cero(7));
qb = [R.snr_in] == 10 & strcmp({R.ruido}, 'blanco'); qr = [R.snr_in] == 10 & strcmp({R.ruido}, 'INMP441 real');
mb = mean(reshape([R(qb).snr], nM, []), 2); mr = mean(reshape([R(qr).snr], nM, []), 2);
fprintf('  SNR media de salida con 10 dB de entrada:\n  %s\n  %s  blanco\n  %s  real\n', sprintf('%-14s', metodos{:}), ...
        sprintf('%-14.1f', mb), sprintf('%-14.1f', mr));
assert(R(q).borde(3) > R(q).borde(5), 'Se esperaba mas error en los bordes con tramas periodicas independientes');
assert(mb(7) > mb(1) + 1, 'Con ruido blanco y lambda reducido Donoho deberia mejorar la SNR a 10 dB');
assert(mb(7) > mb(2) && mr(7) > mr(2), 'Donoho deberia superar al LP de 4 kHz');

%% Donde esta el ruido real: energia por nivel (J = 5 y J = 8)
for J = [5 8]
    nt = floor(numel(ruidoReal) / N); E = zeros(1, J + 1);
    for q = 1:nt
        c = mt417_dwt(ruidoReal((q-1)*N + (1:N)), J, 'db2'); E(1) = E(1) + sum(c(1:N/2^J).^2);
        for j = 1:J, E(j+1) = E(j+1) + sum(c(N/2^j + (1:N/2^j)).^2); end
    end
    fprintf('  Ruido real, energia por nivel con J = %d: a%d (0-%.0f Hz) %.1f %%, d1..d%d %s %%\n', J, J, FS/2^(J+1), ...
            100*E(1)/sum(E), J, mat2str(round(1000*E(2:end)/sum(E))/10));
    if J == 5, Ea5 = 100*E(1)/sum(E); end
end
fprintf('  -> con J = 5 el %.0f %% del ruido de la casa esta en a5, que Donoho NO umbraliza: ningun umbral lo quita.\n', Ea5);

%% Barrido de alfa (ruido blanco)
alfas = [0.1 0.2 0.3 0.5 0.7 1]; snrs = [0 10 20]; SW = zeros(2, numel(snrs), numel(alfas));
for s = 1:2
    [x, ~] = audioread(fullfile(rutaDatos, [lista{s} '.wav'])); x = x(:, 1);
    for k = 1:numel(snrs)
        r = randn(size(x)); r = r * sqrt(mean(x.^2) / mean(r.^2) / 10^(snrs(k)/10)); xn = x + r;
        for a = 1:numel(alfas), SW(s, k, a) = mt417_snr_seg(x, mt417_donoho(xn, struct('alfa', alfas(a)))); end
    end
end
fprintf('\n  Barrido de alfa (lambda = alfa * universal), ruido blanco, SNR de salida [dB]:\n  %-24s %s\n', 'senal / SNR de entrada', sprintf('a=%-6.1f', alfas));
for s = 1:2, for k = 1:numel(snrs)
    [~, ib] = max(SW(s, k, :));
    fprintf('  %-13s %4d dB    %s  -> mejor alfa %.1f (%+.1f dB)\n', lista{s}, snrs(k), sprintf('%-8.1f', squeeze(SW(s, k, :))), alfas(ib), SW(s, k, ib) - snrs(k));
end, end

%% Figuras
fig1 = figure('Name', 'P13d donoho', 'Position', [60 60 1150 650]);
k0 = round(2.0*FS) + (1:round(0.06*FS)); t = (k0 - 1) / FS * 1000;
subplot(2,1,1); plot(t, xns(k0), 'Color', [0.7 0.7 0.7]); hold on; plot(t, xs(k0), 'k', t, ys{7}(k0), 'r', 'LineWidth', 1.1); grid on;
legend('Con ruido real (10 dB)', 'Limpia', 'Donoho (solapada, 0.3 lambda)', 'Location', 'northeast'); xlabel('Tiempo [ms]'); ylabel('Amplitud');
title('P13(d): musica densa con ruido real del INMP441 a 10 dB');
subplot(2,1,2);
[P0, f] = mt417_psd_media(xs, FS); P1 = mt417_psd_media(xns, FS); P2 = mt417_psd_media(ys{2}, FS); P3 = mt417_psd_media(ys{5}, FS); P4 = mt417_psd_media(ys{7}, FS);
k1 = 2:numel(f); f = f(k1); P0 = P0(k1); P1 = P1(k1); P2 = P2(k1); P3 = P3(k1); P4 = P4(k1);     % sin f = 0 (eje log)
semilogx(f, 10*log10(P1), 'Color', [0.7 0.7 0.7]); hold on;
semilogx(f, 10*log10(P0), 'k', f, 10*log10(P2), 'b', f, 10*log10(P3), 'r', f, 10*log10(P4), 'm', 'LineWidth', 1.1); grid on; xlim([30 22050]); ylim([-160 -20]);
xlabel('Frecuencia [Hz]'); ylabel('PSD [dB/Hz]'); legend('Con ruido', 'Limpia', 'LP 4 kHz', 'Donoho universal', 'Donoho 0.3 lambda', 'Location', 'southwest');
title('Espectro medio: el LP quita todo arriba de 4 kHz (senal incluida); Donoho quita lo que esta bajo el umbral');
saveas(fig1, fullfile(rutaDatos, 'p13d_donoho.png'));
fig2 = figure('Name', 'P13d resumen', 'Position', [60 60 1250 450]);
subplot(1,2,1); bar([mb mr]); grid on; set(gca, 'XTickLabel', {'Entrada', 'LP 4k', 'D-per', 'D-sim', 'D-sol', 'D-perfil', 'D-0.3'}); ylabel('SNR de salida media [dB]');
hold on; plot([0.5 nM + 0.5], [10 10], 'k--');
legend('Ruido blanco', 'Ruido real del INMP441', 'SNR de entrada (10 dB)', 'Location', 'northwest');
title('P13(d): SNR de salida, 10 dB de entrada');
subplot(1,2,2); hold on; grid on; mk = 'os';
for s = 1:2, for k = 1:numel(snrs), plot(alfas, squeeze(SW(s, k, :)) - snrs(k), ['-' mk(s)], 'LineWidth', 1.2); end, end
plot([0 1], [0 0], 'k--'); xlabel('\alpha (\lambda = \alpha \lambda_{universal})'); ylabel('Mejora de SNR [dB]');
et = {}; for s = 1:2, for k = 1:numel(snrs), et{end+1} = sprintf('%s, %d dB', strrep(lista{s}, '_', ' '), snrs(k)); end, end %#ok<SAGROW>
legend(et, 'Location', 'southwest'); title('El umbral universal es conservador para audio');
saveas(fig2, fullfile(rutaDatos, 'p13d_resumen.png'));
save(fullfile(rutaDatos, 'p13d_resultados.mat'), 'R', 'metodos', 'alfas', 'snrs', 'SW');
fprintf('Guardado: datos/p13d_donoho.png, p13d_resumen.png, p13d_resultados.mat y datos/p13/*.wav (para escuchar)\n');

%% Para sustentar
% - Idea: en la base wavelet la senal es "rala" (pocos coeficientes grandes) y el ruido blanco se reparte en todos los
%   coeficientes con la misma desviacion s. Lo que esta bajo lambda es casi todo ruido y se anula; lo que esta encima se
%   reduce en lambda (umbral suave: sin discontinuidades, menos "musical noise" que el duro).
% - lambda = s sqrt(2 ln N): con N variables gaussianas de desviacion s, el maximo de su valor absoluto no pasa de ese
%   valor con probabilidad -> 1 (umbral universal). s se estima con la mediana de |d1| / 0.6745 porque d1 (la octava
%   mas alta) casi no tiene senal y la mediana no se deja arrastrar por los pocos coeficientes grandes.
% - Ruido real: el de la casa esta concentrado debajo de 4 kHz (P7(d)) y no es blanco. d1 lo subestima y el umbral
%   universal no lo ve. Peor aun: ~91 % de su energia esta debajo de 689 Hz (a5 con J = 5), banda que el metodo no
%   umbraliza y que se solapa con los graves de la musica. Ni con un perfil de ruido calibrado en silencio y J = 8 se
%   gana mas de ~2 dB (castanuelas) o ~0 dB (musica). Conclusion de diseno: zumbido y ruido de baja frecuencia con
%   filtros lineales (notch 60 Hz, paso-alto del P8); umbral wavelet para el ruido de banda ancha (siseo).
% - Bordes: con tramas independientes y extension periodica, el final de la trama se pega al inicio; los coeficientes
%   del borde salen grandes o se umbralizan mal y aparece un "clic" cada 23 ms. La extension simetrica evita la
%   discontinuidad (cuesta el doble). El solapamiento al 50 % con Hann reparte el error y lo suaviza (cuesta el doble
%   de tramas, pero mantiene N = 1024): es la que se elige para el ESP32.
% - Resultado clave: el umbral universal es el que garantiza (con probabilidad -> 1) que NINGUN coeficiente de solo
%   ruido sobreviva: es minimax y conservador. Sirve para senales ralas (en la senal de bloques de Donoho sube la SNR
%   de 0 a ~15 dB), pero la musica densa tiene muchos coeficientes medianos que caen bajo lambda y se pierden: la SNR
%   BAJA. Con lambda menor (alfa ~ 0.2-0.5, segun la SNR de entrada) se gana 3-7 dB. Reglas como SURE o BayesShrink
%   eligen ese umbral automaticamente por nivel; quedan como mejora.
% - Frente al filtrado lineal (P8): el LP de 4 kHz quita el ruido arriba de 4 kHz, pero tambien la senal (los
%   platillos, las castanuelas) y deja todo el ruido de abajo. El umbral es NO lineal y adaptativo: deja los ataques.
