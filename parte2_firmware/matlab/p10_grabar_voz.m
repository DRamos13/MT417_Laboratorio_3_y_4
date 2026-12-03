function p10_grabar_voz(nombre, segundos)
%P10_GRABAR_VOZ Graba voz con el microfono de la LAPTOP para el P10(b) (rho1 de la voz). No usa el ESP32.
%   p10_grabar_voz                     graba 8 s y guarda datos/voz_laptop.wav (44.1 kHz, mono, 16 bits)
%   p10_grabar_voz('voz_gianpiero', 10)  otro nombre (debe empezar con "voz") y otra duracion
%   Luego correr p10b_ganancia_prediccion: toma todos los datos/voz*.wav.
%   Usa audiorecorder (MATLAB base, sin toolboxes). Hablar normal a ~30 cm, en un cuarto silencioso.
%   Mas adelante se puede repetir con el INMP441 (comando captura del firmware) para comparar microfonos.
if nargin < 1 || isempty(nombre), nombre = 'voz_laptop'; end
if nargin < 2 || isempty(segundos), segundos = 8; end
assert(strncmpi(nombre, 'voz', 3), 'El nombre debe empezar con "voz" para que p10b lo encuentre');
[~, rutaDatos] = mt417_raiz();
fs = 44100;
r = audiorecorder(fs, 16, 1);
fprintf('Grabando %g s en 3...', segundos); pause(1); fprintf(' 2...'); pause(1); fprintf(' 1...'); pause(1);
fprintf(' HABLA AHORA\n');
recordblocking(r, segundos);
x = getaudiodata(r, 'double');
pico = max(abs(x));
fprintf('Listo. Pico = %.1f dBFS, RMS = %.1f dBFS\n', 20*log10(max(pico, 1e-9)), 20*log10(max(sqrt(mean(x.^2)), 1e-9)));
if pico < 0.01, warning('La grabacion esta casi en silencio: revisar el microfono elegido en Windows'); end
if pico > 0.99, warning('La grabacion satura: hablar mas lejos o bajar la ganancia del microfono'); end
archivo = fullfile(rutaDatos, [nombre '.wav']);
audiowrite(archivo, x, fs, 'BitsPerSample', 16);
fprintf('Guardado: %s\n', archivo);
end
