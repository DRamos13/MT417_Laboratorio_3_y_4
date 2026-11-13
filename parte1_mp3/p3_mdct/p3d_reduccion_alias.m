%% MT417 - Problema 3(d): mariposas de reduccion de alias
% Autor: Daniel Ramos
% (1) Cada mariposa es la rotacion R = [cs ca; -ca cs] con cs = 1/sqrt(1+c^2), ca = c/sqrt(1+c^2):
%     cs^2 + ca^2 = 1, det R = 1, R' R = I. El decodificador aplica R' = R^-1 (signos opuestos en
%     los terminos cruzados). Se comprueba numericamente, sin estructura especial de xr.
% (2) Respuesta de la cascada polifasico -> MDCT (-> mariposas) para un tono que barre la
%     frontera entre las subbandas 3 y 4 (4 x 689.06 = 2756.25 Hz), con y sin mariposas.
% Los valores de las mariposas ya se compararon con el bucle de dist10 en p3c_mdct_hibrida.m.
clc; clear; close all;

rutaScript = fileparts(mfilename('fullpath'));
if isempty(rutaScript), rutaScript = pwd; end
raiz = rutaScript;                      % sube hasta la carpeta que contiene datos/
while ~exist(fullfile(raiz,'datos'),'dir') && ~strcmp(raiz, fileparts(raiz))
    raiz = fileparts(raiz);
end
addpath(genpath(fullfile(raiz,'parte1_mp3','funciones')));   % incluye las subcarpetas por problema
rutaDatos = fullfile(raiz,'datos');
rutaRes   = fullfile(rutaDatos,'resultados','P3_mdct');
if ~exist(rutaRes,'dir'), mkdir(rutaRes); end
fs = 44100;

%% 1. Las mariposas son rotaciones
c  = [-0.6 -0.535 -0.33 -0.185 -0.095 -0.041 -0.0142 -0.0037];     % tabla B.9
cs = 1 ./ sqrt(1 + c.^2);   ca = c ./ sqrt(1 + c.^2);
errOrt = 0;  errDet = 0;  errNorma = 0;
for i = 1:8
    Rm = [cs(i) ca(i); -ca(i) cs(i)];
    errOrt   = max(errOrt, norm(Rm.'*Rm - eye(2)));
    errDet   = max(errDet, abs(det(Rm) - 1));
    errNorma = max(errNorma, abs(cs(i)^2 + ca(i)^2 - 1));
end
fprintf('===== MT417 - PROBLEMA 3(d): REDUCCION DE ALIAS =====\n');
fprintf('   i      c_i        cs_i       ca_i     angulo (grados)\n');
for i = 1:8
    fprintf('  %2d  %9.4f  %9.6f  %9.6f  %9.3f\n', i-1, c(i), cs(i), ca(i), atan2d(-ca(i), cs(i)));
end
fprintf('max |R''R - I| = %.1e,  max |det R - 1| = %.1e,  max |cs^2+ca^2-1| = %.1e\n', ...
    errOrt, errDet, errNorma);
assert(errOrt < 1e-14 && errDet < 1e-14 && errNorma < 1e-14);

rng(417);
xr = randn(18,32);
ida = mt417_antialias(xr, 0, false);
vuelta = mt417_antialias(ida, 0, true);
errIV = max(abs(vuelta(:) - xr(:)));
dEner = abs(sum(ida(:).^2) - sum(xr(:).^2)) / sum(xr(:).^2);
fprintf('Codificador + decodificador (R seguida de R''): error max = %.1e\n', errIV);
fprintf('Variacion relativa de energia con las mariposas: %.1e (la rotacion conserva la energia)\n', dEner);
assert(errIV < 1e-14 && dEner < 1e-14);
% En bloque corto no se aplican (sin cambios)
assert(isequal(mt417_antialias(xr, 2, false), xr));
mix = mt417_antialias(xr, 2, false, true);
nCamb = sum(any(mix ~= xr, 1));
fprintf('Bloque corto: sin mariposas; bloque mixto: solo cambian %d subbandas (0 y 1)\n', nCamb);
assert(nCamb == 2);

%% 2. Tono que barre la frontera entre las subbandas 3 y 4
D = load(fullfile(rutaRes,'..','P1_banco_polifasico','mpeg_C512_validacion.mat'), 'C');
C = D.C(:);
fB = 4 * fs/64;                                % 2756.25 Hz
fv = linspace(fB - 300, fB + 300, 61);
nG = 10;
E0 = zeros(576, numel(fv));  E1 = zeros(576, numel(fv));
sb = 3;                                        % subbanda 3 (0-based), columna 4
for q = 1:numel(fv)
    t = (0:nG*576-1)';
    x = 0.5 * sin(2*pi*fv(q)*t/fs);
    estA = [];  S4 = zeros(18,32,2);
    for g = 1:nG
        [Sg, estA] = mt417_polyphase_analysis(x((g-1)*576+(1:576)), C, estA);
        if g == nG-1, S4(:,:,1) = Sg; end
        if g == nG,   S4(:,:,2) = Sg; end
    end
    sgn = ones(18,32);  sgn(2:2:18, 2:2:32) = -1;
    stH.prev = S4(:,:,1) .* sgn;
    [xr0, ~] = mt417_mdct_hibrida(S4(:,:,2), 0, stH);
    xr1 = mt417_antialias(xr0, 0, false);
    E0(:,q) = xr0(:).^2;  E1(:,q) = xr1(:).^2;
end

% Fuga hacia la subbanda 4 (lineas 0..7) cuando el tono esta dentro de la subbanda 3
dentro = fv < fB - 20;                         % tono claramente en la subbanda 3
iS3 = sb*18 + (0:17);   iS4cerca = 4*18 + (0:7);
fuga = @(E) 10*log10(sum(E(iS4cerca+1, dentro), 1) ./ sum(E(iS3+1, dentro), 1));
f0 = fuga(E0);  f1 = fuga(E1);
fprintf('\nTono dentro de la subbanda 3 (f < %.0f Hz): energia en las lineas 0..7 de la subbanda 4,\n', fB-20);
fprintf('relativa a la subbanda 3 (dB):\n');
fprintf('   sin mariposas: media %.1f, peor caso %.1f\n', mean(f0), max(f0));
fprintf('   con mariposas: media %.1f, peor caso %.1f\n', mean(f1), max(f1));
fprintf('   mejora media: %.1f dB, peor caso: %.1f dB\n', mean(f0 - f1), max(f0) - max(f1));
assert(mean(f0 - f1) > 3, 'Las mariposas deberian reducir la fuga.');

%% 3. Figuras
fig1 = figure('Name','P3(d) - barrido de la frontera','Position',[40 40 1100 800]);
lin = (sb*18 - 8) : (4*18 + 25);               % lineas alrededor de la frontera
subplot(2,2,1);
imagesc(fv, lin, 10*log10(E0(lin+1,:) + eps)); axis xy; colorbar; caxis([-60 max(10*log10(E0(:)))]);
xlabel('Frecuencia del tono (Hz)'); ylabel('Linea MDCT'); title('Sin mariposas (dB)');
hold on; plot([fB fB], [lin(1) lin(end)], 'w--');
subplot(2,2,2);
imagesc(fv, lin, 10*log10(E1(lin+1,:) + eps)); axis xy; colorbar; caxis([-60 max(10*log10(E0(:)))]);
xlabel('Frecuencia del tono (Hz)'); ylabel('Linea MDCT'); title('Con mariposas (dB)');
hold on; plot([fB fB], [lin(1) lin(end)], 'w--');
subplot(2,2,3);
plot(fv(dentro), f0, 'r-o', 'MarkerSize', 3); hold on; plot(fv(dentro), f1, 'b-o', 'MarkerSize', 3);
grid on; xlabel('Frecuencia del tono (Hz)'); ylabel('dB');
title('Fuga hacia las lineas 0..7 de la subbanda 4'); legend({'sin mariposas','con mariposas'}, 'Location','best');
subplot(2,2,4);
bar(0:7, [cs; ca].'); grid on; xlabel('i'); ylabel('Valor');
title('Coeficientes cs_i y ca_i'); legend({'cs','ca'}, 'Location','southeast');
saveas(fig1, fullfile(rutaRes,'p3d_barrido_frontera.png'));
save(fullfile(rutaRes,'p3d_resultados.mat'), 'fv','f0','f1','fB','c','cs','ca','errOrt','errIV');
fprintf('\nP3(d) COMPLETADO (falta tu demostracion escrita de la ortogonalidad)\n');
