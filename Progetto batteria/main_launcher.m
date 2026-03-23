%% MAIN LAUNCHER - EMS Battery Control Suite
% =========================================================================
% VERSIONE: CENTRALIZZATA (Single Source of Truth)
% =========================================================================
clear; clc; close all;
% Setup path
if isempty(which('BatteryModel')), addpath(genpath('src')); end
%% 1. CONFIGURAZIONE GLOBALE
% --- A. Simulazione Generale ---
Cfg.HorizonHours    = 24 * 7;    
Cfg.StepMinutes     = 30;        
Cfg.Season          = 'winter';  
Cfg.Seed            = 12345;     

% --- B. Batteria (Fisica LFP - Standard Residenziale) ---
Cfg.Batt.E_nom      = 4.8;       % 2 Moduli da 2.4 kWh (Taglia classica)
Cfg.Batt.P_max      = 3.0;       % Inverter 3kW (Carica/Scarica più veloce)
Cfg.Batt.R0         = 0.03;      % Resistenza interna equivalente (pacco più grosso)
Cfg.Batt.R1         = 0.005;     
Cfg.Batt.C1         = 2000;      
Cfg.Batt.V_nom      = 48;        
Cfg.Batt.V_min      = 42;        
Cfg.Batt.V_max      = 54;        
Cfg.Batt.eta_ch     = 0.96;      
Cfg.Batt.eta_dis    = 0.96;      
Cfg.Batt.SoC_min    = 0.10;      
Cfg.Batt.SoC_max    = 0.95;      
Cfg.Batt.P_STC      = 3.5;       % IMPIANTO DA 3.5 kWp (Realistico per una casa)

% --- C. Economia ---
Cfg.Cost.Buy        = 0.30;      
Cfg.Cost.Sell       = 0.08;      

% --- D. Degrado (LFP - Costo Reale) ---
Cfg.Deg.kz_cyc      = 3.0;       
Cfg.Deg.w_penalty   = 1500.00;    % Calibrato su costo rimpiazzo reale (~2000€ / 20% vita)
Cfg.Deg.gamma       = 1.5e-5;    
Cfg.Deg.k_cal0      = 0.5;       
Cfg.Deg.Ea_cal      = 3.0e4;     
Cfg.Deg.beta_cyc    = 1.1;       
Cfg.Deg.beta_soc    = 1.25;       

% --- E. Carico (Famiglia Standard) ---
Cfg.Load.scale              = 0.60;  % Consumo annuo ~3000-3500 kWh (Media famigliare)
Cfg.Load.noise              = 0.30;      
Cfg.Load.ar_a               = 0.9; 
Cfg.Load.trend_kW_per_day   = 0; 
Cfg.Load.season_amp         = 1; 
Cfg.Load.weekend_boost      = 0.15; 
Cfg.Load.weekday_penalty    = 0.0; 
Cfg.Load.daily_var_amp      = 0.20; 
Cfg.Load.daily_var_period_h = 6;

% --- F. Parametri MPC ---
Cfg.MPC.HorizonBaseHours = 6;    
Cfg.MPC.HorizonLongHours = 24;   
Cfg.MPC.MorningWindow    = [5, 9];   
Cfg.MPC.EveningWindow    = [17, 21]; 

% --- G. Parametri Training RL ---
Cfg.RL.NoiseStd        = 0.50;
Cfg.RL.EpisodeDuration = 720;     
Cfg.RL.MaxEpisodes     = 10000;   
Cfg.RL.StopValue       = 150;    
Cfg.RL.LearnRateActor  = 1e-4;   
Cfg.RL.LearnRateCritic = 1e-3;   

% --- H. PARAMETRI DI CONTROLLO FINE ---
% Normalizzazione (Per RL Reset, Step e Test)
Cfg.Norm.LoadRef    = 3.0;       
Cfg.Norm.PV         = 3.5;      

% Pesi Interni MPC (Per run_mpc)
Cfg.Ctrl.MPC_w_term = 0.5;       % Vincolo rilassato
Cfg.Ctrl.MPC_soc_term = 0.50;    
Cfg.Ctrl.MPC_w_soc  = 0.05;      % Peso basso per permettere cicli ampi
Cfg.Ctrl.MPC_soc_ref = 0.50;     

% Pesi Barriera MPC (Muro Virtuale 10%-95%)
Cfg.Ctrl.MPC_Bar_Pen  = 1000;    % Penalità base se viola i limiti (Soft Constraint)
Cfg.Ctrl.MPC_Bar_Quad = 1e5;     % Penalità quadratica (Quanto è duro il muro)
% Pesi Interni RL (Per myStepFunction)
Cfg.Ctrl.RL_SoC_Pen = 1000.00;      

%% 2. MENU INTERATTIVO
while true
    clc;
    fprintf('=== EMS CONTROL SUITE (CENTRALIZED) ===\n');
    
    % Protezione visualizzazione
    n_val = 0; w_val = 0;
    if isfield(Cfg,'Norm'), n_val = Cfg.Norm.LoadRef; end
    if isfield(Cfg,'Deg'), w_val = Cfg.Deg.w_penalty; end
    
    fprintf('Season: %s | Load Norm: %.1f kW | w_deg: %.1f\n', Cfg.Season, n_val, w_val);
    fprintf('---------------------------------------------------------\n');
    fprintf(' [1] Visualizza Scenari\n');
    fprintf(' [2] Avvia Training RL (DDPG)\n');
    fprintf(' [3] Test Agente RL (Singolo)\n'); 
    fprintf(' [4] Esegui MPC (Benchmark Ottimo)\n');
    fprintf(' [5] Esegui GREEDY (Baseline)\n');
    fprintf(' [6] Analisi NO-BATT (Caso Base)\n');
    fprintf(' [7] Confronto Finale (Hub & Spoke)\n');
    fprintf(' [8] Modifica Rapida P_STC\n');
    fprintf(' [0] Esci\n');
    
    choice = input('>> ');
    try
        switch choice
            case 1, show_scenarios(Cfg);
            case 2, run_rl_training(Cfg); pause;
            case 3
                rootPath = fileparts(mfilename('fullpath')); 
                agentsPath = fullfile(rootPath, 'agents');
                fprintf('\nSelezione Agente...\n');
                [f,p]=uigetfile(fullfile(agentsPath,'*.mat'), 'Seleziona Agente');
                
                if isequal(f,0)
                    fprintf('Annullato.\n'); 
                else
                    fprintf('Caricamento %s...\n', f);
                    % Carichiamo in una struct per NON sovrascrivere Cfg locale
                    SavedData = load(fullfile(p,f));
                    
                    if isfield(SavedData, 'agent')
                        % Estraiamo solo ciò che serve (l'agente e le statistiche)
                        agentToTest = SavedData.agent;
                        st = []; 
                        if isfield(SavedData, 'trainingStats'), st = SavedData.trainingStats; end
                        
                        % Lanciamo il test usando il Cfg CORRENTE (quello del Main, non quello vecchio)
                        run_rl_test(Cfg, agentToTest, st, false);
                        
                        fprintf('\n------------------------------------------------\n');
                        fprintf(' TEST COMPLETATO. Premi un tasto per tornare al menu.\n');
                        fprintf('------------------------------------------------\n');
                    else
                        fprintf('ERRORE: Il file non contiene un oggetto "agent".\n'); 
                    end
                end
                pause;
            case 4, run_mpc(Cfg); pause;
            case 5, run_greedy(Cfg); pause;
            case 6, run_nobattery(Cfg); pause;
            case 7, compare_strategies(Cfg); pause;
            case 8
                while true
                    clc;
                    fprintf('=== CONFIGURAZIONE RAPIDA PARAMETRI ===\n');
                    fprintf('Attuale:\n');
                    fprintf('  Stagione:   %-10s (impatta PV e Temp)\n', Cfg.Season);
                    fprintf('  Durata:     %-10d ore (%.1f giorni)\n', Cfg.HorizonHours, Cfg.HorizonHours/24);
                    fprintf('  PV Power:   %-10.1f kWp\n', Cfg.Batt.P_STC);
                    fprintf('  Load Scale: %-10.2f (moltiplicatore)\n', Cfg.Load.scale);
                    fprintf('  Batt Cap:   %-10.1f kWh\n', Cfg.Batt.E_nom);
                    fprintf('---------------------------------------\n');
                    fprintf(' [1] Cambia Stagione (winter/spring/summer/autumn)\n');
                    fprintf(' [2] Cambia Durata (Ore)\n');
                    fprintf(' [3] Cambia Potenza PV (kW)\n');
                    fprintf(' [4] Cambia Scala Carico\n');
                    fprintf(' [5] Cambia Capacità Batteria (kWh)\n');
                    fprintf(' [0] Torna al Menu Principale\n');
                    
                    sub_ch = input('>> ');
                    
                    if isempty(sub_ch), continue; end
                    if sub_ch == 0, break; end
                    
                    try
                        switch sub_ch
                            case 1
                                str = input('Nuova Stagione (es. summer): ', 's');
                                if ~isempty(str), Cfg.Season = lower(str); end
                            case 2
                                val = input('Nuova Durata [ore]: ');
                                if ~isempty(val) && val > 0, Cfg.HorizonHours = val; end
                            case 3
                                val = input('Nuovo PV [kWp]: ');
                                if ~isempty(val) && val >= 0, Cfg.Batt.P_STC = val; end
                            case 4
                                val = input('Nuova Scala Carico: ');
                                if ~isempty(val) && val > 0, Cfg.Load.scale = val; end
                            case 5
                                val = input('Nuova Capacità [kWh]: ');
                                if ~isempty(val) && val > 0, Cfg.Batt.E_nom = val; end
                            otherwise
                                fprintf('Scelta non valida.\n'); pause(1);
                        end
                    catch
                        fprintf('Input non valido.\n'); pause(1);
                    end
                end
            case 0, return;
        end
    catch ME
        fprintf('\nERRORE: %s\nFile: %s Line: %d\n', ME.message, ME.stack(1).name, ME.stack(1).line); pause; 
    end
end

function show_scenarios(C)
    % 1. Data Generation
    [pv, ~] = buildWeatherProfiles('seasonal_random', C.HorizonHours, C.Season, C.Seed);
    ld = buildStochasticLoad(C.HorizonHours, C.Season, C.Seed+1, C.Load);
    
    % Limit visualization to 1 week (168h)
    hours_to_plot = min(168, C.HorizonHours);
    t = 0:0.5:hours_to_plot; 
    
    load_vec = ld(t);
    pv_vec   = C.Batt.P_STC * pv(t);

    % 2. Figure Setup
    figure('Name','Scenario Analysis','Color','w', 'Position', [100, 100, 1000, 700]); 
    
    % Super Title
    sgtitle(['Simulation Scenario: ' upper(C.Season)], 'FontSize', 16, 'FontWeight', 'bold');

    % Professional Colors
    c_load = [0.2, 0.25, 0.45];   % Dark Navy (Load)
    c_pv   = [0.95, 0.7, 0.1];    % Warm Yellow (PV)

    % --- SUBPLOT 1: DOMESTIC LOAD ---
    subplot(2,1,1); 
    hold on;
    area(t, load_vec, 'FaceColor', c_load, 'EdgeColor', 'none', 'FaceAlpha', 0.15);
    p1 = plot(t, load_vec, 'Color', c_load, 'LineWidth', 1.5);
    
    % Cosmetics 
    ylabel('Power [kW]', 'FontSize', 11);
    title('Domestic Load Profile (User Consumption)', 'FontSize', 12, 'FontWeight', 'normal');
    grid on; box off;
    set(gca, 'TickDir', 'out', 'FontSize', 10);
    xlim([0 t(end)]);
    ylim([0 max(load_vec)*1.1]); 
    legend(p1, 'Load Profile', 'Location', 'northeast');

    % --- SUBPLOT 2: PV PRODUCTION ---
    subplot(2,1,2); 
    hold on;
    area(t, pv_vec, 'FaceColor', c_pv, 'EdgeColor', 'none', 'FaceAlpha', 0.6);
    plot(t, pv_vec, 'Color', [0.8, 0.5, 0], 'LineWidth', 1);
    
    % Cosmetics 
    ylabel('Power [kW]', 'FontSize', 11);
    xlabel('Time [hours]', 'FontSize', 11);
    title(['PV Production (System Size: ' num2str(C.Batt.P_STC) ' kWp)'], 'FontSize', 12, 'FontWeight', 'normal');
    grid on; box off;
    set(gca, 'TickDir', 'out', 'FontSize', 10);
    xlim([0 t(end)]);
    ylim([0 max(pv_vec)*1.1]);
    
    % 3. Interactive Pause
    fprintf('  [INFO] Scenario visualization complete.\n');
    fprintf('  Press ENTER in Command Window to return to menu...\n');
    input(''); 
end