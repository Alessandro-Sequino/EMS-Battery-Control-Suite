function [NextObs, Reward, IsDone, LoggedSignals] = myStepFunction(Action, LoggedSignals)
% MYSTEPFUNCTION Centralizzata
% Legge tutti i parametri (Norm, Pesi) da LoggedSignals/Cfg
    P = LoggedSignals.BattParams;
    Costs = LoggedSignals.Costs;
    dt = LoggedSignals.Ts;
    w_deg = LoggedSignals.w_deg; 
    
    % --- RECUPERO PARAMETRI CENTRALIZZATI ---
    Norm = LoggedSignals.Norm;   % Contiene LoadRef, PV
    Ctrl = LoggedSignals.Ctrl;   % Contiene RL_SoC_Pen
    
    % 1. Avanzamento Tempo
    LoggedSignals.Time = LoggedSignals.Time + dt;
    t = LoggedSignals.Time;
    
    % 2. Recupero Dati Scenario
    Ta = LoggedSignals.Tamb_fun(t);
    pv_norm = LoggedSignals.PV_fun(t); 
    L_kw = LoggedSignals.Load_fun(t);
    
    % 3. Termica Separata
    T_pv = pvCellTemp(Ta, pv_norm); 
    T_batt = Ta; 
    
    % 4. Calcolo PV
    P_sun = P.P_STC * max(0, pv_norm) * (1 - 0.0045*(T_pv - 25));
    
    % 5. Fisica Batteria
    P_cmd = Action * P.P_max; 
    [x_next, Info] = BatteryModel(LoggedSignals.State, P_cmd, T_batt, P, dt);
    
    % 6. Bilancio e Reward
    Grid = L_kw - P_sun - Info.P_eff;
    
    Cost_energy = (max(0,Grid)*Costs.Buy - max(0,-Grid)*Costs.Sell) * dt;
    Cost_deg = Info.deg_step * w_deg * dt; 
    
    % Penalità bordi SoC (PARAMETRICA)
    Pen_SoC = 0;
    if x_next(1) < 0.10
        Pen_SoC = Ctrl.RL_SoC_Pen * (0.10 - x_next(1))^2; 
    elseif x_next(1) > 0.95
        Pen_SoC = Ctrl.RL_SoC_Pen * (x_next(1) - 0.95)^2; 
    end
    
    Reward = -(Cost_energy + Cost_deg + Pen_SoC);
    
   
    
    % ============================================================
    % >>> INIZIO BLOCCO DEBUG  <<<
    % Stampa ogni 12 ore simulate (altrimenti mi intasa tutto)
    if mod(t, 12) < dt 
        fprintf('Time: %6.1fh | Act: %6.4f | SoC: %4.2f | Rw: %6.2f | Grid: %5.2f\n', ...
            t, Action, x_next(1), Reward, Grid);
    end
    % ============================================================
    % 7. Aggiornamento Stato
    LoggedSignals.State = x_next;
    
    % --- OSSERVAZIONE CENTRALIZZATA ---
    NextObs = [
        x_next(1);                  
        1 - x_next(3);              
        L_kw / Norm.LoadRef;        
        P_sun / P.P_STC;            
        sin(2*pi*t/24); 
        cos(2*pi*t/24)
    ];
    
    IsDone = false; 
end 