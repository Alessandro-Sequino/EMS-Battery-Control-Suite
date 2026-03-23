function [x_next, Info] = BatteryModel(x_current, P_cmd_kW, T_amb, Params, dt_hours)
% BATTERYMODEL Modello dinamico LFP (Versione Sicura)
% Include valori di default automatici per evitare crash se mancano parametri nel Launcher.

    %% 1. SAFETY CHECK (Airbag)
    % Se nel main_launcher manca qualcosa, usiamo questi valori standard
    if ~isfield(Params, 'beta_soc'), Params.beta_soc = 2.0; end
    if ~isfield(Params, 'beta_cyc'), Params.beta_cyc = 1.1; end
    if ~isfield(Params, 'Ea_cal'),   Params.Ea_cal = 30000; end
    if ~isfield(Params, 'k_cal0'),   Params.k_cal0 = 0.5; end
    if ~isfield(Params, 'gamma'),    Params.gamma = 1.5e-5; end
    if ~isfield(Params, 'kz_cyc'),   Params.kz_cyc = 3.0; end
    
    % Parametri Elettrici Base (se mancanti)
    if ~isfield(Params, 'R0'),       Params.R0 = 0.04; end
    if ~isfield(Params, 'R1'),       Params.R1 = 0.01; end
    if ~isfield(Params, 'C1'),       Params.C1 = 1000; end
    if ~isfield(Params, 'eta_ch'),   Params.eta_ch = 0.96; end
    if ~isfield(Params, 'eta_dis'),  Params.eta_dis = 0.96; end
    if ~isfield(Params, 'V_nom'),    Params.V_nom = 48; end

    %% 2. Setup Variabili
    SoC   = x_current(1);
    V_RC  = x_current(2);
    Z_tot = x_current(3);
    Z_cyc = x_current(4);
    Z_cal = x_current(5);
    E_nom = Params.E_nom; 
    
    %% 3. Modello Elettrico
    % OCV approssimata LFP
    ocv = 48 + (1.2 * SoC) - (0.5 * exp(-10*SoC)) + (0.3 * exp(-10*(1-SoC)));
    
    P_eff = P_cmd_kW;
    
    % Protezioni SoC
    if P_eff > 0 && SoC <= 0.05, P_eff = 0; end
    if P_eff < 0 && SoC >= 0.98, P_eff = 0; end
    
    % Corrente
    I = (P_eff * 1000) / Params.V_nom; 
    
    % Dinamica RC (Discretizzazione Esatta per stabilità)
    dt_sec = dt_hours * 3600;
    tau = Params.R1 * Params.C1;
    alpha = exp(-dt_sec / tau); 
    
    % Formula stabile: V_rc(k+1) = V_rc(k)*alpha + R1*I*(1-alpha)
    V_RC_next = V_RC * alpha + (Params.R1 * I) * (1 - alpha);
    
    % Tensione Terminale
    V_t = ocv - (I * Params.R0) - V_RC_next;
    
    % Coulomb Counting
    if I > 0
        dSoC = - (I * dt_hours) / (E_nom * 1000 / Params.V_nom) / Params.eta_dis;
    else
        dSoC = - (I * dt_hours * Params.eta_ch) / (E_nom * 1000 / Params.V_nom);
    end
    SoC_next = max(0, min(1, SoC + dSoC));
    
    %% 4. Degrado
    C_rate = abs(I) / (E_nom*1000/Params.V_nom);
    
    % Ciclico (Usa i parametri sicuri definiti sopra)
    dZ_cyc = Params.gamma * (C_rate ^ Params.beta_cyc) * dt_hours * Params.kz_cyc;
    
    % Calendariale (Usa T_amb corretta)
    T_kelvin = T_amb + 273.15;
    Arrhenius = exp(-Params.Ea_cal / (8.314 * T_kelvin));
    SoC_Stress = exp(Params.beta_soc * (SoC - 0.5)); 
    
    dZ_cal = Params.k_cal0 * Arrhenius * SoC_Stress * dt_hours;
    
    % Totali
    Z_cyc_next = Z_cyc + dZ_cyc;
    Z_cal_next = Z_cal + dZ_cal;
    Z_tot_next = Z_cyc_next + Z_cal_next;
    
    %% 5. Output
    x_next = [SoC_next; V_RC_next; Z_tot_next; Z_cyc_next; Z_cal_next];
    
    Info.P_eff = P_eff;
    Info.V_t = V_t;
    Info.I = I;
    Info.deg_step = (dZ_cyc + dZ_cal);
    Info.SOH = 1 - Z_tot_next;
end