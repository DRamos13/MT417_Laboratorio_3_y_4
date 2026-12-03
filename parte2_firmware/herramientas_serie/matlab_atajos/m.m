function m(n)
%M Atajo: ejecuta scripts de MATLAB del proyecto por numero (evita escribir rutas largas).
mat = 'C:\MT417\MT417_Laboratorio_3\parte2_firmware\matlab';
lista = {'p7b_respuesta_hpf', 'p7_validacion_hpf', 'p7c_auto', 'p7c_respuesta_relativa', ...
         'main_p13', 'p13c_bandas_niveles', 'p13d_donoho', 'p10f_lc3_opus', 'p13a_plano_tf', 'p13b_dwt_lifting', 'p10f_lc3_voz', 'p13e_compresor_wavelet'};
cd(mat);
fprintf('=== %s ===\n', lista{n});
diary(fullfile('C:\MT417\MT417_Laboratorio_3\datos', [lista{n} '_salida.txt']));
try
    evalin('base', lista{n});
catch e
    fprintf(2, 'ERROR: %s\n', getReport(e, 'basic'));
end
diary off;
cd('C:\MT417');
end
