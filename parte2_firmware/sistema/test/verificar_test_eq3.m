%% MT417 Lab 3-4: compara test/salida_test_eq3.txt (C + esp-dsp ansi) con MATLAB/Octave.
% Correr despues de compilar y ejecutar test/test_eq3.c (desde cualquier carpeta).
% Usa mt417_rbj, mt417_ecualizador y mt417_limitador de parte2_firmware/matlab.
aqui = fileparts(mfilename('fullpath'));               % .../sistema/test
sistema = fileparts(aqui);
addpath(fullfile(sistema, '..', 'matlab'));
txt = fileread(fullfile(aqui, 'salida_test_eq3.txt'));
lin = regexp(txt, '[^\n]+', 'match');
V = struct();
for i = 1:numel(lin)
    p = strsplit(strtrim(lin{i}), ' ');
    V.(p{1}) = str2double(p(2:end));
end
fs = 44100; ok = true;
casos = {'lpf', 'lpf', 4000, 1/sqrt(2), 0; 'hpf', 'hpf', 100, 1/sqrt(2), 0; 'notch', 'notch', 60, 10, 0; 'bpf', 'bpf', 1000, 2, 0};
for k = 1:size(casos, 1)
    [b, a] = mt417_rbj(casos{k, 2}, casos{k, 3}, fs, casos{k, 4}, casos{k, 5});
    e = max(abs(V.(casos{k, 1}) - [b a(2:3)])); fprintf('%-34s error max %.2e\n', ['coef ' casos{k, 1}], e); ok = ok && e < 1e-6;
end
K = tan(pi*20/fs); aa = (1-K)/(1+K); g = (1+aa)/2;
e = max(abs(V.hpf1 - [g -g 0 -aa 0])); fprintf('%-34s error max %.2e\n', 'coef hpf1 (P7)', e); ok = ok && e < 1e-6;
fprintf('%-34s %d (debe ser 1)\n', 'high-shelf 8 kHz con fs 16 kHz', V.desplazada16k); ok = ok && V.desplazada16k == 1;
sos = mt417_ecualizador([9 -6 6], fs);
e = max(max(abs([V.eq1; V.eq2; V.eq3] - sos(:, [1 2 3 5 6])))); fprintf('%-34s error max %.2e\n', 'coef EQ [9 -6 6]', e); ok = ok && e < 1e-6;
f = logspace(log10(20), log10(0.49*fs), 4000);
gm = max(20*log10(abs(mt417_resp(sos, [], f, fs))));
fprintf('%-34s C %.3f dB | MATLAB %.3f dB\n', 'max|H| EQ [9 -6 6]', V.gmax_db, gm); ok = ok && abs(V.gmax_db - gm) < 0.05;
sos12 = mt417_ecualizador([12 12 12], fs); gm12 = max(20*log10(abs(mt417_resp(sos12, [], f, fs))));
fprintf('%-34s C %.3f dB | MATLAB %.3f dB\n', 'max|H| EQ [12 12 12]', V.gmax12_db, gm12); ok = ok && abs(V.gmax12_db - gm12) < 0.05;
x = V.x(:); yref = x; for k = 1:3, yref = filter(sos(k,1:3), sos(k,4:6), yref); end
e = max(abs(V.y_eq(:) - yref)) / max(abs(yref)); fprintf('%-34s error relativo %.2e\n', 'EQ esp-dsp ansi vs filter()', e); ok = ok && e < 1e-4;
S = load(fullfile(sistema, '..', '..', 'datos', 'p8d_fir_biquad.mat'));
e = max(abs(V.y_bq(:) - filter(S.bI, S.aI, x))) / max(abs(x)); fprintf('%-34s error relativo %.2e\n', 'biquad P8(d) esp-dsp vs filter()', e); ok = ok && e < 1e-4;
e = max(abs(V.y_fir(:) - filter(S.h, 1, x))) / max(abs(x)); fprintf('%-34s error relativo %.2e\n', 'FIR P8(d) esp-dsp vs filter()', e); ok = ok && e < 1e-4;
zl = mt417_limitador(V.z(:), 10^(-1/20), exp(-1/(0.05*fs)));
e = max(abs(V.z_lim(:) - zl)); fprintf('%-34s error max %.2e (pico %.3f <= %.3f)\n', 'limitador C vs MATLAB', e, max(abs(V.z_lim)), 10^(-1/20)); ok = ok && e < 1e-4;
if ok, disp('VERIFICACION: todo coincide con MATLAB'); else, error('VERIFICACION: hay diferencias'); end
