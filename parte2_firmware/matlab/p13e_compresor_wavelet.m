%% MT417 - LABORATORIO 3-4 - PROBLEMA 13(e): compresor wavelet y curva tasa-distorsion frente a ADPCM y MP3
% Compatible con MATLAB R2021a o superior. Sin toolboxes. Requiere la Parte I (parte1_mp3, datos/p6b_resultados.mat).
% Compresor (mt417_wcomp): DWT (J = 5, tramas de 1024) + umbral/cuantizacion uniforme con paso delta + Rice por
% subbanda. Se barre delta = 2^-4 ... 2^-11 (de ~15 a ~290 kbit/s) con db2 y Haar.
% Metricas iguales a las del P6(b) y P10(d): SNR, SNR segmentada y NMR media contra la mascara del modelo II.
% Comparacion en la misma figura: MP3 propio (64-192 kbit/s, de p6b), IMA ADPCM (179 kbit/s) y el compresor wavelet.
%   V1  El flujo se decodifica exactamente a la reconstruccion del codificador (2 s de cada senal, db2 y Haar).
%   V2  La tasa crece y la SNR crece al achicar delta (curvas monotonas).
close all; clear;
[raiz, rutaDatos] = mt417_raiz();
addpath(fullfile(raiz, 'parte1_mp3'));
M6 = load(fullfile(rutaDatos, 'p6b_resultados.mat'));
B = mt417_cargar_sfb(rutaDatos); P = mt417_cargar_psy_data(rutaDatos);
Vc = load(fullfile(rutaDatos, 'mpeg_C512_validacion.mat')); C = Vc.C(:);
cfgPsy = struct('modo', 'dist10', 'variante_cw', 'dist10');
FS = 44100; nombres = {'transitorios', 'musica_densa'}; tipos = {'db2', 'haar'};
deltas = 2.^-(4:11);
fprintf('PROBLEMA 13(e): compresor wavelet (umbral + cuantizacion uniforme + Rice), J = 5, N = 1024\n\n');

W = struct(); A = struct();
for s = 1:2
    [xi, fs] = audioread(fullfile(rutaDatos, [nombres{s} '.wav']), 'native'); assert(fs == FS);
    xi = double(xi(:, 1)); x = xi / 32768;
    Z = mt417_correr_psy(xi, P, cfgPsy, C, B);
    % V1: flujo real, ida y vuelta
    for t = 1:2
        [by, inf1] = mt417_wcomp('cod', x(1:2*FS), 2^-7, struct('tipo', tipos{t}));
        y1 = mt417_wcomp('dec', by);
        assert(max(abs(y1 - inf1.y)) < 1e-12, 'V1: el decodificador no reproduce la reconstruccion');
    end
    for t = 1:2
        R = zeros(numel(deltas), 6);                    % kbps, snr, snrseg, nmr, ceros, %bandas sobre la mascara
        for k = 1:numel(deltas)
            inf = mt417_wcomp('bits', x, deltas(k), struct('tipo', tipos{t}));
            Mq = mt417_metricas_calidad(xi, inf.y * 32768, Z, C, B);
            R(k, :) = [inf.kbps, Mq.snr, Mq.snrseg, Mq.nmr, inf.ceros, Mq.bandas_sobre];
        end
        W.(nombres{s}).(tipos{t}) = R;
        assert(all(diff(R(:, 1)) > 0) && all(diff(R(:, 2)) > 0), 'V2: curva no monotona');
    end
    % ADPCM con las mismas metricas
    [~, ia] = mt417_adpcm_cod(xi); Ma = mt417_metricas_calidad(xi, ia.xr, Z, C, B);
    A.(nombres{s}) = [8 * (512 + ceil(numel(xi)/505)*256) / (numel(xi)/FS) / 1000, Ma.snr, Ma.snrseg, Ma.nmr];
end
fprintf('V1  flujo de bits real (cabecera + Rice) decodificado exacto, db2 y Haar: OK\n');
fprintf('V2  tasa y SNR crecientes al achicar delta: OK\n\n');

%% Tabla
for s = 1:2
    i6 = find(strcmp(M6.nombres, nombres{s}));
    fprintf('%s\n  %-22s %8s %8s %8s %8s %8s\n', nombres{s}, 'codec', 'kbit/s', 'SNR', 'SNRseg', 'NMR', 'ceros');
    for t = 1:2
        R = W.(nombres{s}).(tipos{t});
        for k = 1:numel(deltas)
            fprintf('  %-22s %8.1f %8.2f %8.2f %8.2f %7.0f%%\n', sprintf('wavelet %s, d=2^-%d', tipos{t}, k + 3), R(k, 1:4), R(k, 5));
        end
    end
    for k = 1:numel(M6.tasas)
        fprintf('  %-22s %8.1f %8.2f %8.2f %8.2f\n', sprintf('MP3 propio %d', M6.tasas(k)), M6.efect(i6, k), M6.snr(i6, k), M6.snrseg(i6, k), M6.nmr(i6, k));
    end
    fprintf('  %-22s %8.1f %8.2f %8.2f %8.2f\n\n', 'IMA ADPCM', A.(nombres{s}));
    R = W.(nombres{s}).db2;
    fprintf('  A 128 kbit/s (interpolado): wavelet db2 SNR %.1f dB, NMR %.1f dB | MP3 propio SNR %.1f dB, NMR %.1f dB\n', ...
            interp1(R(:, 1), R(:, 2), 128), interp1(R(:, 1), R(:, 4), 128), M6.snr(i6, M6.tasas == 128), M6.nmr(i6, M6.tasas == 128));
    fprintf('  A la tasa de ADPCM (%.0f kbit/s): wavelet db2 SNR %.1f dB, NMR %.1f dB | ADPCM SNR %.1f dB, NMR %.1f dB\n\n', ...
            A.(nombres{s})(1), interp1(R(:, 1), R(:, 2), A.(nombres{s})(1)), interp1(R(:, 1), R(:, 4), A.(nombres{s})(1)), A.(nombres{s})(2), A.(nombres{s})(4));
end

%% Figura tasa-distorsion (discusion integradora del informe)
fig = figure('Name', 'P13e tasa-distorsion', 'Position', [40 40 1250 700]);
tit = {'SNR global [dB]', 'NMR media [dB] (< 0: ruido bajo la mascara)'}; col = [1 2; 2 4];
for s = 1:2
    i6 = find(strcmp(M6.nombres, nombres{s}));
    for p = 1:2
        subplot(2, 2, (s-1)*2 + p); hold on; grid on;
        mp3 = [M6.snr(i6, :); M6.nmr(i6, :)];
        h1 = plot(M6.efect(i6, :), mp3(p, :), 'ko-', 'LineWidth', 1.4, 'MarkerFaceColor', 'k');
        Rd = W.(nombres{s}).db2; Rh = W.(nombres{s}).haar; cc = [2 4];
        h2 = plot(Rd(:, 1), Rd(:, cc(p)), 'bs-', 'LineWidth', 1.3);
        h3 = plot(Rh(:, 1), Rh(:, cc(p)), 'c^--', 'LineWidth', 1.1);
        h4 = plot(A.(nombres{s})(1), A.(nombres{s})(cc(p)), 'rp', 'MarkerSize', 14, 'MarkerFaceColor', 'r');
        if p == 2, plot([30 260], [0 0], 'k:'); end
        xlim([30 260]); xlabel('Tasa [kbit/s]'); ylabel(tit{p});
        title(sprintf('%s: %s', strrep(nombres{s}, '_', ' '), tit{p}));
        if s == 1 && p == 1, legend([h1 h2 h3 h4], {'MP3 propio (P4-P6)', 'Wavelet db2 (P13)', 'Wavelet Haar', 'IMA ADPCM (P10)'}, 'Location', 'northwest'); end
    end
end
saveas(fig, fullfile(rutaDatos, 'p13e_tasa_distorsion.png'));
save(fullfile(rutaDatos, 'p13e_resultados.mat'), 'W', 'A', 'deltas', 'nombres', 'tipos');
fprintf('Guardado: datos/p13e_tasa_distorsion.png, p13e_resultados.mat\n');

%% Para sustentar
% - El compresor wavelet es de FORMA DE ONDA como ADPCM (minimiza el error cuadratico), pero aprovecha que la energia
%   se concentra en pocas subbandas (a5, d5, d4: ver 13(c)): con un solo paso delta, los coeficientes de alta
%   frecuencia caen casi todos en la zona muerta y cuestan ~1 bit o nada (subbanda nula = 4 bits). A igual tasa da
%   MAS SNR que ADPCM y que el MP3, porque no gasta bits donde no hay senal.
% - Pero la NMR es peor: el mismo delta en todas las subbandas y en toda la trama de 23 ms deja un ruido de nivel
%   ~delta^2/12 que no sigue a la mascara ni en frecuencia (bandas agudas debiles) ni en el tiempo (alrededor de un
%   ataque, el error se reparte en el soporte de las funciones base: parecido al pre-eco). ADPCM, en cambio, ajusta
%   su paso muestra a muestra a la envolvente, y el MP3 ajusta el ruido por banda critica segun el modelo
%   psicoacustico. Un paso por nivel y por trama guiado por la mascara (como los factores de escala del MP3) lo
%   acercaria al MP3: es la mejora natural.
% - SNR alta no es calidad alta: es la conclusion de la discusion integradora (misma figura para los tres codecs).
% - db2 compacta mejor que Haar (2 momentos nulos: anula tendencias lineales), asi que a igual tasa da mas SNR.
% - Rice es una codificacion entropica sencilla y casi optima para valores de distribucion geometrica/laplaciana,
%   que es como se distribuyen los coeficientes cuantizados; H0 (entropia de orden cero) es su cota de referencia.
% - Costo: la DWT por lifting son ~9 flops por par y nivel (13(b)); cuantizar y codificar Rice es entero y barato.
%   Todo cabe en el ESP32; el MP3 necesita un modelo psicoacustico que no cabe en tiempo real en el codificador.
