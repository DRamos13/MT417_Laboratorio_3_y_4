function R = p7c_respuesta_relativa(opciones)
%P7C_RESPUESTA_RELATIVA Problema 7(c) sin sonometro: respuesta relativa a 1 kHz desde las capturas.
%   R = p7c_respuesta_relativa()            usa solo las capturas datos/p7_captura_tono_<f>Hz.mat
%   R = p7c_respuesta_relativa(opciones)    opciones.frecuencias (por defecto las que existan de
%                                           100 200 500 1000 2000 4000 8000), opciones.ref (1000),
%                                           opciones.usarApp (false): si es true y existe
%                                           datos/p7c_spl_medido.csv, agrega la curva corregida por SPL.
%
%   Para cada frecuencia y cada bloque continuo de la captura (16384 muestras):
%     - nivel del tono [dBFS RMS, referido al pico de escala completa, igual que el medidor del
%       firmware]: energia de las lineas de la FFT (Hann) en +-4 bins alrededor de f,
%       reescalada por la energia de la ventana (Parseval)
%     - SNR del tono contra el resto de la banda 20 Hz-20 kHz, y THD con los armonicos 2..5
%   Resultado: nivel medio por frecuencia, dispersion entre bloques y nivel relativo a 1 kHz.
%   Lo que se mide es la cascada parlante de la laptop + recinto + INMP441 + HPF de 20 Hz.
%   Sin un SPL de referencia no se separan: la forma de la curva la domina el parlante (el INMP441
%   es plano en la banda segun su hoja de datos) y eso se discute en el informe.
%   Genera datos/p7c_respuesta_relativa.csv, .mat y .png. Compatible con MATLAB R2021a.
if nargin < 1, opciones = struct(); end
if ~isfield(opciones, 'frecuencias'), opciones.frecuencias = [100 200 500 1000 2000 4000 8000]; end
if ~isfield(opciones, 'ref'),         opciones.ref = 1000; end
if ~isfield(opciones, 'usarApp'),     opciones.usarApp = false; end
aqui = fileparts(mfilename('fullpath'));
rutaDatos = fullfile(fileparts(fileparts(aqui)), 'datos');

F = []; N = []; S = []; SNR = []; THD = []; NB = [];
Fnd = []; Nnd = []; SNRnd = [];      % frecuencias donde el tono no sobresale del ruido (cota superior)
for f = opciones.frecuencias
    etiqueta = sprintf('tono_%dHz', f);
    if exist(fullfile(rutaDatos, ['p7_captura_' etiqueta '.mat']), 'file') ~= 2 && ...
       exist(fullfile(rutaDatos, ['p7_captura_' etiqueta '.wav']), 'file') ~= 2
        fprintf('  (sin captura para %g Hz, se omite)\n', f); continue
    end
    [x, fs, info] = p7_cargar_captura(rutaDatos, etiqueta);
    L = info.bloque; nb = floor(numel(x) / L);
    w = 0.5 - 0.5*cos(2*pi*(0:L-1).'/L);
    fk = (0:L/2).' * fs / L;
    banda = fk >= 20 & fk <= 20000;
    nt = nan(nb, 1); sn = nan(nb, 1); th = nan(nb, 1);
    for j = 1:nb
        seg = x((j-1)*L + (1:L));
        X = fft(w .* seg); P = abs(X(1:L/2+1)).^2;
        ms = @(m) 2 * sum(P(m)) / (L * sum(w.^2));          % media cuadratica de las lineas m
        mt = abs(fk - f) <= 4 * fs / L;
        pt = ms(mt);
        resto = banda & ~mt;
        nt(j) = 10*log10(pt);
        sn(j) = 10*log10(pt / ms(resto));
        ph = 0;
        for h = 2:5
            if h*f < 20000, ph = ph + ms(abs(fk - h*f) <= 4 * fs / L); end
        end
        th(j) = 100 * sqrt(ph / pt);
    end
    ok = sn > 6;                                            % el tono debe sobresalir 6 dB de todo el resto de la banda
    if ~any(ok)
        warning(['No se detecta el tono de %g Hz en %s (SNR %.1f dB): o no sono durante la captura, ' ...
                 'o el parlante no reproduce esa frecuencia. Se reporta como cota superior.'], f, etiqueta, median(sn));
        Fnd(end+1) = f; Nnd(end+1) = 10*log10(mean(10.^(nt/10))); SNRnd(end+1) = median(sn); %#ok<AGROW>
        continue
    end
    F(end+1) = f;                                %#ok<AGROW>
    N(end+1) = 10*log10(mean(10.^(nt(ok)/10)));  %#ok<AGROW>
    S(end+1) = std(nt(ok));                      %#ok<AGROW>
    SNR(end+1) = median(sn(ok));                 %#ok<AGROW>
    THD(end+1) = median(th(ok));                 %#ok<AGROW>
    NB(end+1) = sum(ok);                         %#ok<AGROW>
end
assert(numel(F) >= 2, 'Se necesitan al menos 2 frecuencias con captura valida');
iref = find(F == opciones.ref, 1);
assert(~isempty(iref), 'Falta la captura de la frecuencia de referencia (%g Hz)', opciones.ref);
Rel = N - N(iref);

fprintf('\nPROBLEMA 7(c): respuesta relativa (parlante + recinto + INMP441), referencia %g Hz\n', opciones.ref);
fprintf('%8s %12s %10s %10s %10s %8s %8s\n', 'f [Hz]', 'Tono [dBFS]', 'Desv [dB]', 'Rel [dB]', 'SNR [dB]', 'THD [%]', 'Bloques');
for i = 1:numel(F)
    fprintf('%8g %12.1f %10.2f %10.1f %10.1f %8.2f %8d\n', F(i), N(i), S(i), Rel(i), SNR(i), THD(i), NB(i));
end
for i = 1:numel(Fnd)
    fprintf('%8g %12s %10s %10s %10.1f %8s %8s   no detectado: tono <= %.1f dBFS (rel <= %.1f dB)\n', ...
            Fnd(i), '-', '-', '-', SNRnd(i), '-', '-', Nnd(i), Nnd(i) - N(iref));
end
fprintf('SPL equivalente en el microfono (sensibilidad nominal, dBFS RMS = SPL - 123): %s dB\n', mat2str(round((N + 123)*10)/10));

R = struct('f_Hz', F(:), 'tono_dBFS', N(:), 'desv_dB', S(:), 'rel_dB', Rel(:), ...
           'SNR_dB', SNR(:), 'THD_pct', THD(:), 'bloques', NB(:), 'SPL_equiv_dB', N(:) + 123, ...
           'f_no_detectadas_Hz', Fnd(:), 'cota_tono_dBFS', Nnd(:), 'cota_rel_dB', Nnd(:) - N(iref));

relApp = [];
if opciones.usarApp
    archivo = fullfile(rutaDatos, 'p7c_spl_medido.csv');
    if exist(archivo, 'file') == 2
        lin = regexp(fileread(archivo), '[^\r\n]+', 'match');
        sf = []; sv = []; sp = {};
        for i = 2:numel(lin)
            p = strsplit(strtrim(lin{i}), ',');
            if numel(p) >= 3, sf(end+1) = str2double(p{1}); sv(end+1) = str2double(p{2}); sp{end+1} = upper(strtrim(p{3})); end %#ok<AGROW>
        end
        splz = nan(size(F));
        for i = 1:numel(F)
            k = find(sf == F(i), 1, 'last');
            if ~isempty(k), splz(i) = sv(k) - p7_ponderacion(F(i), sp{k}); end
        end
        if ~isnan(splz(iref))
            relApp = (N - splz) - (N(iref) - splz(iref));
            R.rel_corr_app_dB = relApp(:);
            fprintf('Relativa corregida por el SPL de la app (solo microfono): %s dB\n', mat2str(round(relApp*10)/10));
        end
    end
end

fid = fopen(fullfile(rutaDatos, 'p7c_respuesta_relativa.csv'), 'w');
fprintf(fid, 'f_Hz,tono_dBFS,desv_dB,rel_%dHz_dB,SNR_dB,THD_pct,bloques,SPL_equiv_dB\r\n', opciones.ref);
for i = 1:numel(F)
    fprintf(fid, '%g,%.2f,%.2f,%.2f,%.1f,%.3f,%d,%.1f\r\n', F(i), N(i), S(i), Rel(i), SNR(i), THD(i), NB(i), N(i) + 123);
end
for i = 1:numel(Fnd)
    fprintf(fid, '%g,<=%.2f,,<=%.2f,%.1f,,0,\r\n', Fnd(i), Nnd(i), Nnd(i) - N(iref), SNRnd(i));
end
fclose(fid);
save(fullfile(rutaDatos, 'p7c_respuesta_relativa.mat'), 'R', 'opciones');

fig = figure('Name', 'P7c relativa', 'Position', [60 60 900 520]);
he = errorbar(F, Rel, S, 'bo-'); set(he, 'LineWidth', 1.4, 'MarkerFaceColor', 'b'); hold on; grid on;
leyenda = {'Parlante de la laptop + recinto + INMP441'};
if ~isempty(relApp)
    hr = plot(F, relApp, 'rs--'); set(hr, 'LineWidth', 1.2); leyenda{end+1} = 'Corregida por la app (solo microfono)';
end
if ~isempty(Fnd)
    hn = plot(Fnd, Nnd - N(iref), 'kv'); set(hn, 'MarkerSize', 9, 'LineWidth', 1.2);
    leyenda{end+1} = 'No detectado (cota superior)';
end
set(gca, 'XScale', 'log'); xlim([50 16000]);
plot([50 16000], [0 0], 'k:');
xlabel('Frecuencia [Hz]'); yl = ylim; ylim([min(yl(1), min([Rel, Nnd - N(iref)]) - 3), max(yl(2), 3)]);
ylabel(sprintf('Nivel relativo a %g Hz [dB]', opciones.ref));
title('P7(c): respuesta medida con el INMP441 (barras: desviacion entre bloques)');
legend(leyenda, 'Location', 'southeast');
saveas(fig, fullfile(rutaDatos, 'p7c_respuesta_relativa.png'));
fprintf('Guardado: datos/p7c_respuesta_relativa.csv, .mat y .png\n');
end
