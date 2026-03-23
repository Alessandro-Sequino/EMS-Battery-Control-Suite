function plot_simulation_results(Data, Cfg, Env, StrategyName)
% PLOT_SIMULATION_RESULTS - Professional Dashboard (English Version)
% Renders 3 Figures (Macro, Micro, Eco) with publication-quality style.

    if nargin < 4, StrategyName = 'Strategy Analysis'; end
    
    % --- COLOR PALETTE (Scientific Style) ---
    c.load    = [0.20, 0.25, 0.40]; % Dark Navy (Load)
    c.pv      = [0.95, 0.70, 0.10]; % Sun Yellow (PV)
    c.chg     = [0.40, 0.75, 0.35]; % Soft Green (Charge)
    c.dis     = [0.85, 0.35, 0.35]; % Soft Red (Discharge)
    c.grid_imp= [0.50, 0.50, 0.50]; % Grey (Import)
    c.grid_exp= [0.30, 0.65, 0.85]; % Cyan (Export)
    c.soc     = [0.15, 0.15, 0.15]; % Black (SoC)
    c.limit   = [0.80, 0.00, 0.00]; % Red (Limits)

    % Setup Variables
    T = Env.Time;
    has_batt = isfield(Data, 'SoC') && ~strcmpi(StrategyName, 'NoBattery');
    
    % Font Settings
    ft_tit = 12; ft_lab = 10;
    
    %% === FIGURE 1: MACRO BALANCE (Energy Flows) ===
    f1 = figure('Name', [StrategyName ' - Energy Balance'], 'Color', 'w', 'Position', [50, 50, 1000, 800]);
    sgtitle([StrategyName ': Energy Flow Analysis'], 'FontSize', 16, 'FontWeight', 'bold');
    
    ax1 = []; 
    
    % -- SUB 1: Scenario (Load vs PV) --
    ax1(1) = subplot(3,1,1); hold on;
    % Load (Light area below)
    area(T, Env.Load, 'FaceColor', c.load, 'EdgeColor', 'none', 'FaceAlpha', 0.15);
    plot(T, Env.Load, 'Color', c.load, 'LineWidth', 1.2, 'DisplayName', 'Load Profile');
    % PV (Solid area)
    area(T, Env.P_sun, 'FaceColor', c.pv, 'EdgeColor', 'none', 'FaceAlpha', 0.6, 'DisplayName', 'PV Generation');
    
    ylabel('Power [kW]', 'FontSize', ft_lab);
    title('Generation vs Consumption', 'FontSize', ft_tit);
    legend('Location','northeast','Orientation','horizontal','Box','off');
    grid on; set(gca,'TickDir','out'); box off;
    
    if has_batt
        % -- SUB 2: Battery Activity --
        ax1(2) = subplot(3,1,2); hold on;
        
        P_dis = max(0, Data.Pb); % Discharge (Positive)
        P_chg = min(0, Data.Pb); % Charge (Negative)
        
        area(T, P_dis, 'FaceColor', c.dis, 'EdgeColor', 'none', 'FaceAlpha', 0.7, 'DisplayName', 'Discharge');
        area(T, P_chg, 'FaceColor', c.chg, 'EdgeColor', 'none', 'FaceAlpha', 0.7, 'DisplayName', 'Charge');
        
        % Command line (if exists)
        if isfield(Data, 'P_cmd')
            plot(T, Data.P_cmd, 'k:', 'LineWidth', 1.0, 'DisplayName', 'Set-Point');
        end
        
        yline(0, 'k-', 'Alpha', 0.3);
        ylabel('Batt Power [kW]', 'FontSize', ft_lab);
        title('Battery Activity', 'FontSize', ft_tit);
        legend('Location','northeast','Orientation','horizontal','Box','off');
        grid on; set(gca,'TickDir','out'); box off;
    end
    
    % -- SUB 3: Grid Exchange --
    ax1(end+1) = subplot(3,1,3); hold on;
    area(T, max(0, Data.Grid), 'FaceColor', c.grid_imp, 'EdgeColor', 'none', 'FaceAlpha', 0.4, 'DisplayName', 'Import');
    area(T, min(0, Data.Grid), 'FaceColor', c.grid_exp, 'EdgeColor', 'none', 'FaceAlpha', 0.4, 'DisplayName', 'Export');
    plot(T, Data.Grid, 'k-', 'LineWidth', 0.5, 'HandleVisibility','off'); 
    
    ylabel('Grid Power [kW]', 'FontSize', ft_lab);
    xlabel('Time [hours]', 'FontSize', ft_lab);
    title('Grid Net Exchange', 'FontSize', ft_tit);
    legend('Location','northeast','Orientation','horizontal','Box','off');
    grid on; set(gca,'TickDir','out'); box off;
    
    linkaxes(ax1, 'x'); xlim([0 T(end)]);

    %% === FIGURE 2: MICRO PHYSICS (SoC & Volts) ===
    if has_batt
        f2 = figure('Name', [StrategyName ' - Battery Physics'], 'Color', 'w', 'Position', [150, 150, 900, 600]);
        sgtitle([StrategyName ': Internal Battery Dynamics'], 'FontSize', 16, 'FontWeight', 'bold');
        ax2 = [];
        
        % -- SUB 1: SoC with Limits --
        ax2(1) = subplot(2,1,1); hold on;
        % Safe Zone (Greenish background patch)
        y_fill = [Cfg.Batt.SoC_min, Cfg.Batt.SoC_max, Cfg.Batt.SoC_max, Cfg.Batt.SoC_min];
        x_fill = [T(1), T(1), T(end), T(end)];
        patch(x_fill, y_fill, [0.9 1 0.9], 'EdgeColor', 'none', 'FaceAlpha', 0.3, 'DisplayName', 'Safe Zone');
        
        plot(T, Data.SoC, 'Color', c.soc, 'LineWidth', 1.8, 'DisplayName', 'Real SoC');
        
        yline(Cfg.Batt.SoC_min, '--', 'Color', c.limit, 'LineWidth', 1, 'DisplayName', 'Min Limit');
        yline(Cfg.Batt.SoC_max, '--', 'Color', c.limit, 'LineWidth', 1, 'DisplayName', 'Max Limit');
        
        ylabel('SoC [0-1]', 'FontSize', ft_lab);
        ylim([-0.05 1.05]);
        title('State of Charge (SoC)', 'FontSize', ft_tit);
        legend('Location','southeast','Box','off');
        grid on; set(gca,'TickDir','out'); box off;
        
        % -- SUB 2: Voltage & Current (Dual Axis) --
        ax2(2) = subplot(2,1,2); 
        yyaxis left
        if isfield(Data, 'V_t')
            plot(T, Data.V_t, 'b-', 'LineWidth', 1.2);
            ylabel('Voltage [V]', 'FontSize', ft_lab);
            yline(Cfg.Batt.V_nom, 'b:', 'Alpha', 0.5);
        end
        set(gca, 'ycolor', 'b');
        
        yyaxis right
        if isfield(Data, 'I')
            plot(T, Data.I, 'r-', 'LineWidth', 1.0);
            ylabel('Current [A]', 'FontSize', ft_lab);
        end
        set(gca, 'ycolor', 'r');
        
        xlabel('Time [hours]', 'FontSize', ft_lab);
        title('Electrical Quantities (V, I)', 'FontSize', ft_tit);
        grid on; set(gca,'TickDir','out'); box off;
        
        linkaxes(ax2, 'x'); xlim([0 T(end)]);
    end

    %% === FIGURE 3: ECONOMY & AGING ===
    f3 = figure('Name', [StrategyName ' - Eco & Aging'], 'Color', 'w', 'Position', [250, 250, 900, 600]);
    sgtitle([StrategyName ': Economic & Aging Analysis'], 'FontSize', 16, 'FontWeight', 'bold');
    ax3 = [];
    
    % -- SUB 1: Degradation Breakdown --
    ax3(1) = subplot(2,1,1); hold on;
    if isfield(Data, 'Z_cyc_hist') && isfield(Data, 'Z_cal_hist')
        area(T, Data.Z_cyc_hist + Data.Z_cal_hist, 'FaceColor', [0.8 0.8 0.8], 'EdgeColor','none','FaceAlpha',0.3, 'DisplayName', 'Total Z_{tot}');
        plot(T, Data.Z_cyc_hist, 'Color', [0.8 0.4 0], 'LineWidth', 1.5, 'DisplayName', 'Cyclic (Z_{cyc})');
        plot(T, Data.Z_cal_hist, 'Color', [0.2 0.4 0.8], 'LineWidth', 1.5, 'DisplayName', 'Calendar (Z_{cal})');
        
        ylabel('Lost Capacity [fraction]', 'FontSize', ft_lab);
        title('Degradation Breakdown', 'FontSize', ft_tit);
        legend('Location','northwest','Box','off');
    else
        text(0.5,0.5,'Degradation Data Not Available','HorizontalAlignment','center');
    end
    grid on; set(gca,'TickDir','out'); box off;
    
    % -- SUB 2: Cumulative Costs --
    ax3(2) = subplot(2,1,2); hold on;
    yline(0, 'k-', 'LineWidth', 1);
    
    plot(T, Data.CostCum, 'k-', 'LineWidth', 1.5);
    
    if Data.Net > 0
        text(T(end)*0.05, max(Data.CostCum)*0.9, 'Net Expense', 'Color', 'r', 'FontWeight','bold');
    else
        text(T(end)*0.05, min(Data.CostCum)*0.9, 'Net Profit', 'Color', [0 0.5 0], 'FontWeight','bold');
    end
    
    ylabel('Cumulative [€]', 'FontSize', ft_lab);
    xlabel('Time [hours]', 'FontSize', ft_lab);
    title(['Economic Trend (Total: ' sprintf('%.2f €', Data.Net) ')'], 'FontSize', ft_tit);
    grid on; set(gca,'TickDir','out'); box off;
    
    linkaxes(ax3, 'x'); xlim([0 T(end)]);
end