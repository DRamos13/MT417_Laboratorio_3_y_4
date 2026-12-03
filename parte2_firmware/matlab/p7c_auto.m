function p7c_auto(frecuencias, amplitud)
%P7C_AUTO P7(c) automatico: para cada frecuencia emite un tono por el parlante del PC y captura 5 s del
%   INMP441 (fuente 'hpf') por COM8. Guarda datos/p7_captura_tono_<f>Hz.mat, como p7_captura_serial.m,
%   para que p7c_respuesta_relativa.m los analice. El volumen del PC y la posicion del microfono deben
%   quedar fijos durante todo el barrido.
if nargin < 1 || isempty(frecuencias), frecuencias = [100 200 500 1000 2000 4000 8000]; end
if nargin < 2, amplitud = 0.3; end
rutaScript = fileparts(mfilename('fullpath'));
rutaDatos = fullfile(fileparts(fileparts(rutaScript)), 'datos');
s = serialport("COM8", 921600, "Timeout", 10); configureTerminator(s, "LF");
limpiar = onCleanup(@() delete(s));
pause(2.5); flush(s); writeline(s, "silencio"); pause(0.3); flush(s);
fsa = 48000;
for f = frecuencias
    t = (0:round(9*fsa)-1)'/fsa;
    y = amplitud * sin(2*pi*f*t);
    r = round(0.02*fsa); v = 0.5 - 0.5*cos(pi*(0:r-1)'/r); y(1:r) = y(1:r).*v; y(end-r+1:end) = y(end-r+1:end).*flipud(v);
    ap = audioplayer(y, fsa); play(ap); pause(1.5);
    flush(s); writeline(s, "captura 5 hpf");
    [x, info] = p7_recibir_captura(@() readline(s), @(n) read(s, n, "uint8"));
    stop(ap);
    fs = info.fs; etiqueta = sprintf('tono_%dHz', f);
    save(fullfile(rutaDatos, sprintf('p7_captura_%s.mat', etiqueta)), 'x', 'info', 'fs', 'etiqueta');
    fprintf('%5d Hz: %d bloques, RMS %.1f dBFS\n', f, info.nbloques, 20*log10(sqrt(mean(x(:).^2))));
    pause(0.5);
end
fprintf('Barrido terminado. Ahora: R = p7c_respuesta_relativa;\n');
end
