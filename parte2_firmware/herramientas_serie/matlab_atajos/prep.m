function prep()
%PREP Genera musica_densa.wav y transitorios.wav (EBU SQAM) en datos/, que necesitan los scripts de P13.
f = 'C:\MT417\MT417_Laboratorio_3\_fuentes_audio';
addpath('C:\MT417\MT417_Laboratorio_3\parte1_mp3');
preparar_audio_l3(fullfile(f, '69.flac'), 'musica_densa', 0, 8, 'EBU SQAM pista 69 (ABBA), uso I+D no comercial', 'LR');
preparar_audio_l3(fullfile(f, '27.flac'), 'transitorios', 0, 8, 'EBU SQAM pista 27 (Castanets), uso I+D no comercial', 'L');
copyfile('C:\MT417\MT417_Laboratorio_3\datos\P08\p8a_filtros.mat', 'C:\MT417\MT417_Laboratorio_3\datos\p8a_filtros.mat');
fprintf('Listo: musica_densa.wav, transitorios.wav y p8a_filtros.mat en datos/\n');
end
