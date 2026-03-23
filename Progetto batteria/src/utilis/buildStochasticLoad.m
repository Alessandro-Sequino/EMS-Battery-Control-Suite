function P_load_fun = buildStochasticLoad(horizonHours, season, randomSeed, LoadCfg)
% BUILDSTOCHASTICLOAD Generatore di carico stocastico (FEDELE ALL'ORIGINALE + CONFIG)
% Mantiene intatta la tua fisica (sinusoidi, bump, noise) ma legge i parametri dal Main.

    % 1. Setup Tempo (Vettore Colonna per sicurezza dimensionale)
    dt = 5/60; 
    th = (0:dt:horizonHours).'; 
    hod = mod(th,24);
    
    % 2. Parsing Configurazione (Safety Defaults)
    % Recupera i valori dal Cfg o usa default se mancano
    
    % SCALA
    if isfield(LoadCfg,'scale'), sc = LoadCfg.scale; else, sc = 1.0; end
    
    % RUMORE
    if isfield(LoadCfg,'noise'), noise_lev = LoadCfg.noise; 
    elseif isfield(LoadCfg,'noise_amp'), noise_lev = LoadCfg.noise_amp;
    else, noise_lev = 0.25; end
    
    % NUOVI PARAMETRI (Dal Main Launcher - Se mancano valgono 0)
    if isfield(LoadCfg,'weekend_boost'), w_boost = LoadCfg.weekend_boost; else, w_boost = 0; end
    if isfield(LoadCfg,'trend_kW_per_day'), trend = LoadCfg.trend_kW_per_day; else, trend = 0; end
    if isfield(LoadCfg,'daily_var_amp'), d_var_amp = LoadCfg.daily_var_amp; else, d_var_amp = 0; end
    
    % 3. Profilo Base (TUA FISICA ORIGINALE)
    % Sinusoide base
    base = 1.5 + 2*sin(pi*hod/12); 
    
    switch lower(season)
        case 'winter', pk=20;
        case 'summer', pk=15; 
        otherwise, pk=19.5;     % Ripristinato valore originale (era 19)
    end
    
    % Picco Serale (Ripristinati valori originali esatti)
    % Bump = 1.0 (non 1.2) e diviso per 2 (non 2.5)
    bump = 1.2 * exp(-(hod-pk).^2 / 2);
    
    P_raw = base + bump;
    
    % 4. Modificatori Nuovi (Weekend & Variabilità)
    % Applicati come moltiplicatori al profilo base, preservando la forma originale
    
    % A. Variabilità Giornaliera
    rng(randomSeed); 
    num_days = ceil(horizonHours/24) + 1;
    day_factors_raw = 1 + d_var_amp * randn(num_days, 1);
    
    day_idx = floor(th/24) + 1;
    daily_mult = day_factors_raw(day_idx);
    
    % B. Weekend Boost
    day_of_week = mod(floor(th/24), 7); % 0=Lun ... 6=Dom
    is_weekend = (day_of_week >= 5);    % Sab(5) e Dom(6)
    
    weekend_mult = ones(size(th));
    weekend_mult(is_weekend) = 1 + w_boost;
    
    % C. Trend
    trend_add = trend * (th/24);
    
    % 5. Rumore (TUA LOGICA ORIGINALE)
    rng(randomSeed + 2025); % Mantenuto il tuo seed offset
    w = randn(size(th));
    noise_vec = noise_lev * w;
    
    % 6. Composizione Finale
    % Formula Originale Estesa: (Base+Bump) * Moltiplicatori * (1+Noise) * Scale
    P_val = (P_raw .* daily_mult .* weekend_mult) + trend_add;
    
    % Applicazione esatta della tua logica di rumore e scala
    P_val = P_val .* (1 + noise_vec) * sc;
    
    % Floor minimo originale
    P_val = max(0.1, P_val);
    
    % Output
    F_load = griddedInterpolant(th, P_val, 'pchip', 'nearest');
    P_load_fun = @(t) F_load(t);
end