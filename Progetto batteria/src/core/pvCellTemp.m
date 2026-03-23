function Tc = pvCellTemp(Ta, Pv_norm)
    % Modello NOCT Semplificato
    % Tc = Ta + (NOCT-20)/0.8 * S (dove S è kW/m2)
    % Assumiamo NOCT=45, quindi slope approx 20-25
    Tc = Ta + 20 * max(0, Pv_norm);
end