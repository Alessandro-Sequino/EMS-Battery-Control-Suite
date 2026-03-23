function Data = run_rl_test(Cfg, agent, trainingStats, silent_mode)
% RUN_RL_TEST Esegue inferenza Agente RL
% VERSIONE UTENTE ORIGINALE: Mantiene tutti i print e le tabelle originali.

    % Gestione Argomenti Opzionali
    if nargin < 3, trainingStats = []; end
    if nargin < 4, silent_mode = false; end
    if ~silent_mode, fprintf('--- AVVIO RL TEST (Inferenza) ---\n'); end
    
    % 1. VISUALIZZAZIONE CURVE TRAINING (Se presenti e non silent)
    if ~silent_mode && ~isempty(trainingStats)
        fprintf('Visualizzazione Curve di Apprendimento...\n');
        plot_training_stats(trainingStats);
    end
    
    % 2. SETUP SIMULAZIONE
    h = Cfg.StepMinutes/60;     %Convertiamo i minuti in ore
    N = floor(Cfg.HorizonHours/h); 
    T=(0:h:Cfg.HorizonHours)';  %Serve per sapere "che ore sono" in ogni momento.
    
    [pv_fun, Ta_fun] = buildWeatherProfiles('seasonal_random', Cfg.HorizonHours, Cfg.Season, Cfg.Seed); %Qui chiamiamo le funzioni esterne che creano le curve di sole, temperatura e consumi.
    ld_fun = buildStochasticLoad(Cfg.HorizonHours, Cfg.Season, Cfg.Seed+1, Cfg.Load);
    
    P = Cfg.Batt;  %Copia Cfg.Batt in P.
    fN = fieldnames(Cfg.Deg); 
    for i=1:length(fN), P.(fN{i})=Cfg.Deg.(fN{i}); end    %Prende tutti i campi dentro Cfg.Deg (es. w_penalty, kz_cyc) e li copia dentro P uno per uno col ciclo for.
    P.Price_buy=Cfg.Cost.Buy; P.Price_sell=Cfg.Cost.Sell;
    if isfield(Cfg.Batt, 'P_STC'), P.P_STC = Cfg.Batt.P_STC; else, P.P_STC = 0.4; end
    x = [0.5; 0; 0; 0; 0];   %Qui definisco come parte la batteria al tempo zero.
    HistSoC=zeros(N,1); HistSoC(1)=0.5; HistPb=zeros(N,1); %Creo vettori pieni di zeri lunghi N, SoC unico che parte da 0.5
    HistGrid=zeros(N,1); HistCostCum=zeros(N,1); HistDegStep=zeros(N,1);
    
    % INIZIALIZZAZIONE ===
    HistVt = zeros(N,1); HistI = zeros(N,1); HistCmd = zeros(N,1);
    HistZ_tot = zeros(N,1); HistZ_cyc = zeros(N,1); HistZ_cal = zeros(N,1);
    % ======================================
    
    CostTot=0; %definisco salvadenaio
    
    % --- CENTRALIZZAZIONE NORMALIZZAZIONE ---
    if isfield(Cfg, 'Norm')
        Norm_Load_Ref = Cfg.Norm.LoadRef;
    else
        Norm_Load_Ref = 2.0; % Fallback al tuo valore
    end
    Norm_PV_Ref = P.P_STC; 
    
    % 3. CICLO DI CONTROLLO
    for k=1:N-1  %avanzo nel tempo, ho 4 fasi: PERCEZIONE,DECISIONE, FISICA E BILANCIO ECONOMICO
        % 1. Percezione
        %dati ambientali
        t_now = T(k);
        L = ld_fun(t_now); Pv = pv_fun(t_now); Ta = Ta_fun(t_now); %ricorda cosa sono le funzioni interpolate _fun e le usi qua per avere i dati        
        
        %fisica del sole
        T_pv = pvCellTemp(Ta, Pv); %prendo i dati dalla funzione
        T_batt = Ta; 
        P_sun = P.P_STC * max(0, Pv) * (1 - 0.0045*(T_pv - 25)); %ultimo termine tiene che per ogni grado sopra i 25°C, sto affondando lo 0.45% di potenza
         
        % Osservazione
        obs = [
            x(1);                   % 1. SoC (Quanto è piena la batteria)
            1-x(3);                 % 2. SOH (Quanto è sana: 1=Nuova, 0.8=Vecchia)
            L/Norm_Load_Ref;        % 3. Carico Normalizzato (es. 0.5 invece di 1500W)
            P_sun/Norm_PV_Ref;      % 4. Sole Normalizzato
            sin(2*pi*t_now/24);     % 5. Ora del giorno (Sen)
            cos(2*pi*t_now/24)      % 6. Ora del giorno (Cos)
        ];
        
        % 2. La Decisione (Attore e Azione)
        act = getAction(agent, obs); 
        if iscell(act), act = act{1}; end   %%RICORDA: act: È un numero puro tra -1 e +1. -1: Carica al massimo.+1: Scarica al massimo. 0: Stai fermo.
        u_cmd = act * P.P_max;  %Trasformo l'intenzione in realtà. Se act = 0.5 e l'inverter è da 3kW (P_max), allora u_cmd = 1.5 kW (Scarica a 1500 Watt).
        
        % 3. Fisica (vedo nel modello batteria che sta succedendo)
        [xn, Info] = BatteryModel(x, u_cmd, T_batt, P, h); %xn: Il Nuovo Stato (SoC nuovo, Tensioni nuove, Degrado aggiornato). Info: Dati diagnostici (Volt, Ampere, Degrado istantaneo).
        
        % SALVATAGGIO STEP
        HistVt(k)    = Info.V_t;
        HistI(k)     = Info.I;
        HistCmd(k)   = u_cmd;
        HistZ_tot(k) = xn(3);
        HistZ_cyc(k) = xn(4);
        HistZ_cal(k) = xn(5);
        % ======================================
        %BILANCIO ECONOMICO
        Grid = L - P_sun - Info.P_eff; %Calcoliamo cosa fa il contatore Enel: carico-sole-batteria
        StepCost = (max(0,Grid)*P.Price_buy - max(0,-Grid)*P.Price_sell)*h;  %Calcoliamo il costo di questa mezz'ora
        CostTot = CostTot + StepCost; %aggiorniamo il costo
        
        %aggiorno tutto il resto 
        HistSoC(k+1)=xn(1); HistPb(k)=Info.P_eff; HistGrid(k)=Grid;
        HistDegStep(k)=Info.deg_step; HistCostCum(k+1)=CostTot; 
        x = xn;
    end
    
    % Tagliamo i vettori alla lunghezza effettiva 'k' per togliere lo zero finale
    valid_len = k;
    
    HistSoC     = HistSoC(1:valid_len);
    HistPb      = HistPb(1:valid_len);
    HistGrid    = HistGrid(1:valid_len);
    HistCostCum = HistCostCum(1:valid_len);
    HistDegStep = HistDegStep(1:valid_len);
    
    % Tronchiamo anche i nuovi vettori
    HistVt      = HistVt(1:valid_len);
    HistI       = HistI(1:valid_len);
    HistCmd     = HistCmd(1:valid_len);
    HistZ_tot   = HistZ_tot(1:valid_len);
    HistZ_cyc   = HistZ_cyc(1:valid_len);
    HistZ_cal   = HistZ_cal(1:valid_len);

    % === 2. OUTPUT (CREAZIONE STRUCT DATA) ===
    Data.SoC = HistSoC; Data.Pb = HistPb; Data.Grid = HistGrid;
    Data.CostCum = HistCostCum; Data.DegStep = HistDegStep; Data.Net = CostTot;
    
    % Nuove variabili per il Master Plotter
    Data.V_t = HistVt; 
    Data.I = HistI; 
    Data.P_cmd = HistCmd;
    Data.Z_tot_hist = HistZ_tot; 
    Data.Z_cyc_hist = HistZ_cyc; 
    Data.Z_cal_hist = HistZ_cal;
    
    % Scalari finali
    Data.Z_tot = x(3); Data.Z_cyc = x(4); Data.Z_cal = x(5);

    Data.EFC = sum(abs(HistPb))*h / P.E_nom; %EFC (Equivalent Full Cycles): Somma tutta la potenza che è entrata (ricarica) e uscita (scarica) in valore assoluto poi 
                                             %moltiplica per il tempo (quindi kW in kWh) e poi divide per la capacità della batteria
    %IMPORT/EXPORT
    Data.E_imp = sum(max(0,HistGrid))*h; 
    Data.E_exp = sum(max(0,-HistGrid))*h;
    
    % === 3. VISUALIZZAZIONE UNIFICATA ===
    if ~silent_mode
        % Tabella Originale (Manteniamo quella specifica RL)
        print_rl_detailed_table(Data, Cfg, P);
        
        % Preparazione Env per Plotter
        len_sim = length(HistSoC); 
        Env.Time = T(1:len_sim); 
        Env.Load = ld_fun(Env.Time);
        
        % Ricostruzione Meteo
        Ta_v = Ta_fun(Env.Time); Pv_raw = pv_fun(Env.Time);
        T_pv_v = arrayfun(@(ta,pv) pvCellTemp(ta,pv), Ta_v, Pv_raw);
        Env.P_sun = P.P_STC .* Pv_raw .* (1 - 0.0045*(T_pv_v-25));
        
        % Chiamata Plotter
        plot_simulation_results(Data, Cfg, Env, 'RL AGENT (AI)');
    end
end

% --- HELPER FUNCTIONS ---
function print_rl_detailed_table(D, Cfg, P)
    % Table identical to MPC for direct comparison
    scale = 365/(Cfg.HorizonHours/24);
    fprintf('\n');
    fprintf('======================================================================================\n');
    fprintf('                               RL AGENT SUMMARY (AI CONTROL)                        \n');
    fprintf('======================================================================================\n');
    fprintf('| PARAMETER                               | SIMULATION (%.1f h)  |     ANNUALIZED    |\n', Cfg.HorizonHours);
    fprintf('--------------------------------------------------------------------------------------\n');
    fprintf('| Total Import (kWh)                      |   %19.3f | %17.3f |\n', D.E_imp, D.E_imp*scale);
    fprintf('| Total Export (kWh)                      |   %19.3f | %17.3f |\n', D.E_exp, D.E_exp*scale);
    fprintf('| Net Cost (€)                            |   %19.3f | %17.3f |\n', D.Net, D.Net*scale);
    fprintf('| Avg Cost/kWh (€/kWh)                    |   %19.3f | %17s |\n', D.Net / max(1e-6, D.E_imp), 'N/A');
    fprintf('--------------------------------------------------------------------------------------\n');
    fprintf('| Total Degradation (z)                   |   %19.5f | %17.5f |\n', D.Z_tot, D.Z_tot*scale);
    fprintf('|   - Cyclic (z_cyc)                      |   %19.5f | %17.5f |\n', D.Z_cyc, D.Z_cyc*scale);
    fprintf('|   - Calendar (z_cal)                    |   %19.5f | %17.5f |\n', D.Z_cal, D.Z_cal*scale);
    fprintf('--------------------------------------------------------------------------------------\n');
    fprintf('| Equivalent Cycles (EFC)                 |   %19.3f | %17.3f |\n', D.EFC, D.EFC*scale);
    fprintf('| Throughput Energy (kWh)                 |   %19.3f | %17.3f |\n', D.EFC * P.E_nom, D.EFC * P.E_nom * scale);
    fprintf('======================================================================================\n');
end
function plot_training_stats(stats)
    episodes = stats.EpisodeIndex;
    figure('Name', 'RL Training Curves', 'Color', 'w', 'Position', [50, 50, 1000, 600]);
    subplot(2,2, [1 2]);
    plot(episodes, stats.EpisodeReward, 'Color',[0.6 0.8 1]); 
    hold on;
    plot(episodes, stats.AverageReward, 'Color',[0 0.447 0.741], 'LineWidth',2);
    yline(0, 'k--'); 
    title('Reward History'); 
    xlabel('Episodes'); ylabel('Reward');
    legend('Episode','Avg','Location','southeast'); 
    grid on;
    subplot(2,2,3); 
    plot(episodes, stats.EpisodeQ0, 'Color',[0.85 0.32 0.1]); 
    title('Critic Q0 Value'); 
    grid on;
    subplot(2,2,4); 
    if isprop(stats,'EpisodeSteps') || isfield(stats,'EpisodeSteps'), plot(episodes, stats.EpisodeSteps, 'k.'); 
        title('Steps'); 
        grid on; 
    end
end