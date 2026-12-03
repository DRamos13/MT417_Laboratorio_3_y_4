%% MT417 - LABORATORIO 3-4 - PROBLEMA 10(b): ganancia de prediccion y adaptacion del paso en IMA ADPCM
% Compatible con MATLAB R2021a o superior. Sin toolboxes.
% Derivacion (predictor de primer orden x^[n] = a x[n-1], senal de media nula y estacionaria):
%   d[n] = x[n] - a x[n-1]  =>  s_d^2 = E{(x[n] - a x[n-1])^2} = s_x^2 (1 - 2 a rho1 + a^2),  rho1 = R(1)/R(0)
%   d s_d^2 / d a = s_x^2 (2a - 2 rho1) = 0  =>  a* = rho1  =>  s_d^2 = s_x^2 (1 - rho1^2),  Gp = 1/(1 - rho1^2)
%   IMA usa a = 1:  s_d^2 = 2 s_x^2 (1 - rho1)  =>  Gp = 1 / (2 (1 - rho1));   Gp > 1 (0 dB)  <=>  rho1 > 1/2
% Partes:
%   1) rho1 global y por tramos de 20 ms de las senales de la Parte I y de las grabaciones de voz que haya en
%      datos/voz*.wav (p10_grabar_voz.m graba una con el microfono de la laptop), Gp teorico y medido.
%   2) rho1 al bajar fs: rho1 a fs/k ~ rho(k) a fs (autocorrelacion en el retardo k).
%   3) El paso sigue a la envolvente: Delta[n] frente al valor RMS de corto plazo (castanuelas).
%   4) SNR frente al nivel de entrada: ADPCM (paso adaptativo) contra PCM uniforme fijo de 4 bits.
%   5) Relacion con Lloyd-Max (Laboratorio 1): niveles de IMA frente a los optimos para la distribucion medida
%      del error normalizado u = e[n] / Delta[n].
close all; clear;
[raiz, rutaDatos] = mt417_raiz();
FS = 44100; L = round(0.020 * FS);                       % tramos de 20 ms

%% 1) rho1 y Gp por senal
lista = {'musica_densa', 'transitorios', 'tono_1k'};
voces = dir(fullfile(rutaDatos, 'voz*.wav'));
for k = 1:numel(voces), [~, nm] = fileparts(voces(k).name); lista{end+1} = nm; end %#ok<SAGROW>
fprintf('PROBLEMA 10(b): ganancia de prediccion\n');
fprintf('  Gp optimo = 1/(1 - rho1^2);  IMA (a = 1): Gp = 1/(2(1 - rho1)), mayor que 1 solo si rho1 > 0.5\n\n');
fprintf('%-16s %6s %8s %10s %10s %11s %12s %10s %9s\n', 'senal', 'fs', 'rho1', 'Gp opt', 'Gp a=1', 'Gp a=1 med', 'Gp ADPCM lazo', 'rho1 med', 'tramos>0.5');
S = struct('nombre', {}, 'rho1', {}, 'gp_opt', {}, 'gp_a1', {}, 'gp_med', {}, 'gp_lazo', {}, 'rho_tramos', {}, 'rho_k', {});
for s = 1:numel(lista)
    [x, fsx] = audioread(fullfile(rutaDatos, [lista{s} '.wav']), 'native'); x = double(x(:, 1));
    xc = x - mean(x);
    rk = zeros(1, 4);
    for k = 1:4, rk(k) = sum(xc(1:end-k) .* xc(1+k:end)) / sum(xc.^2); end
    r1 = rk(1);
    d = diff(xc);
    gpMed = var(xc) / var(d);                            % a = 1, en lazo abierto (con x[n-1] original)
    [~, info] = mt417_adpcm_cod(x);                      % lazo cerrado: prediccion con x_r[n-1]
    e = info.error(~isnan(info.codigo));
    gpLazo = var(x) / mean(e.^2);
    nt = floor(numel(xc) / L); rt = nan(nt, 1);
    for q = 1:nt
        seg = x((q-1)*L + (1:L)); seg = seg - mean(seg);
        if mean(seg.^2) > 1, rt(q) = sum(seg(1:end-1) .* seg(2:end)) / sum(seg.^2); end   % ignora silencio digital
    end
    rt = rt(~isnan(rt));
    S(s) = struct('nombre', lista{s}, 'rho1', r1, 'gp_opt', 1/(1 - r1^2), 'gp_a1', 1/(2*(1 - r1)), 'gp_med', gpMed, ...
                  'gp_lazo', gpLazo, 'rho_tramos', rt, 'rho_k', rk);
    fprintf('%-16s %6d %8.4f %7.1f dB %7.1f dB %8.1f dB %10.1f dB %10.3f %8.1f %%\n', lista{s}, fsx, r1, ...
            10*log10(S(s).gp_opt), 10*log10(S(s).gp_a1), 10*log10(gpMed), 10*log10(gpLazo), median(rt), 100*mean(rt > 0.5));
    if s == 2, info2 = info; x2 = x; end
    if s == 1, info1 = info; end
end
assert(all(abs(10*log10([S.gp_med]) - 10*log10([S.gp_a1])) < 0.05), 'Gp medido con a = 1 debe coincidir con 1/(2(1-rho1))');
if isempty(voces)
    fprintf('\n  (No hay datos/voz*.wav: falta la voz. Grabarla con p10_grabar_voz y volver a correr este script.)\n');
end

%% 2) rho1 al bajar la frecuencia de muestreo
fprintf('\n  rho1 al muestrear mas lento (aprox.: rho(k) a 44.1 kHz = rho1 a 44.1/k kHz, sin filtro antialias):\n');
fprintf('  %-16s %9s %9s %9s %9s\n', 'senal', '44.1 kHz', '22.05 kHz', '14.7 kHz', '11.0 kHz');
for s = 1:numel(S), fprintf('  %-16s %9.3f %9.3f %9.3f %9.3f\n', S(s).nombre, S(s).rho_k); end

%% 3) y 4) El paso sigue a la envolvente; SNR frente al nivel
Lr = round(0.002 * FS);                                  % RMS de 2 ms
env = sqrt(conv(x2.^2, ones(Lr, 1) / Lr, 'same'));
[~, kmax] = max(abs(diff(x2))); r = max(1, kmax - round(0.05*FS)) : min(numel(x2), kmax + round(0.25*FS));
cc = corrcoef(20*log10(max(env(r), 1)), 20*log10(info2.paso(r)));
fprintf('\n  Castanuelas: correlacion entre 20log10(RMS de 2 ms) y 20log10(Delta) en el ataque = %.3f\n', cc(1, 2));
[xm, ~] = audioread(fullfile(rutaDatos, 'musica_densa.wav'), 'native'); xm = double(xm(1:3*FS, 1));
gdB = 0:-10:-50; snrA = zeros(size(gdB)); snrU = zeros(size(gdB));
for k = 1:numel(gdB)
    xg = round(xm * 10^(gdB(k)/20));
    [~, ig] = mt417_adpcm_cod(xg); snrA(k) = 10*log10(sum(xg.^2) / sum((xg - ig.xr).^2));
    yu = min(max(round(xg / 4096), -8), 7) * 4096;      % PCM uniforme de 4 bits: los 4 MSB con redondeo (-8..7)
    snrU(k) = 10*log10(sum(xg.^2) / sum((xg - yu).^2));
end
fprintf('  SNR frente al nivel (musica_densa, 3 s):  nivel [dB] %s\n', mat2str(gdB));
fprintf('     IMA ADPCM 4 bits      %s dB\n', mat2str(round(snrA*10)/10));
fprintf('     PCM uniforme 4 bits   %s dB\n', mat2str(round(snrU*10)/10));

%% 5) Lloyd-Max sobre el error normalizado
u = [info1.error ./ info1.paso; info2.error ./ info2.paso];
u = u(~isnan([info1.codigo; info2.codigo]));
a = sort(abs(u));
lvIMA = (2*(0:7) + 1) / 8; tIMA = (1:7) / 4;             % IMA: celdas de ancho 1/4 y la ultima abierta
lv = lvIMA; cs = [0; cumsum(a)];
for it = 1:200                                           % algoritmo de Lloyd (8 niveles por signo)
    t = (lv(1:end-1) + lv(2:end)) / 2;
    cnt = histc(a, [0 t Inf]); cnt = cnt(1:8); fin = cumsum(cnt(:)); ini = [0; fin(1:end-1)];
    lvN = lv;
    for k = 1:8, if cnt(k) > 0, lvN(k) = (cs(fin(k) + 1) - cs(ini(k) + 1)) / cnt(k); end, end
    if max(abs(lvN - lv)) < 1e-7, lv = lvN; break; end
    lv = lvN;
end
tLM = (lv(1:end-1) + lv(2:end)) / 2;
qIMA = lvIMA(1 + sum(a > tIMA, 2)).'; qLM = lv(1 + sum(a > tLM, 2)).';
dIMA = mean((a - qIMA(:)).^2); dLM = mean((a - qLM(:)).^2);
fprintf('\n  Lloyd-Max sobre u = e/Delta (%d muestras de musica_densa y transitorios, %d iteraciones):\n', numel(a), it);
fprintf('     niveles IMA        %s\n', mat2str(round(lvIMA*1000)/1000));
fprintf('     niveles Lloyd-Max  %s\n', mat2str(round(lv*1000)/1000));
fprintf('     distorsion normalizada: IMA %.5f, Lloyd-Max %.5f -> Lloyd-Max mejora %.2f dB en lazo abierto\n', dIMA, dLM, 10*log10(dIMA/dLM));
fprintf('     P(|u| > 2) = %.2f %% (sobrecarga: el paso todavia no alcanzo a la senal)\n', 100*mean(a > 2));

%% Figuras
fig1 = figure('Name', 'P10b ganancia', 'Position', [60 60 1150 450]);
subplot(1,2,1); rho = linspace(0, 0.999, 600);
plot(rho, 10*log10(1 ./ (1 - rho.^2)), 'b', rho, 10*log10(1 ./ (2*(1 - rho))), 'r', 'LineWidth', 1.4); hold on; grid on;
plot([0 1], [0 0], 'k:', [0.5 0.5], [-5 30], 'k--');
mk = 'osd^vp';
for s = 1:numel(S), plot(S(s).rho1, 10*log10(S(s).gp_a1), ['k' mk(1 + mod(s-1, 6))], 'MarkerFaceColor', 'y', 'MarkerSize', 8); end
ylim([-5 30]); xlabel('\rho_1 (autocorrelacion normalizada en el retardo 1)'); ylabel('G_p [dB]');
legend([{'a = \rho_1 (optimo)', 'a = 1 (IMA)', '0 dB', '\rho_1 = 0.5'}, strrep({S.nombre}, '_', ' ')], 'Location', 'northwest');
title('P10(b): ganancia de prediccion de primer orden');
subplot(1,2,2); hold on; grid on;
for s = 1:numel(S)
    rt = sort(S(s).rho_tramos); plot(rt, (1:numel(rt)) / numel(rt), 'LineWidth', 1.3);
end
plot([0.5 0.5], [0 1], 'k--'); xlim([-0.2 1]);
xlabel('\rho_1 de cada tramo de 20 ms'); ylabel('Fraccion de tramos (acumulada)');
legend([strrep({S.nombre}, '_', ' '), {'\rho_1 = 0.5'}], 'Location', 'northwest');
title('Distribucion de \rho_1 por tramos: casi siempre > 0.5 a 44.1 kHz');
saveas(fig1, fullfile(rutaDatos, 'p10b_ganancia_prediccion.png'));

fig2 = figure('Name', 'P10b paso', 'Position', [60 60 1150 450]);
subplot(1,2,1); t = (r - r(1)) / FS * 1000;
plot(t, 20*log10(max(env(r), 1)), 'b', t, 20*log10(info2.paso(r)), 'r', 'LineWidth', 1.1); grid on; xlim(t([1 end]));
xlabel('Tiempo [ms]'); ylabel('[dB respecto de 1 LSB]'); legend('RMS de 2 ms de x[n]', 'Paso \Delta[n]', 'Location', 'southwest');
title(sprintf('Castanuelas: el paso sigue a la envolvente (correlacion %.2f)', cc(1, 2)));
subplot(1,2,2); plot(gdB, snrA, 'bo-', gdB, snrU, 'rs-', 'LineWidth', 1.4); grid on;
xlabel('Nivel de la senal respecto del original [dB]'); ylabel('SNR [dB]');
legend('IMA ADPCM, 4 bits (paso adaptativo)', 'PCM uniforme, 4 bits (paso fijo)', 'Location', 'southwest');
title('SNR frente al nivel: el paso adaptativo la mantiene');
saveas(fig2, fullfile(rutaDatos, 'p10b_paso_envolvente.png'));

fig3 = figure('Name', 'P10b Lloyd-Max', 'Position', [60 60 900 450]);
ce = 0:0.02:3; h = histc(a, ce); h = h(:) / sum(h) / 0.02;
bar(ce + 0.01, h, 1, 'FaceColor', [0.8 0.8 0.8], 'EdgeColor', 'none'); hold on; grid on;
hI = stem(lvIMA, 0.9*max(h)*ones(1, 8), 'b'); set(hI, 'LineWidth', 1.3);
hL = stem(lv, 0.7*max(h)*ones(1, 8), 'r'); set(hL, 'LineWidth', 1.3);
xlim([0 3]); xlabel('|u| = |e[n]| / \Delta[n]'); ylabel('Densidad de probabilidad');
legend('|e| / \Delta medido', 'Niveles IMA (2k+1)/8', 'Niveles Lloyd-Max', 'Location', 'northeast');
title(sprintf('Error normalizado: IMA es uniforme; Lloyd-Max mejoraria %.2f dB (lazo abierto)', 10*log10(dIMA/dLM)));
saveas(fig3, fullfile(rutaDatos, 'p10b_lloyd_max.png'));
save(fullfile(rutaDatos, 'p10b_resultados.mat'), 'S', 'gdB', 'snrA', 'snrU', 'lv', 'lvIMA', 'dIMA', 'dLM');
fprintf('Guardado: datos/p10b_ganancia_prediccion.png, p10b_paso_envolvente.png, p10b_lloyd_max.png, p10b_resultados.mat\n');

%% Para sustentar
% - La derivacion es la del encabezado. IMA fija a = 1 (sin multiplicar: solo restar), que es casi optimo cuando
%   rho1 -> 1 (sobremuestreo: a 44.1 kHz la musica tiene poca energia arriba de 5 kHz y rho1 > 0.9). Con rho1 < 0.5
%   (ruido blanco, mucha energia aguda, o fs baja) predecir con a = 1 es PEOR que no predecir: el error duplica la
%   varianza cuando rho1 = 0. Por eso ADPCM rinde menos a 8-16 kHz que a 44.1 kHz.
% - En lazo cerrado se predice con x_r[n-1] (la reconstruida), que tiene ruido de cuantizacion: la Gp real es algo
%   menor que la de lazo abierto (columna "Gp ADPCM lazo").
% - Paso adaptativo (Jayant, "un bit de memoria"): T = -1 para codigos chicos (|e| < Delta) y +2..+8 para los
%   grandes. Como la tabla crece ~10 % por indice, Delta se multiplica por ~0.91 o por 1.21..2.14 en cada muestra:
%   sube rapido en un ataque y baja lento, como un detector de envolvente (ataque rapido, liberacion lenta).
% - Lloyd-Max (Lab 1) disena niveles optimos para una pdf CONOCIDA y fija. ADPCM divide el error por una
%   estimacion de su escala (Delta) y cuantiza u = e/Delta con un cuantizador FIJO de 16 niveles: eso equivale a un
%   cuantizador de Lloyd-Max que se reescala con la envolvente. IMA usa niveles uniformes (2k+1)/8 por sencillez
%   (sumas y desplazamientos); los de Lloyd-Max sobre la pdf medida de u mejoran poco y obligarian a multiplicar.
% - La SNR del ADPCM casi no cambia con el nivel (hasta que el paso minimo, 7 LSB, limita): es la ventaja de la
%   cuantizacion adaptativa frente al PCM fijo, cuya SNR baja 1 dB por cada dB de senal.
