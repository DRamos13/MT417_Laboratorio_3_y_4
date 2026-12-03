function p7cd_autoprueba()
%P7CD_AUTOPRUEBA Comprueba p7c_respuesta_frecuencia y p7d_ruido_welch con senales sinteticas.
%   No necesita hardware ni toca datos/: crea capturas falsas de nivel conocido en una carpeta
%   temporal (bloques de 16384 muestras con huecos, en cuentas de 24 bits y en +-1, y una en .wav)
%   y comprueba que los scripts recuperan los niveles. Debe terminar con "Todas las pruebas pasaron".
%   Ejecutar antes de las mediciones para confirmar que MATLAB y los scripts estan bien.
%   Compatible con MATLAB R2021a.
rng(1);
fs = 44100;  bloque = 16384;  nbloques = 14;           % ~5.2 s
tmp = fullfile(tempname());  mkdir(tmp);
limpiar = onCleanup(@() rmdir(tmp, 's'));

%% Capturas de tonos: RMS = -43 dBFS en todas las frecuencias (respuesta plana) + ruido de -86 dBFS
F = [100 200 500 1000 2000 4000 8000];
Arms = 10^(-43/20);   sig = 10^(-86.5/20);
fid = fopen(fullfile(tmp, 'p7c_spl_medido.csv'), 'w');
fprintf(fid, 'f_Hz,SPL_dB,ponderacion\r\n');
for i = 1:numel(F)
    f = F(i);
    x = zeros(nbloques*bloque, 1);
    for j = 1:nbloques                                  % cada bloque: fase propia y deriva de frecuencia
        n = (0:bloque-1)';
        fj = f * (1 + 2e-4*randn);
        x((j-1)*bloque + n + 1) = sqrt(2)*Arms*sin(2*pi*fj*n/fs + 2*pi*rand) + sig*randn(bloque, 1);
    end
    etiqueta = sprintf('tono_%dHz', f);
    switch mod(i, 3)
        case 0     % cuentas de 24 bits
            xc = round(x * 2^23);  fs_hz = fs;
            save(fullfile(tmp, ['p7_captura_' etiqueta '.mat']), 'xc', 'fs_hz');
        case 1     % formato real de p7_captura_serial.m: x (bloque x nbloques, +-1), info, fs, etiqueta
            x = reshape(x, bloque, nbloques);
            info = struct('fs', fs, 'bloque', bloque, 'nbloques', nbloques, 'formato', 's24le', 'fuente', 'hpf', 'ranura', 0, 'hpf', 20); %#ok<NASGU>
            save(fullfile(tmp, ['p7_captura_' etiqueta '.mat']), 'x', 'info', 'fs', 'etiqueta');
        case 2     % .wav
            audiowrite(fullfile(tmp, ['p7_captura_' etiqueta '.wav']), x, fs, 'BitsPerSample', 32);
    end
    spl_z = -43 + 123.01;                               % SPL sin ponderar que corresponde a -43 dBFS
    spl_a = spl_z + p7_ponderacion(f, 'A');             % lo que mostraria la app en A
    fprintf(fid, '%g,%.2f,A\r\n', f, spl_a);
end
fclose(fid);

%% Captura de silencio: ruido blanco de -86.5 dBFS RMS
sig = 10^(-86.5/20);
x = sig * randn(27*bloque, 1);
xc = round(x * 2^23);  fs_hz = fs; %#ok<NASGU>
save(fullfile(tmp, 'p7_captura_silencio_10s.mat'), 'xc', 'fs_hz');

fallos = 0;
fprintf('\n--- p7c_respuesta_frecuencia ---\n');
T = p7c_respuesta_frecuencia(tmp, struct('mostrar', false));
fallos = fallos + comprobar(numel(T.f_Hz) == 7, 'se midieron las 7 frecuencias');
fallos = fallos + comprobar(max(abs(T.dBFS_medido + 43)) < 0.15, 'nivel medido = -43 dBFS (+-0.15 dB)');
fallos = fallos + comprobar(max(abs(T.diferencia_dB)) < 0.2, 'diferencia con lo esperado < 0.2 dB (ponderacion A bien corregida)');
fallos = fallos + comprobar(all(T.bloques_usados == nbloques), 'todos los bloques usados');

fprintf('\n--- p7d_ruido_welch ---\n');
R = p7d_ruido_welch(tmp, struct('mostrar', false));
% ruido blanco: 20 Hz-20 kHz contiene casi toda la potencia; ponderado A, un blanco queda ~ 2.4 dB menos
Wref = p7_ponderacion((0:1e5)'*(fs/2)/1e5, 'A');
esp_A = -86.5 + 10*log10(mean(10.^(Wref/10)));
fallos = fallos + comprobar(abs(R.parseval_dB) < 0.2, 'Parseval: PSD integrada = RMS temporal (+-0.2 dB)');
fallos = fallos + comprobar(abs(R.dbfs_A - esp_A) < 0.3, sprintf('ruido A = %.2f dBFS (esperado %.2f, +-0.3)', R.dbfs_A, esp_A));
esp_lin = -86.5 + 10*log10((20000 - 20) / (fs/2));      % la banda 20 Hz-20 kHz deja fuera 20-22.05 kHz
fallos = fallos + comprobar(abs(R.dbfs_sin_pond - esp_lin) < 0.15, sprintf('ruido sin ponderar = %.2f dBFS (esperado %.2f, +-0.15)', R.dbfs_sin_pond, esp_lin));

fprintf('\n--- p7_ponderacion ---\n');
fallos = fallos + comprobar(abs(p7_ponderacion(1000, 'A')) < 0.05 && abs(p7_ponderacion(1000, 'C')) < 0.05, 'A y C valen 0 dB en 1 kHz');
fallos = fallos + comprobar(abs(p7_ponderacion(100, 'A') + 19.1) < 0.1, 'A(100 Hz) = -19.1 dB');
fallos = fallos + comprobar(abs(p7_ponderacion(8000, 'A') + 1.1) < 0.1, 'A(8 kHz) = -1.1 dB');

if fallos == 0
    fprintf('\nTodas las pruebas pasaron (0 fallos)\n');
else
    error('p7cd_autoprueba: %d prueba(s) fallaron', fallos);
end
end

function f = comprobar(cond, texto)
if cond, fprintf('  OK    %s\n', texto); f = 0;
else,    fprintf('  FALLA %s\n', texto); f = 1; end
end
