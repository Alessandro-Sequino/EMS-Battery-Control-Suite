function [obs, log] = myResetFunction(varargin)
% MYRESETFUNCTION Centralizzata (Random Start + Parametri da Cfg)
    if nargin > 0, Cfg = varargin{1}; else, error('Cfg missing'); end

    % 1. Generazione Scenari
    [pv_fun, Ta_fun] = buildWeatherProfiles('seasonal_random', Cfg.HorizonHours, Cfg.Season, Cfg.Seed);
    ld_fun = buildStochasticLoad(Cfg.HorizonHours, Cfg.Season, Cfg.Seed+randi(999), Cfg.Load);

    % 2. Random Start
    SoC_init = 0.2 + 0.6 * rand();     
    x0 = [SoC_init; 0; 0; 0; 0]; 

    % 3. LoggedSignals (Prepariamo i dati per lo Step)
    log.State=x0; log.Time=0; log.Ts=Cfg.StepMinutes/60;
    log.PV_fun=pv_fun; log.Tamb_fun=Ta_fun; log.Load_fun=ld_fun;
    log.BattParams=Cfg.Batt; log.Costs=Cfg.Cost; 
    
    % RECUPERO PARAMETRI CENTRALIZZATI
    % Degrado
    if isfield(Cfg.Deg,'w_penalty'), log.w_deg=Cfg.Deg.w_penalty; else, log.w_deg=2000; end
    
    % Normalizzazione (Caricata da Cfg.Norm)
    if isfield(Cfg,'Norm'), log.Norm=Cfg.Norm; else, log.Norm.LoadRef=2.0; log.Norm.PV=Cfg.Batt.P_STC; end
    
    % Controllo (Caricato da Cfg.Ctrl)
    if isfield(Cfg,'Ctrl'), log.Ctrl=Cfg.Ctrl; else, log.Ctrl.RL_SoC_Pen=100; end

    % 4. Prima Osservazione
    t=0; Ta=Ta_fun(t); pv_norm=pv_fun(t); L_kw=ld_fun(t);
    T_pv = pvCellTemp(Ta, pv_norm);
    P_sun = Cfg.Batt.P_STC * max(0, pv_norm) * (1 - 0.0045*(T_pv - 25));
    
    % MODIFICA CHIAVE: Usiamo log.Norm.LoadRef invece di scrivere 2.0
    obs=[
        x0(1); 
        1-x0(3); 
        L_kw / log.Norm.LoadRef;   % <--- CENTRALIZZATO
        P_sun / Cfg.Batt.P_STC; 
        sin(0); 
        cos(0)
    ];
end