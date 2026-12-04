function p6d_escucha_gui(oyente, modo)
% P6D_ESCUCHA_GUI  Prueba de escucha MUSHRA simplificada con ventana (Problema 6(d)), para UN oyente.
% Autor: Daniel Ramos
%   p6d_escucha_gui('Ana')            prueba corta (por defecto): musica densa, 4 estimulos, ~3 min
%   p6d_escucha_gui('Ana', 'completa') 2 fragmentos x 6 estimulos (incluye LAME), ~10 min
%   (antes, una sola vez: p6d_escucha_preparar)
%
% Corta:    fragmento musica_densa (5 s); referencia oculta, ancla de 3.5 kHz, propio_64 y propio_128.
%           Resultados en datos/resultados/P6_calidad/escucha/resultados_corta/<oyente>.csv
% Completa: los 2 fragmentos y las 6 condiciones; resultados en escucha/resultados/<oyente>.csv
% Los dos usan el formato que lee p6d_escucha_analisis (oyente,fragmento,condicion,puntaje).
%
% Por fragmento: un boton "Referencia" (la original) y los estimulos A, B, ... en orden aleatorio. Uno de
% ellos es la misma referencia (oculta); el oyente no sabe cual es cual.
% Escala: 0-20 mala, 20-40 pobre, 40-60 regular, 60-80 buena, 80-100 excelente.
% El boton "Siguiente" se habilita cuando se escucharon y puntuaron todos.
% Requiere MATLAB R2021a o superior (uifigure, audioplayer). Usar audifonos y un lugar silencioso.

if nargin < 2 || isempty(modo), modo = 'corta'; end
modo = validatestring(modo, {'corta', 'completa'});
if nargin < 1 || isempty(oyente)
    a = inputdlg('Nombre u identificador del oyente:', 'Prueba de escucha', 1);
    if isempty(a) || isempty(strtrim(a{1})), return; end
    oyente = strtrim(a{1});
end

%% Datos
raiz = fileparts(mfilename('fullpath'));
while ~exist(fullfile(raiz, 'datos'), 'dir')
    padre = fileparts(raiz);
    if strcmp(padre, raiz), error('No se encontro la carpeta datos/'); end
    raiz = padre;
end
rutaE = fullfile(raiz, 'datos', 'resultados', 'P6_calidad', 'escucha');
if ~exist(fullfile(rutaE, 'estimulos.mat'), 'file'), error('Falta estimulos.mat: ejecutar antes p6d_escucha_preparar.'); end
S = load(fullfile(rutaE, 'estimulos.mat'));  E = S.E;  cond = S.condiciones;  FS = S.FS;
if strcmp(modo, 'corta')
    E = E(strcmp({E.fragmento}, 'musica_densa'));
    selC = find(ismember(cond, {'ref_oculta', 'ancla_3k5', 'propio_64', 'propio_128'}));
    rutaR = fullfile(rutaE, 'resultados_corta');
else
    selC = 1:numel(cond);
    rutaR = fullfile(rutaE, 'resultados');
end
nC = numel(selC);
if ~exist(rutaR, 'dir'), mkdir(rutaR); end
rng('shuffle');  orden = randperm(numel(E));
archivo = fullfile(rutaR, [regexprep(oyente, '[^A-Za-z0-9_-]', '_') '.csv']);
filas = {};                       % se escribe el CSV al terminar todos los fragmentos

%% Estado
iFrag = 0;  perm = [];  escuchado = false(1, nC);  tocado = false(1, nC);  reprod = [];
letras = 'ABCDEFGH';  letras = letras(1:nC);

%% Ventana
alto = 230 + 50*nC;
fig = uifigure('Name', sprintf('Prueba de escucha - %s', oyente), 'Position', [100 100 760 alto], ...
               'CloseRequestFcn', @cerrar);
lblTitulo = uilabel(fig, 'Position', [20 alto-40 720 28], 'FontSize', 16, 'FontWeight', 'bold');
uilabel(fig, 'Position', [20 alto-95 720 50], 'WordWrap', 'on', 'Text', ...
    ['Escuche la Referencia y luego cada estimulo completo. Puntue cuanto se parece cada uno a la Referencia ' ...
     '(100 = igual, no se nota diferencia). Uno de los estimulos ES la referencia y deberia recibir 100. ' ...
     'Puede escucharlos todas las veces que quiera.']);
yRef = alto - 135;
uibutton(fig, 'Text', '▶ Referencia', 'Position', [20 yRef 140 32], 'FontWeight', 'bold', ...
         'ButtonPushedFcn', @(~,~) tocar(0));
uibutton(fig, 'Text', '■ Detener', 'Position', [170 yRef 100 32], 'ButtonPushedFcn', @(~,~) detener());
uilabel(fig, 'Position', [300 yRef+5 440 22], 'FontColor', [0.4 0.4 0.4], ...
        'Text', '0-20 mala | 20-40 pobre | 40-60 regular | 60-80 buena | 80-100 excelente');
btn = gobjects(1, nC);  sld = gobjects(1, nC);  val = gobjects(1, nC);
for k = 1:nC
    y = yRef - 50*k;
    btn(k) = uibutton(fig, 'Text', sprintf('▶ %s', letras(k)), 'Position', [20 y 80 32], ...
                      'ButtonPushedFcn', @(~,~) tocar(k));
    sld(k) = uislider(fig, 'Position', [130 y+16 520 3], 'Limits', [0 100], 'Value', 50, ...
                      'MajorTicks', 0:20:100, 'ValueChangingFcn', @(~,ev) moviendo(k, ev.Value), ...
                      'ValueChangedFcn', @(s,~) movido(k, s.Value));
    val(k) = uilabel(fig, 'Position', [670 y+4 70 24], 'FontSize', 14, 'Text', '—');
end
btnSig = uibutton(fig, 'Text', 'Siguiente ▸', 'Position', [600 15 140 34], 'FontWeight', 'bold', ...
                  'Enable', 'off', 'ButtonPushedFcn', @(~,~) siguiente());
lblEstado = uilabel(fig, 'Position', [20 20 560 24], 'FontColor', [0.6 0.2 0.1]);

siguiente();   % muestra el primer fragmento

%% Funciones anidadas
    function mostrar()
        perm = randperm(nC);  escuchado(:) = false;  tocado(:) = false;
        lblTitulo.Text = sprintf('Fragmento %d de %d', iFrag, numel(orden));
        for j = 1:nC, sld(j).Value = 50; val(j).Text = '—'; end
        actualizar();
    end
    function tocar(k)
        detener();
        X = E(orden(iFrag)).x;
        if k == 0, y = X(:, 1); else, y = X(:, selC(perm(k))); escuchado(k) = true; end
        reprod = audioplayer(y, FS);  play(reprod);
        actualizar();
    end
    function detener()
        if ~isempty(reprod) && isplaying(reprod), stop(reprod); end
    end
    function moviendo(k, v)
        val(k).Text = sprintf('%d', round(v));
    end
    function movido(k, v)
        sld(k).Value = round(v);  val(k).Text = sprintf('%d', round(v));  tocado(k) = true;
        actualizar();
    end
    function actualizar()
        falta = {};
        if ~all(escuchado), falta{end+1} = sprintf('escuchar %s', letras(~escuchado)); end
        if ~all(tocado),    falta{end+1} = sprintf('puntuar %s', letras(~tocado)); end
        if isempty(falta)
            lblEstado.Text = 'Listo: puede continuar.';  btnSig.Enable = 'on';
        else
            lblEstado.Text = ['Falta: ' strjoin(falta, '; ')];  btnSig.Enable = 'off';
        end
    end
    function siguiente()
        detener();
        if iFrag > 0                                  % guarda las respuestas del fragmento actual
            f = orden(iFrag);
            for j = 1:nC
                filas(end+1, :) = {oyente, E(f).fragmento, cond{selC(perm(j))}, round(sld(j).Value)}; %#ok<AGROW>
            end
        end
        if iFrag == numel(orden)
            escribir();  delete(fig);  return;
        end
        iFrag = iFrag + 1;  mostrar();
    end
    function escribir()
        fid = fopen(archivo, 'w');
        fprintf(fid, 'oyente,fragmento,condicion,puntaje\n');
        for j = 1:size(filas, 1), fprintf(fid, '%s,%s,%s,%g\n', filas{j, :}); end
        fclose(fid);
        fprintf('Gracias, %s. Resultados guardados en %s\n', oyente, archivo);
        msgbox(sprintf('Gracias, %s. La prueba termino.', oyente), 'Prueba de escucha');
    end
    function cerrar(~, ~)
        detener();
        if isvalid(fig)
            r = uiconfirm(fig, 'La prueba no termino y no se guardara nada. ¿Cerrar de todos modos?', ...
                          'Cerrar', 'Options', {'Cerrar', 'Seguir'}, 'DefaultOption', 2);
            if strcmp(r, 'Seguir'), return; end
        end
        delete(fig);
    end
end
