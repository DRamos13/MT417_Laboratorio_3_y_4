
%% MT417 - P7: Validacion numerica del HPF
clear; clc; close all;

fs = 44100;
fc = 20;

% Coeficientes identicos a dsp_basico.c
K = tan(pi*fc/fs);
a = (1-K)/(1+K);
g = (1+a)/2;

fprintf('Coeficiente a = %.9f\n', a);
fprintf('Coeficiente g = %.9f\n', g);

% Frecuencias de prueba
frecuencias = [5 20 100 1000];
duracion = 3;
t = (0:round(duracion*fs)-1)'/fs;

ganancia_medida = zeros(size(frecuencias));
ganancia_teorica = zeros(size(frecuencias));

for k = 1:numel(frecuencias)
    f0 = frecuencias(k);

    % Entrada senoidal conocida
    x = 0.5*sin(2*pi*f0*t);
    y = zeros(size(x));

    % Replica exacta de hpf1_procesar()
    x1 = 0;
    y1 = 0;
    for n = 1:numel(x)
        y(n) = g*(x(n)-x1) + a*y1;
        x1 = x(n);
        y1 = y(n);
    end

    % Descartar el primer segundo (transitorio)
    idx = t >= 1;
    rms_in = sqrt(mean(x(idx).^2));
    rms_out = sqrt(mean(y(idx).^2));
    ganancia_medida(k) = 20*log10(rms_out/rms_in);

    % Respuesta teorica discreta
    w = 2*pi*f0/fs;
    H = g*(1-exp(-1i*w))/(1-a*exp(-1i*w));
    ganancia_teorica(k) = 20*log10(abs(H));
end

resultados = table(frecuencias', ganancia_teorica', ...
    ganancia_medida', ...
    'VariableNames', {'Frecuencia_Hz','Teoria_dB','Simulacion_dB'});
disp(resultados);

% Curva teorica completa
f = logspace(0,4,600);
w = 2*pi*f/fs;
H = g*(1-exp(-1i*w))./(1-a*exp(-1i*w));

fig = figure('Name','MT417 - Validacion HPF');
semilogx(f,20*log10(abs(H)),'b','LineWidth',1.7);
hold on;
semilogx(frecuencias,ganancia_medida,'ro',...
    'MarkerFaceColor','r');
grid on;
xlabel('Frecuencia (Hz)');
ylabel('Ganancia (dB)');
title('Validacion numerica del HPF - fc = 20 Hz');
legend('Respuesta teorica','Simulacion por muestras',...
    'Location','southeast');
xlim([1 10000]);

% Guardar sin sobrescribir las capturas reales
rutaScript = fileparts(mfilename('fullpath'));
raiz = fileparts(fileparts(rutaScript));
rutaDatos = fullfile(raiz,'datos');
if ~exist(rutaDatos,'dir'), mkdir(rutaDatos); end

saveas(fig,fullfile(rutaDatos,'p7_validacion_hpf_numerica.png'));
save(fullfile(rutaDatos,'p7_validacion_hpf_numerica.mat'),...
    'resultados','a','g','fs','fc');

fprintf('Validacion numerica guardada en datos.\n');
