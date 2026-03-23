function setup_project()
    clc;
    fprintf('--------------------------------------------------\n');
    fprintf(' EMS PROJECT SETUP \n');
    fprintf('--------------------------------------------------\n');
    
    root_folder = fileparts(mfilename('fullpath'));
    addpath(root_folder);

    % 1. Aggiunta Librerie Sorgenti (Core, Control, Utils, Tests)
    srcPath = fullfile(root_folder, 'src');
    if exist(srcPath, 'dir')
        addpath(genpath(srcPath));
        fprintf(' [OK] Librerie caricate: src/*\n');
    else
        warning('Cartella "src" non trovata!');
        mkdir(srcPath); % La creo per sicurezza
    end

    % 2. Gestione Cartella Agenti (CORRETTO: 'agents', non 'saved_agents')
    agentsPath = fullfile(root_folder, 'agents'); 
    if ~exist(agentsPath, 'dir'), mkdir(agentsPath); end
    addpath(agentsPath);
    
    cpPath = fullfile(agentsPath, 'checkpoints');
    if ~exist(cpPath, 'dir'), mkdir(cpPath); end
    
    fprintf(' [OK] Cartella Agenti: agents/\n');
    fprintf('--------------------------------------------------\n');
    fprintf(' Ambiente pronto. Lancia "main_launcher"\n');
    fprintf('--------------------------------------------------\n');
end