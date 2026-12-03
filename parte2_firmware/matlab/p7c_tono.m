function p7c_tono(varargin)
%P7C_TONO Emite tonos de referencia por el parlante del PC y registra el SPL medido (P7(c)).
%   El tono sigue sonando mientras usas MATLAB para otra cosa (por ejemplo, p7_captura_serial).
%
%   p7c_tono(1000)              empieza un tono de 1000 Hz (dura 60 s o hasta 'parar')
%   p7c_tono('spl', 71.5)       registra el SPL que marca la app para el tono actual (dB)
%   p7c_tono('parar')           detiene el tono
%   p7c_tono('ponderacion','A') ponderacion de la app: 'A', 'C' o 'Z' (por defecto 'A')
%   p7c_tono('amplitud', 0.3)   amplitud pico del tono, 0..1 (por defecto 0.3)
%   p7c_tono('estado')          muestra la configuracion
%
%   Flujo por cada frecuencia (100, 200, 500, 1000, 2000, 4000, 8000 Hz):
%     1) p7c_tono(1000)
%     2) mira la app de sonometro en la posicion del microfono y escribe  p7c_tono('spl', valor)
%     3) captura con p7_captura_serial.m, etiqueta  tono_1000Hz   (5 s, fuente 'hpf')
%     4) p7c_tono('parar')
%   Cada registro se agrega a datos/p7c_spl_medido.csv (f_Hz, SPL_dB, ponderacion).
%   Mantener fijos el volumen del PC y la distancia parlante-microfono en toda la serie.
%   Compatible con MATLAB R2021a.
persistent reproductor f_actual pond amp
if isempty(pond), pond = 'A'; end
if isempty(amp),  amp = 0.3;  end
rutaDatos = fullfile(fileparts(fileparts(fileparts(mfilename('fullpath')))), 'datos');

if nargin == 0, varargin = {'estado'}; end
a1 = varargin{1};
if isnumeric(a1)
    f = a1;
    assert(isscalar(f) && f >= 20 && f <= 18000, 'La frecuencia debe estar entre 20 y 18000 Hz');
    detener(reproductor);
    fsa = 48000;
    t = (0:round(60*fsa)-1)' / fsa;
    y = amp * sin(2*pi*f*t);
    rampa = min(1, t / 0.05);                       % entrada suave de 50 ms (sin chasquido)
    y = y .* rampa;
    reproductor = audioplayer(y, fsa);
    play(reproductor);
    f_actual = f;
    fprintf('Tono de %g Hz sonando (amplitud %.2f). Mide el SPL y registralo con p7c_tono(''spl'', valor)\n', f, amp);
    return
end
switch lower(a1)
    case 'spl'
        assert(numel(varargin) >= 2 && isnumeric(varargin{2}) && isscalar(varargin{2}), ...
            'Uso: p7c_tono(''spl'', valor_en_dB)');
        assert(~isempty(f_actual), 'Primero inicia un tono: p7c_tono(1000)');
        spl = varargin{2};
        assert(spl > 20 && spl < 130, 'SPL fuera de rango razonable (20-130 dB): revisa el valor');
        if ~exist(rutaDatos, 'dir'), mkdir(rutaDatos); end
        archivo = fullfile(rutaDatos, 'p7c_spl_medido.csv');
        nuevo = exist(archivo, 'file') ~= 2;
        fid = fopen(archivo, 'a');
        if nuevo, fprintf(fid, 'f_Hz,SPL_dB,ponderacion\r\n'); end
        fprintf(fid, '%g,%.2f,%s\r\n', f_actual, spl, pond);
        fclose(fid);
        fprintf('Registrado: %g Hz, %.1f dB(%s) -> %s\n', f_actual, spl, pond, archivo);
    case 'parar'
        detener(reproductor);
        f_actual = [];
        disp('Tono detenido.');
    case 'ponderacion'
        p = upper(varargin{2});
        assert(any(strcmp(p, {'A', 'C', 'Z'})), 'La ponderacion debe ser A, C o Z');
        pond = p;  fprintf('Ponderacion de la app: %s\n', pond);
    case 'amplitud'
        v = varargin{2};
        assert(isnumeric(v) && isscalar(v) && v > 0 && v <= 1, 'La amplitud debe estar en (0, 1]');
        amp = v;  fprintf('Amplitud: %.2f\n', amp);
    case 'estado'
        fprintf('Ponderacion de la app: %s | amplitud: %.2f | tono actual: ', pond, amp);
        if isempty(f_actual), disp('ninguno'); else, fprintf('%g Hz\n', f_actual); end
    otherwise
        error('Comando "%s" no reconocido (ver help p7c_tono)', a1);
end
end

function detener(r)
if ~isempty(r)
    try, stop(r); catch, end
end
end
