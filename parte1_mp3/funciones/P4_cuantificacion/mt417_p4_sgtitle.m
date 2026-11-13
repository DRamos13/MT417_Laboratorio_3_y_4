function mt417_p4_sgtitle(fig, texto)
% sgtitle existe desde R2018b; se protege por si se ejecuta en otro entorno.
set(0, 'CurrentFigure', fig);
if exist('sgtitle', 'file') || exist('sgtitle', 'builtin')
    sgtitle(texto);
else
    annotation('textbox', [0 0.95 1 0.05], 'String', texto, 'EdgeColor', 'none', ...
        'HorizontalAlignment', 'center', 'FontWeight', 'bold');
end
end
