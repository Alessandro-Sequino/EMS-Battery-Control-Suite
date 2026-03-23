function compare_strategies(Cfg)
% COMPARE_STRATEGIES - Professional Comparison Dashboard (English)
% Generates 2 Figures:
% 1. Time Series (Dynamics comparison)
% 2. Statistical Analysis (SoC Histogram + Daily Average)

    clc;
    fprintf('\n========================================================\n');
    fprintf('           STRATEGY COMPARISON (HUB & SPOKE)            \n');
    fprintf('========================================================\n');
    fprintf(' [1] ALL (NoBatt, Greedy, MPC, RL)\n');
    fprintf(' [2] RL vs MPC\n');
    fprintf(' [3] RL vs Greedy\n');
    fprintf(' [4] CUSTOM SELECTION\n');
    
    sel = input('\nSelect Mode >> ');
    
    % Reset Flags
    do_RL=0; do_MPC=0; do_Greedy=0; do_NoBatt=0;
    
    switch sel
        case 1, do_RL=1; do_MPC=1; do_Greedy=1; do_NoBatt=1; 
        case 2, do_RL=1; do_MPC=1; 
        case 3, do_RL=1; do_Greedy=1;
        case 4
            if input(' Include NO-BATTERY? (1=Yes) ') == 1, do_NoBatt=1; end
            if input(' Include GREEDY?     (1=Yes) ') == 1, do_Greedy=1; end
            if input(' Include MPC?        (1=Yes) ') == 1, do_MPC=1; end
            if input(' Include RL AGENT?   (1=Yes) ') == 1, do_RL=1; end
            if (do_RL+do_MPC+do_Greedy+do_NoBatt) == 0, return; end
        otherwise, return;
    end
    
    % --- VISUAL CONFIGURATION (Scientific Palette) ---
    % Consistent with previous plots
    Cols.NoBatt = [0.40, 0.40, 0.40];   % Gray
    Cols.Greedy = [0.47, 0.67, 0.19];   % Apple Green
    Cols.MPC    = [0.85, 0.33, 0.10];   % Orange
    Cols.RL     = [0.00, 0.45, 0.74];   % Blue
    
    h = Cfg.StepMinutes/60; 
    T_gen = (0:h:Cfg.HorizonHours)'; 
    Results = struct();
    
    fprintf('\n--- RUNNING SIMULATIONS ---\n');
    
    % 1. NO BATTERY
    if do_NoBatt
        fprintf(' > Running NoBattery... '); 
        Data = run_nobattery(Cfg, true); 
        Results.NoBatt.Data=Data; Results.NoBatt.Color=Cols.NoBatt; Results.NoBatt.Style=':'; 
        fprintf('Done.\n');
    end
    
    % 2. GREEDY
    if do_Greedy
        fprintf(' > Running Greedy...    '); 
        Data = run_greedy(Cfg, true); 
        Results.Greedy.Data=Data; Results.Greedy.Color=Cols.Greedy; Results.Greedy.Style='--'; 
        fprintf('Done.\n');
    end
    
    % 3. MPC
    if do_MPC
        fprintf(' > Running MPC...       '); 
        Data = run_mpc(Cfg, true); 
        Results.MPC.Data=Data; Results.MPC.Color=Cols.MPC; Results.MPC.Style='-.'; 
        fprintf('Done.\n');
    end
    
    % 4. RL
    if do_RL
        fprintf(' > Running RL Agent...  '); 
        currentDir = fileparts(mfilename('fullpath'));
        % Handle path to find 'agents' folder
        if contains(currentDir, 'src'), rootDir = fileparts(fileparts(currentDir)); else, rootDir = currentDir; end
        agentsPath = fullfile(rootDir, 'agents');
        
        [f,p]=uigetfile(fullfile(agentsPath,'*.mat'), 'Select RL Agent');
        
        if ~isequal(f,0)
            SavedData = load(fullfile(p,f));
            if isfield(SavedData, 'agent')
                Data = run_rl_test(Cfg, SavedData.agent, [], true); 
                Results.RL.Data=Data; Results.RL.Color=Cols.RL; Results.RL.Style='-'; 
                fprintf('Done (%s).\n', f);
            else, fprintf('ERROR: Invalid Agent File.\n'); end
        else, fprintf('SKIPPED.\n'); end
    end
    
    if isempty(fieldnames(Results)), return; end
    
    %% --- FIGURE 1: TIME SERIES (Dynamics) ---
    fprintf('\nGenerating Fig 1: Time Series...\n');
    
    % Reconstruct Environment Data
    [pv_fun, ~] = buildWeatherProfiles('seasonal_random', Cfg.HorizonHours, Cfg.Season, Cfg.Seed);
    ld_fun = buildStochasticLoad(Cfg.HorizonHours, Cfg.Season, Cfg.Seed+1, Cfg.Load);
    V_PV_raw = Cfg.Batt.P_STC * pv_fun(T_gen);
    V_L_raw  = arrayfun(ld_fun, T_gen);
    
    f1 = figure('Name', 'Comparison 1: Time Series', 'Color', 'w', 'Position', [50, 50, 1000, 900]);
    sgtitle('Strategy Comparison: Dynamics', 'FontSize', 16, 'FontWeight', 'bold');
    
    ax = [];
    
   % SUB 1: SCENARIO
    ax(1) = subplot(3,1,1); 
    % Area for PV
    area(T_gen, V_PV_raw, 'FaceColor', [0.95 0.7 0.1], 'FaceAlpha', 0.4, 'EdgeColor', 'none'); hold on; 
    % Line for Load
    plot(T_gen, V_L_raw, 'k-', 'LineWidth', 1.0, 'Color', [0.2 0.25 0.45]); 
    
    title(['Scenario: ' upper(Cfg.Season)], 'FontSize', 12); 
    legend('PV Generation','Load Demand', 'Location','northeast', 'Box', 'off'); 
    ylabel('Power [kW]'); grid on; set(gca,'TickDir','out'); box off;
    xlim([0 T_gen(end)]);
    
    % SUB 2: SoC
    ax(2) = subplot(3,1,2); hold on; 
    
    % Safe Zone Patch
    y_fill = [Cfg.Batt.SoC_min, Cfg.Batt.SoC_max, Cfg.Batt.SoC_max, Cfg.Batt.SoC_min];
    x_fill = [T_gen(1), T_gen(1), T_gen(end), T_gen(end)];
    patch(x_fill, y_fill, [0.9 1 0.9], 'EdgeColor', 'none', 'FaceAlpha', 0.3, 'HandleVisibility', 'off');
    
    leg={}; fn=fieldnames(Results);
    for i=1:length(fn)
        s=fn{i}; 
        if isfield(Results.(s),'Data') && ~strcmp(s, 'NoBatt')
            D = Results.(s).Data;
            len = min(length(T_gen), length(D.SoC));
            plot(T_gen(1:len), D.SoC(1:len), 'Color',Results.(s).Color, 'LineStyle',Results.(s).Style, 'LineWidth',1.5); 
            leg{end+1}=s;
        end
    end
    
    yline(Cfg.Batt.SoC_min, 'r--', 'Alpha', 0.5, 'HandleVisibility', 'off'); 
    yline(Cfg.Batt.SoC_max, 'r--', 'Alpha', 0.5, 'HandleVisibility', 'off');
    
    legend(leg, 'Location','eastoutside', 'Box', 'off'); 
    title('State of Charge (SoC)', 'FontSize', 12); 
    ylabel('SoC [0-1]'); grid on; set(gca,'TickDir','out'); box off;
    xlim([0 T_gen(end)]); ylim([-0.05 1.05]);
    
    % SUB 3: COSTS
    ax(3) = subplot(3,1,3); hold on; leg={};
    for i=1:length(fn)
        s=fn{i}; D=Results.(s).Data;
        len = min(length(T_gen), length(D.CostCum));
        plot(T_gen(1:len), D.CostCum(1:len), 'Color',Results.(s).Color, 'LineStyle',Results.(s).Style, 'LineWidth',1.5); 
        leg{end+1}=sprintf('%s (%.2f €)',s,D.Net);
    end
    
    legend(leg,'Location','eastoutside', 'Box', 'off'); 
    title('Cumulative Costs', 'FontSize', 12); 
    ylabel('EUR [€]'); xlabel('Time [hours]'); 
    grid on; set(gca,'TickDir','out'); box off;
    xlim([0 T_gen(end)]);

    linkaxes(ax, 'x'); % Sync Zoom

    %% --- FIGURE 2: STATISTICS (Histograms & Average) ---
    fprintf('Generating Fig 2: Statistics...\n');
    f2 = figure('Name', 'Comparison 2: Statistics', 'Color', 'w', 'Position', [100, 100, 1000, 500]);
    sgtitle('Statistical Analysis', 'FontSize', 16, 'FontWeight', 'bold');
    
    % SUB A: SoC FREQUENCY DISTRIBUTION
    subplot(1, 2, 1); hold on; 
    title('SoC Frequency Distribution', 'FontSize', 12);
    edges = 0:0.05:1; % 5% Bins
    leg_h = []; leg_str = {}; 
    alpha_val = 0.5;
    
    fn = fieldnames(Results);
    for i=1:length(fn)
        s=fn{i}; 
        if ~strcmp(s,'NoBatt') && isfield(Results.(s).Data,'SoC')
            D = Results.(s).Data;
            
            histogram(D.SoC, edges, 'Normalization', 'probability', ...
                'FaceColor', Results.(s).Color, 'EdgeColor', 'none', ...
                'FaceAlpha', alpha_val, 'DisplayStyle', 'bar');
            
            % Dummy plot for legend
            h_dummy = plot(nan, nan, 's', 'MarkerFaceColor', Results.(s).Color, ...
                           'MarkerEdgeColor', 'none', 'MarkerSize', 8);
            
            leg_h(end+1) = h_dummy;
            leg_str{end+1} = s; 
            
            alpha_val = max(0.2, alpha_val - 0.1); 
        end
    end
    
    xlabel('SoC [0-1]'); ylabel('Probability'); 
    legend(leg_h, leg_str, 'Location', 'north', 'Box', 'off'); 
    xline(0.5, 'k:', 'Ideal LFP Center');
    grid on; set(gca,'TickDir','out'); box off;

    % SUB B: AVERAGE DAILY PROFILE
    subplot(1, 2, 2); hold on; 
    title('Average Daily Profile (0-24h)', 'FontSize', 12);
    hours = 0:0.5:23.5; 
    steps_per_day = 48; 
    
    for i=1:length(fn)
        s=fn{i}; 
        if ~strcmp(s,'NoBatt') && isfield(Results.(s).Data,'SoC')
            D = Results.(s).Data;
            soc_vec = D.SoC;
            % Reshape to get daily columns
            n_days = floor(length(soc_vec) / steps_per_day);
            if n_days > 0
                soc_matrix = reshape(soc_vec(1:n_days*steps_per_day), steps_per_day, n_days);
                soc_mean = mean(soc_matrix, 2); 
                
                plot(hours, soc_mean, 'Color', Results.(s).Color, 'LineWidth', 2.5, 'LineStyle', Results.(s).Style);
            end
        end
    end
    xlabel('Hour of Day [h]'); ylabel('Average SoC'); 
    xlim([0 24]); xticks(0:4:24);
    grid on; set(gca,'TickDir','out'); box off;
    
    %% --- PRINT FINAL TABLE ---
    print_comparison_table(Results, Cfg);
end

function print_comparison_table(Results, Cfg)
    % Calcolo fattore di scala annuale
    days_simulated = Cfg.HorizonHours / 24;
    scale = 365 / days_simulated;
    
    fprintf('\n');
    fprintf('======================================================================================================\n');
    fprintf('                      ANNUALIZED PROJECTIONS (Extrapolated from %.1f days)                            \n', days_simulated);
    fprintf('======================================================================================================\n');
    fprintf('| %-12s | %-14s | %-10s | %-14s | %-12s | %-12s |\n', ...
        'STRATEGY', 'COST (Year)', 'SAVINGS', 'DEGRAD (Year)', 'SOH (Year)', 'CYCLES(Year)');
    fprintf('|--------------|----------------|------------|----------------|--------------|--------------|\n');
    
    ref_cost = 0;
    if isfield(Results, 'NoBatt'), ref_cost = Results.NoBatt.Data.Net; end
    
    fn = fieldnames(Results);
    for i=1:length(fn)
        s = fn{i}; 
        D = Results.(s).Data;
        
        % 1. Economia Annualizzata
        cost_yr = D.Net * scale;
        
        % 2. Degrado Annualizzato
        if isfield(D, 'Z_tot'), z_sim = D.Z_tot; else, z_sim = 0; end
        z_yr = z_sim * scale;  
        
        % 3. SOH Futuro (dopo 1 anno)
        soh_proj = (1 - z_yr) * 100; 
        
        % 4. Cicli Annualizzati
        if isfield(D, 'EFC'), efc_yr = D.EFC * scale; else, efc_yr = 0; end
        
        % 5. Risparmio % (resta uguale, è una percentuale)
        sav_str = "---";
        if ref_cost ~= 0 && ~strcmp(s, 'NoBatt')
            sav_val = ((ref_cost - D.Net) / abs(ref_cost)) * 100;
            sav_str = sprintf('%+6.1f%%', sav_val);
        end
        
        % Stampa riga
        fprintf('| %-12s | %10.2f EUR | %10s | %10.5f     | %10.2f%%  | %10.1f   |\n', ...
            s, cost_yr, sav_str, z_yr, soh_proj, efc_yr);
    end
    fprintf('======================================================================================================\n');
    fprintf(' NOTE: "SOH (1 Year)" is a linear projection based on current usage intensity.\n');
    fprintf('======================================================================================================\n');
end