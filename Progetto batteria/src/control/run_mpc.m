function Data = run_mpc(Cfg, silent_mode)
% RUN_MPC Esegue il benchmark MPC

    if nargin < 2, silent_mode = false; end 
    if ~silent_mode
        fprintf('--- AVVIO MPC (High Fidelity) ---\n');
    end
    
    h = Cfg.StepMinutes/60;
    N = floor(Cfg.HorizonHours/h);
    
    % 1. Generazione Scenari
    [pv_fun, Ta_fun] = buildWeatherProfiles('seasonal_random', Cfg.HorizonHours, Cfg.Season, Cfg.Seed);
    ld_fun = buildStochasticLoad(Cfg.HorizonHours, Cfg.Season, Cfg.Seed+1, Cfg.Load);
    
    % 2. Parametri
    Params = Cfg.Batt;
    fN = fieldnames(Cfg.Deg); for i=1:length(fN), Params.(fN{i})=Cfg.Deg.(fN{i}); end
    Params.Price_buy = Cfg.Cost.Buy; Params.Price_sell = Cfg.Cost.Sell;
    if isfield(Cfg.Batt, 'P_STC'), Params.P_STC = Cfg.Batt.P_STC; else, Params.P_STC = 0.4; end
    
    % Parametri di Controllo (CENTRALIZZATO)
    if isfield(Cfg, 'Ctrl')
        Params.MPC_w_term   = Cfg.Ctrl.MPC_w_term;
        Params.MPC_soc_term = Cfg.Ctrl.MPC_soc_term;
        Params.MPC_w_soc    = Cfg.Ctrl.MPC_w_soc;
        Params.MPC_soc_ref  = Cfg.Ctrl.MPC_soc_ref;
        
        % FIX: Recupero pesi Barrier (Muro Virtuale)
        if isfield(Cfg.Ctrl, 'MPC_Bar_Pen'), Params.Bar_Pen = Cfg.Ctrl.MPC_Bar_Pen; else, Params.Bar_Pen = 1000; end
        if isfield(Cfg.Ctrl, 'MPC_Bar_Quad'), Params.Bar_Quad = Cfg.Ctrl.MPC_Bar_Quad; else, Params.Bar_Quad = 1e5; end
    else
        Params.MPC_w_term   = 10.0; Params.MPC_soc_term = 0.50;
        Params.MPC_w_soc    = 1.0; Params.MPC_soc_ref  = 0.45;
        % Default di sicurezza
        Params.Bar_Pen = 1000; Params.Bar_Quad = 1e5;
    end

    % Orizzonte Adattivo
    if isfield(Cfg, 'MPC'), HM=Cfg.MPC.MorningWindow; HE=Cfg.MPC.EveningWindow; H_Base=Cfg.MPC.HorizonBaseHours; H_Long=Cfg.MPC.HorizonLongHours;
    else, HM=[4 8]; HE=[16 20]; H_Base=6; H_Long=24; end
    
    T = (0:h:Cfg.HorizonHours)';
    pv_vec = pv_fun(T); ld_vec = ld_fun(T); Ta_vec = Ta_fun(T);
    
    % 3. Inizializzazione
    x = [0.5; 0; 0; 0; 0]; 
    HistSoC=zeros(N,1); HistSoC(1)=0.5; 
    HistPb=zeros(N,1); HistGrid=zeros(N,1); HistDegStep=zeros(N,1);
    HistCostCum=zeros(N,1);
    
    HistVt    = zeros(N,1); % Tensione
    HistI     = zeros(N,1); % Corrente
    HistCmd   = zeros(N,1); % Comando (P_cmd)
    HistZ_tot = zeros(N,1); % Degrado Totale storico
    HistZ_cyc = zeros(N,1); % Degrado Ciclico storico
    HistZ_cal = zeros(N,1); % Degrado Calendariale storico

    
    u_prev = 0; CostTot = 0;
    opts = optimoptions('fmincon', 'Display','none', 'Algorithm','sqp', 'MaxIterations',200);
    
    if ~silent_mode
        fprintf('Calcolo Ottimizzazione in corso (%d steps)...\n', N);
        fprintf('---------------------------------------------------------------------------------\n');
        fprintf('|   STEP   |  TEMPO (G hh:mm)  |   SoC   |    ORIZZONTE MPC     |  COSTO CUM. |\n');
        fprintf('---------------------------------------------------------------------------------\n');
    end
    
    % --- CICLO MPC ---
    for k = 1:N-1
        t_now = T(k); h_day = mod(t_now, 24);
        
        % Logica Orizzonte
        if (h_day>=HM(1) && h_day<HM(2)) || (h_day>=HE(1) && h_day<HE(2))
            H_hours = H_Long; H_Label = sprintf('>>> LONG (%dh)', H_Long);
        else
            H_hours = H_Base; H_Label = sprintf('Base (%dh)    ', H_Base);
        end
        H_mpc = min(round(H_hours/h), N-k);
        if H_mpc==0, break; end
        
        % Log
        if ~silent_mode && (mod(k, 12) == 1 || k == 1)
            day_num = floor(t_now/24) + 1; hour_num = floor(h_day); min_num = round((h_day - hour_num)*60);
            fprintf('| %4d/%-4d | Giorno %d  %02d:%02d  | %5.1f%%  | %-18s | %8.2f € |\n', ...
               k, N, day_num, hour_num, min_num, x(1)*100, H_Label, CostTot);
        end
        
        idx = k:(k+H_mpc-1);
        fun = @(u) cost_mpc_internal(u, x, pv_vec(idx), ld_vec(idx), Ta_vec(idx), Params, h);
        
        lb = -Params.P_max * ones(H_mpc,1); ub = Params.P_max * ones(H_mpc,1);
        
        % Vincoli Previsionali (Potenza)
        for ii=1:H_mpc
            T_pv_est = pvCellTemp(Ta_vec(idx(ii)), pv_vec(idx(ii)));
            ppv = Params.P_STC * pv_vec(idx(ii)) * (1 - 0.0045*(T_pv_est-25));
            if ppv > ld_vec(idx(ii))+0.01, ub(ii)=0; elseif ppv < ld_vec(idx(ii))-0.01, lb(ii)=0; end
        end

        try, u_opt = fmincon(fun, [u_prev; zeros(H_mpc-1,1)], [],[],[],[], lb, ub, [], opts); u_best = u_opt(1);
        catch, u_best = 0; end
        
        % --- FISICA REALE ---
        T_batt = Ta_vec(k); 
        T_pv_real = pvCellTemp(Ta_vec(k), pv_vec(k));
        
        [x_next, Info] = BatteryModel(x, u_best, T_batt, Params, h);
        
        HistVt(k)    = Info.V_t;
        HistI(k)     = Info.I;
        HistCmd(k)   = u_best;          % In MPC u_best è già in kW
        HistZ_tot(k) = x_next(3);
        HistZ_cyc(k) = x_next(4);
        HistZ_cal(k) = x_next(5);

        Ppv = Params.P_STC * pv_vec(k) * (1 - 0.0045*(T_pv_real-25));
        Grid = ld_vec(k) - Ppv - Info.P_eff;
        
        StepCost = (max(0,Grid)*Params.Price_buy - max(0,-Grid)*Params.Price_sell)*h;
        CostTot = CostTot + StepCost;
        
        HistSoC(k+1)=x_next(1); HistPb(k)=Info.P_eff; HistGrid(k)=Grid;
        HistDegStep(k)=Info.deg_step; HistCostCum(k+1)=CostTot;
        
        x = x_next; u_prev = u_best;
    end
    
    if ~silent_mode
        fprintf('---------------------------------------------------------------------------------\n');
        fprintf('Calcolo completato.\n');
    end
    
  valid_len = k;
    
    HistSoC     = HistSoC(1:valid_len);
    HistPb      = HistPb(1:valid_len);
    HistGrid    = HistGrid(1:valid_len);
    HistCostCum = HistCostCum(1:valid_len);
    HistDegStep = HistDegStep(1:valid_len);
    
    % Tronchiamo anche i nuovi vettori (Tensione, Corrente, Degrado)
    HistVt      = HistVt(1:valid_len);
    HistI       = HistI(1:valid_len);
    HistCmd     = HistCmd(1:valid_len);
    HistZ_tot   = HistZ_tot(1:valid_len);
    HistZ_cyc   = HistZ_cyc(1:valid_len);
    HistZ_cal   = HistZ_cal(1:valid_len);
    % ==================================================

   % Output (Assegnazione struct)
    Data.SoC = HistSoC; 
    Data.Pb = HistPb; 
    Data.Grid = HistGrid;
    Data.CostCum = HistCostCum; 
    Data.DegStep = HistDegStep; 
    Data.Net = CostTot;
    
    Data.V_t = HistVt; 
    Data.I = HistI; 
    Data.P_cmd = HistCmd;
    Data.Z_tot_hist = HistZ_tot; 
    Data.Z_cyc_hist = HistZ_cyc; 
    Data.Z_cal_hist = HistZ_cal;
    % ====================================================

    Data.Z_tot = x(3); 
    Data.Z_cyc = x(4); 
    Data.Z_cal = x(5);
    Data.EFC = sum(abs(HistPb))*h / Params.E_nom;
    Data.E_imp = sum(max(0,HistGrid))*h;
    Data.E_exp = sum(max(0,-HistGrid))*h;

    % Visualizzazione
    if ~silent_mode
        % Manteniamo la tabella testuale originale (utile per debug rapido)
        print_mpc_table(Data, Cfg, Params); 
        
        len = length(HistSoC);
        
        % Creiamo la struct Env per il plotter
        Env.Time  = T(1:len);
        Env.Load  = ld_vec(1:len);
        Env.Ta    = Ta_vec(1:len);
        
        % Ricalcoliamo il P_sun esatto per il grafico (coerente con la simulazione)
        T_pv_plt  = arrayfun(@(ta,pv) pvCellTemp(ta,pv), Env.Ta, pv_vec(1:len));
        Env.P_sun = Params.P_STC .* pv_vec(1:len) .* (1 - 0.0045*(T_pv_plt-25));
        
        % Chiamata al Master Plotter (genererà le 3 figure A, B, C)
        plot_simulation_results(Data, Cfg, Env, 'MPC (Opt)');
        % =================================================
    end
end

% --- FUNZIONI INTERNE ---

function J = cost_mpc_internal(u, x0, pv, ld, ta, P, h)
    J = 0; x = x0;
    
    w_soc_pen  = P.MPC_w_soc; 
    soc_ref    = P.MPC_soc_ref;
    w_terminal = P.MPC_w_term; 
    soc_term   = P.MPC_soc_term;
    % Recupero pesi barrier (centralizzati)
    bar_pen  = P.Bar_Pen;  
    bar_quad = P.Bar_Quad;
    
    % Recupero limiti (se non presenti, usa valori sicuri)
    if isfield(P,'SoC_min'), 
        s_min = P.SoC_min;
    else, 
        s_min=0.10; 
    end
    if isfield(P,'SoC_max'), s_max = P.SoC_max; else, s_max=0.95; end
    
    for i=1:length(u)
        T_batt = ta(i); 
        T_pv = pvCellTemp(ta(i), pv(i));
        
        [xn, Inf] = BatteryModel(x, u(i), T_batt, P, h);
        
        pp = P.P_STC * pv(i) * (1 - 0.0045*(T_pv - 25));
        gr = ld(i) - pp - Inf.P_eff;
        
        ce_rate = max(0,gr)*P.Price_buy - max(0,-gr)*P.Price_sell;
        StepCost = ce_rate * h + Inf.deg_step * P.w_penalty;
        
        % --- CONSTRAINT BARRIERS (Muro Virtuale) ---
        J_barrier = 0;
        if xn(1) < s_min
            % Penalità Esponenziale se sotto il minimo
            J_barrier = bar_pen + bar_quad * (s_min - xn(1))^2;
        elseif xn(1) > s_max
            % Penalità Esponenziale se sopra il massimo
            J_barrier = bar_pen + bar_quad * (xn(1) - s_max)^2;
        end
        
        J = J + StepCost + w_soc_pen*(xn(1)-soc_ref)^2 + J_barrier;
        
        if i==length(u)
            J = J + w_terminal*(xn(1)-soc_term)^2; 
        end
        x = xn;
    end
end

function print_mpc_table(D, Cfg, P)
    % Calcolo scala annuale
    days_sim = Cfg.HorizonHours / 24;
    scale = 365 / days_sim;
    
    % Creiamo le stringhe dinamiche per l'intestazione
    h_sim = sprintf('SIMULATION (%.1f h)', Cfg.HorizonHours);
    h_ann = 'ANNUALIZED (Est.)';
    
    % Larghezza totale riga = 1 + 40 + 3 + 20 + 3 + 20 + 2 = ~90 caratteri
    sep_line = repmat('-', 1, 88);
    
    fprintf('\n');
    fprintf('========================================================================================\n');
    fprintf('                          MPC DETAILED REPORT (High Fidelity)                           \n');
    fprintf('========================================================================================\n');
    % Intestazione: %-40s allinea a sinistra, %-20s allinea a sinistra
    fprintf('| %-40s | %-20s | %-20s |\n', 'PARAMETER', h_sim, h_ann);
    fprintf('|%s|\n', sep_line);
    
    % Energia
    fprintf('| %-40s | %20.5f | %20.3f |\n', 'Total Import (kWh)', D.E_imp, D.E_imp * scale);
    fprintf('| %-40s | %20.5f | %20.3f |\n', 'Total Export (kWh)', D.E_exp, D.E_exp * scale);
    fprintf('| %-40s | %20.5f | %20.3f |\n', 'Net Cost (EUR)', D.Net, D.Net * scale);
    fprintf('|%s|\n', sep_line);
    
    % Degrado
    fprintf('| %-40s | %20.5f | %20.5f |\n', 'Total Degradation (Z_tot)', D.Z_tot, D.Z_tot * scale);
    fprintf('| %-40s | %20.5f | %20.5f |\n', '  - Cyclic (Z_cyc)', D.Z_cyc, D.Z_cyc * scale);
    fprintf('| %-40s | %20.5f | %20.5f |\n', '  - Calendar (Z_cal)', D.Z_cal, D.Z_cal * scale);
    fprintf('|%s|\n', sep_line);
    
    % Cicli
    fprintf('| %-40s | %20.3f | %20.3f |\n', 'Equivalent Cycles (EFC)', D.EFC, D.EFC * scale);
    fprintf('| %-40s | %20.3f | %20.3f |\n', 'Throughput Energy (kWh)', D.EFC * P.E_nom, D.EFC * P.E_nom * scale);
    fprintf('========================================================================================\n');
end