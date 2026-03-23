function Data = run_greedy(Cfg, silent_mode)
% RUN_GREEDY Esegue la logica euristica
% - Include Fix Termici e Normalizzazione
% - OUTPUT VISIVO COMPLETO (Tabella + Grafici stile MPC)

    if nargin < 2, silent_mode = false; end
    if ~silent_mode, fprintf('--- AVVIO GREEDY (Baseline) ---\n'); end
    
    h = Cfg.StepMinutes/60; N = floor(Cfg.HorizonHours/h); T = (0:h:Cfg.HorizonHours)';
    
    [pv_fun, Ta_fun] = buildWeatherProfiles('seasonal_random', Cfg.HorizonHours, Cfg.Season, Cfg.Seed);
    ld_fun = buildStochasticLoad(Cfg.HorizonHours, Cfg.Season, Cfg.Seed+1, Cfg.Load);
    
    P = Cfg.Batt; 
    fN = fieldnames(Cfg.Deg); for i=1:length(fN), P.(fN{i})=Cfg.Deg.(fN{i}); end
    P.Price_buy = Cfg.Cost.Buy; P.Price_sell = Cfg.Cost.Sell;
    if isfield(Cfg.Batt, 'P_STC'), P.P_STC = Cfg.Batt.P_STC; else, P.P_STC = 0.4; end

   x = [0.5; 0; 0; 0; 0];
    HistSoC=zeros(N,1); HistSoC(1)=0.5; HistPb=zeros(N,1); 
    HistGrid=zeros(N,1); HistCostCum=zeros(N,1); HistDegStep=zeros(N,1);
   
    HistVt = zeros(N,1); HistI = zeros(N,1); HistCmd = zeros(N,1);
    HistZ_tot = zeros(N,1); HistZ_cyc = zeros(N,1); HistZ_cal = zeros(N,1);    
    CostTot=0;

    for k=1:N-1
        t_now = T(k);
        L = ld_fun(t_now); Pv = pv_fun(t_now); Ta = Ta_fun(t_now);
        
        % FIX TERMICO
        T_pv = pvCellTemp(Ta, Pv);
        T_batt = Ta; 
        
        P_sun = P.P_STC * max(0, Pv) * (1 - 0.0045*(T_pv - 25));
        Net = L - P_sun;
        
        % Logica Greedy
        u_cmd = 0;
        if Net > 0 && x(1) > P.SoC_min % Deficit -> Scarica
            u_cmd = Net; 
        elseif Net < 0 && x(1) < P.SoC_max % Surplus -> Carica
            u_cmd = Net;
        end
        u_cmd = max(-P.P_max, min(P.P_max, u_cmd));
        
        [xn, Inf] = BatteryModel(x, u_cmd, T_batt, P, h);

        HistVt(k)    = Inf.V_t;
        HistI(k)     = Inf.I;
        HistCmd(k)   = u_cmd;         
        HistZ_tot(k) = xn(3);
        HistZ_cyc(k) = xn(4);
        HistZ_cal(k) = xn(5);
        
        Grid = L - P_sun - Inf.P_eff;
        StepCost = (max(0,Grid)*P.Price_buy - max(0,-Grid)*P.Price_sell)*h;
        CostTot = CostTot + StepCost;
        
        HistSoC(k+1)=xn(1); HistPb(k)=Inf.P_eff; HistGrid(k)=Grid;
        HistDegStep(k)=Inf.deg_step; HistCostCum(k+1)=CostTot; 
        x = xn;
    end

    % Tagliamo i vettori alla lunghezza effettiva 'k'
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
    Data.V_t = HistVt; Data.I = HistI; Data.P_cmd = HistCmd;
    Data.Z_tot_hist = HistZ_tot; Data.Z_cyc_hist = HistZ_cyc; Data.Z_cal_hist = HistZ_cal;
    
    % Scalari finali
    Data.Z_tot = x(3); Data.Z_cyc = x(4); Data.Z_cal = x(5);
    Data.EFC = sum(abs(HistPb))*h / P.E_nom;
    Data.E_imp = sum(max(0,HistGrid))*h; Data.E_exp = sum(max(0,-HistGrid))*h;

    % === 3. VISUALIZZAZIONE UNIFICATA ===
    if ~silent_mode
        print_greedy_table(Data, Cfg, P);
        
        % Preparazione Env per Plotter
        len = length(HistSoC);
        Env.Time = T(1:len);
        Env.Load = ld_fun(Env.Time);
        
        % Ricostruzione Vettore Solare
        Ta_v = Ta_fun(Env.Time); Pv_v = pv_fun(Env.Time);
        T_pv_v = arrayfun(@(ta,pv) pvCellTemp(ta,pv), Ta_v, Pv_v);
        Env.P_sun = P.P_STC .* max(0, Pv_v) .* (1 - 0.0045*(T_pv_v-25));
        
        % Chiamata Plotter
        plot_simulation_results(Data, Cfg, Env, 'GREEDY (Baseline)');
    end
end
function print_greedy_table(D, Cfg, P)
    scale = 365/(Cfg.HorizonHours/24);
    fprintf('\n====================================================================================\n');
    fprintf('                              RIEPILOGO GREEDY (Baseline)                           \n');
    fprintf('====================================================================================\n');
    fprintf('| PARAMETRO                               | SIMULAZIONE (%.1f h) | ANNUALIZZATO      |\n', Cfg.HorizonHours);
    fprintf('------------------------------------------------------------------------------------\n');
    fprintf('| Importazione Totale (kWh)               | %19.3f | %17.3f |\n', D.E_imp, D.E_imp*scale);
    fprintf('| Esportazione Totale (kWh)               | %19.3f | %17.3f |\n', D.E_exp, D.E_exp*scale);
    fprintf('| Costo Netto (€)                         | %19.3f | %17.3f |\n', D.Net, D.Net*scale);
    fprintf('------------------------------------------------------------------------------------\n');
    fprintf('| Degradazione Totale (z)                 | %19.5f | %17.5f |\n', D.Z_tot, D.Z_tot*scale);
    fprintf('| Cicli Equivalenti (EFC)                 | %19.3f | %17.3f |\n', D.EFC, D.EFC*scale);
    fprintf('====================================================================================\n');
end
