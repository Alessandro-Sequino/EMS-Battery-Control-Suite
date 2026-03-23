function Data = run_nobattery(Cfg, silent_mode)
% RUN_NOBATTERY Calcola il caso base senza accumulo
% - OUTPUT VISIVO COMPLETO (Tabella + Grafici)

    if nargin < 2, silent_mode = false; end
    if ~silent_mode, fprintf('--- ANALISI NO BATTERY ---\n'); end

    % Setup Scenario
    h = Cfg.StepMinutes/60; T = (0:h:Cfg.HorizonHours)';
    [pv_fun, Ta_fun] = buildWeatherProfiles('seasonal_random', Cfg.HorizonHours, Cfg.Season, Cfg.Seed);
    ld_fun = buildStochasticLoad(Cfg.HorizonHours, Cfg.Season, Cfg.Seed+1, Cfg.Load);
    
    P = Cfg.Batt; 
    P.Price_buy = Cfg.Cost.Buy; P.Price_sell = Cfg.Cost.Sell;
    if ~isfield(P,'P_STC'), P.P_STC = 0.4; end

    % Calcolo Vettoriale
    L_vec = arrayfun(ld_fun, T);
    Pv_raw = pv_fun(T);
    Ta_vec = Ta_fun(T);
    
    % Fix Termico (Solo PV)
    T_pv_vec = arrayfun(@(ta,pv) pvCellTemp(ta,pv), Ta_vec, Pv_raw);
    Pv_vec = P.P_STC .* max(0, Pv_raw) .* (1 - 0.0045*(T_pv_vec - 25));
    
    Grid = L_vec - Pv_vec;
    StepCost = (max(0,Grid)*P.Price_buy - max(0,-Grid)*P.Price_sell)*h;
    
    Data.SoC = zeros(size(T)); 
    Data.Pb = zeros(size(T));
    Data.Grid = Grid;
    Data.CostCum = cumsum(StepCost);
    Data.Net = sum(StepCost);
    Data.E_imp = sum(max(0,Grid))*h;
    Data.E_exp = sum(max(0,-Grid))*h;
    Data.Z_tot = 0; Data.EFC = 0;

% === VISUALIZZAZIONE UNIFICATA ===
    if ~silent_mode
        print_nobatt_table(Data, Cfg);
        
        % Preparazione Env per Plotter
        Env.Time = T;
        Env.Load = L_vec;
        Env.P_sun = Pv_vec; % Qui è già calcolato come potenza (kW)
        
        % Chiamata Plotter
        % Il plotter capirà dal nome 'NoBattery' che deve nascondere i grafici SoC/Volt
        plot_simulation_results(Data, Cfg, Env, 'NoBattery (Caso Base)');
    end
end

function print_nobatt_table(D, Cfg)
    scale = 365/(Cfg.HorizonHours/24);
    fprintf('\n====================================================================================\n');
    fprintf('                           RIEPILOGO NO-BATTERY (Caso Base)                         \n');
    fprintf('====================================================================================\n');
    fprintf('| PARAMETRO                               | SIMULAZIONE (%.1f h) | ANNUALIZZATO      |\n', Cfg.HorizonHours);
    fprintf('------------------------------------------------------------------------------------\n');
    fprintf('| Importazione Totale (kWh)               | %19.3f | %17.3f |\n', D.E_imp, D.E_imp*scale);
    fprintf('| Esportazione Totale (kWh)               | %19.3f | %17.3f |\n', D.E_exp, D.E_exp*scale);
    fprintf('| Costo Netto (€)                         | %19.3f | %17.3f |\n', D.Net, D.Net*scale);
    fprintf('====================================================================================\n');
end

