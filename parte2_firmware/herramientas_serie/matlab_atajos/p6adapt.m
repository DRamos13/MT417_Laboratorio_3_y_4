function p6adapt()
%P6ADAPT Prepara en datos\ los resultados de la Parte I (repo de Daniel) con el formato que esperan
%   p13e_compresor_wavelet.m: struct con nombres, tasas, efect (kbit/s efectivos), snr, snrseg, nmr.
r = 'C:\MT417\repo_daniel\datos';
d = 'C:\MT417\MT417_Laboratorio_3\datos';
A = load(fullfile(r, 'resultados', 'P6_calidad', 'p6a_resultados.mat'), 'senales', 'tasas', 'tab');
B = load(fullfile(r, 'resultados', 'P6_calidad', 'p6b_resultados.mat'), 'M');
nombres = cellstr(A.senales); tasas = double(A.tasas(:)');
efect = A.tab(:, :, 3); snr = B.M(:, :, 1); snrseg = B.M(:, :, 2); nmr = B.M(:, :, 3); pctNMR = B.M(:, :, 4); %#ok<NASGU>
fuente = 'Parte I (D. Ramos), repo MT417_Laboratorio_3_y_4: p6a_resultados.mat y p6b_resultados.mat'; %#ok<NASGU>
save(fullfile(d, 'p6b_resultados.mat'), 'nombres', 'tasas', 'efect', 'snr', 'snrseg', 'nmr', 'pctNMR', 'fuente');
copyfile(fullfile(r, 'resultados', 'P1_banco_polifasico', 'mpeg_C512_validacion.mat'), d);
copyfile(fullfile(r, 'audio', 'musica_densa.wav'), d);
copyfile(fullfile(r, 'audio', 'transitorios.wav'), d);
copyfile(fullfile(r, 'referencias', '*.txt'), d);
fprintf('Preparado en datos\\: p6b_resultados.mat (adaptado), mpeg_C512_validacion.mat, musica_densa.wav, transitorios.wav\n');
disp(table(nombres(:), efect(:, 3), snr(:, 3), nmr(:, 3), 'VariableNames', {'senal', 'kbps_128', 'SNR_128', 'NMR_128'}));
end
