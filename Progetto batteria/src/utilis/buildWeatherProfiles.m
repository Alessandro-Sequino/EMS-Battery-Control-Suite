function [pv_norm_fun, Tamb_fun] = buildWeatherProfiles(scenario, horizonHours, season, randomSeed)
    arguments
        scenario char {mustBeMember(scenario,{'seasonal_random','clear'})}
        horizonHours double
        season char
        randomSeed double
    end
    rng(randomSeed); dt = 5/60; th = (0:dt:horizonHours).';
    
    switch lower(season)
        case 'winter', sunrise=8; sunset=16; Tmean=5; Tamp=4; cloudBase=0.6;
        case 'spring', sunrise=6.5; sunset=19.5; Tmean=15; Tamp=6; cloudBase=0.8;
        case 'summer', sunrise=5.5; sunset=20.5; Tmean=25; Tamp=8; cloudBase=0.9;
        case 'autumn', sunrise=7; sunset=18; Tmean=14; Tamp=6; cloudBase=0.75;
    end
    
    day_len = sunset-sunrise;
    base_clear = @(t) max(0, sin(pi*(mod(t,24)-sunrise)/day_len));
    
    w = randn(size(th)); nf = zeros(size(w));
    for k=2:numel(w), nf(k)=0.95*nf(k-1)+0.05*w(k); end
    cloud = min(1, max(0, cloudBase + 0.3*nf));
    
    pv_val = cloud .* arrayfun(base_clear, th);
    Tamb_val = Tmean + Tamp*sin(2*pi*(th-10)/24) + 3*pv_val; % Correlazione
    
    pv_norm_fun = griddedInterpolant(th, pv_val, 'pchip','nearest');
    Tamb_fun = griddedInterpolant(th, Tamb_val, 'pchip','nearest');
end