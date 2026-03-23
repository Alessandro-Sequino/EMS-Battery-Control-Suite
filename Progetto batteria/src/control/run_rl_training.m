function run_rl_training(Cfg)
% RUN_RL_TRAINING Avvia l'addestramento DDPG
% FIX STRUTTURALE APPLICATO:
% 1. Sostituite tutte le ReLU con Tanh (impedisce morte neuroni).
% 2. Inizializzazione 'glorot' (già presente, mantenuta).
% 3. Learning Rate Attore forzato a 1e-3 (shock therapy).
% 4. Rumore aumentato a 0.50.

    fprintf('--- AVVIO TRAINING RL (DDPG) - FIX STRUTTURALE ---\n');
    fprintf('Configurazione: %s | P_batt: %.1f kW | Durata: %d h\n', ...
        Cfg.Season, Cfg.Batt.P_max, Cfg.RL.EpisodeDuration);
    
    % 1. Definizione Osservazioni e Azioni
    obsInfo = rlNumericSpec([6 1]); 
    obsInfo.Name='Obs';
    obsInfo.LowerLimit = -inf; 
    obsInfo.UpperLimit = inf;
    
    actInfo = rlNumericSpec([1 1]); 
    actInfo.Name='Act'; 
    actInfo.LowerLimit = -1; 
    actInfo.UpperLimit = 1;
    
    % 2. Ambiente
    ResetHandle = @() myResetFunction(Cfg);
    StepHandle  = @(Action, LoggedSignals) myStepFunction(Action, LoggedSignals);
    env = rlFunctionEnv(obsInfo, actInfo, StepHandle, ResetHandle);
    
    % 3. CRITIC (MODIFICATO: ReLU -> Tanh)
    statePath = [
        featureInputLayer(6,'Normalization','none','Name','obs')
        fullyConnectedLayer(128,'Name','fc1')
        tanhLayer('Name','tanh1')             % <--- MODIFICA: Tanh
        fullyConnectedLayer(64,'Name','fc2')
        tanhLayer('Name','tanh2')             % <--- MODIFICA: Tanh
    ];
    actionPath = [
        featureInputLayer(1,'Normalization','none','Name','act')
        fullyConnectedLayer(64,'Name','fc3')
        tanhLayer('Name','tanh3')             % <--- MODIFICA: Tanh
    ];
    commonPath = [
        additionLayer(2,'Name','add')
        tanhLayer('Name','tanh4')             % Un'altra "Schiacciata" non lineare.
        fullyConnectedLayer(1,'Name','Qval')
    ];
    
    criticNet = layerGraph(statePath);    %Sto creando un oggetto grafico vuoto e ci metto dentro la prima strada
    criticNet = addLayers(criticNet, actionPath);  %Aggiunge gli altri pezzi (Azione e Common) nello stesso contenitore.
    criticNet = addLayers(criticNet, commonPath);
    
    % AGGIORNAMENTO CONNESSIONI (Attenzione: In questo momento, i pezzi sono nello stesso "sacchetto" ma non sono ancora collegati. Sono isole separate.)
    criticNet = connectLayers(criticNet,'tanh2','add/in1');  %Prende l'uscita dell'ultimo layer dello Stato (tanh2) e 
    criticNet = connectLayers(criticNet,'tanh3','add/in2');  %la collega al primo ingresso (in1) del layer di somma.
    
    % FIX: Creiamo il Critico
    critic = rlQValueFunction(criticNet, obsInfo, actInfo, ...      %non devo dimenticarmi: 
        'Observation', 'obs', 'Action', 'act');                  %criticNet: Il cervello fisico che hai appena cablato.

    % 4. ACTOR (MODIFICATO: ReLU -> Tanh)
    
    % Inizializzazione "Shock" (Glorot) - se non funziona manco così ci
    % rinuncio, vado a fare cinema con ADL
    outLayer = fullyConnectedLayer(1, 'Name', 'act_out', ...
        'WeightsInitializer', 'glorot', ... 
        'BiasInitializer', @(sz) zeros(sz));  %'BiasInitializer', ... zeros: Parte neutro. Non ha pregiudizi verso la carica o la scarica all'inizio.
    
    actorNet = [
        featureInputLayer(6,'Normalization','none','Name','obs')
        fullyConnectedLayer(128,'Name','fc1')
        tanhLayer('Name','tanh1')             % <--- MODIFICA: Tanh
        fullyConnectedLayer(64,'Name','fc2')
        tanhLayer('Name','tanh2')             % <--- MODIFICA: Tanh
        outLayer
        tanhLayer('Name','tanh')
    ];
    
    % FIX: Creiamo l'Attore
    actor = rlContinuousDeterministicActor(dlnetwork(actorNet), obsInfo, actInfo);

    % 5. AGENTE DDPG + OPZIONI
    agentOpts = rlDDPGAgentOptions(...
        'SampleTime', Cfg.StepMinutes*60, ...
        'TargetSmoothFactor', 1e-3, ...
        'DiscountFactor', 0.990, ... 
        'MiniBatchSize', 128, ...
        'ExperienceBufferLength', 1e5); 
    
    % --- FIX SHOCK: Forziamo Learning Rate a 1e-3 ---
    % Ignoriamo Cfg per essere sicuri che la rete si svegli
    % --- CENTRALIZZATO: Learning Rate da Cfg ---
    agentOpts.CriticOptimizerOptions = rlOptimizerOptions('LearnRate', Cfg.RL.LearnRateCritic, 'GradientThreshold', 1);   %'GradientThreshold': Se l'agente fa un errore madornale e prova a fare un aggiornamento matematico gigantesco 
    agentOpts.ActorOptimizerOptions  = rlOptimizerOptions('LearnRate', Cfg.RL.LearnRateActor,  'GradientThreshold', 1);   %(che distruggerebbe tutto quello che ha imparato),questo parametro taglia l'aggiornamento a 1. Evita le "esplosioni" numeriche.

    % --- CENTRALIZZATO: Rumore da Cfg (con fallback di sicurezza) ---
    if isfield(Cfg.RL, 'NoiseStd'), noiseVal = Cfg.RL.NoiseStd; else, noiseVal = 0.50; end

    agentOpts.NoiseOptions = rl.option.GaussianActionNoise;   
    agentOpts.NoiseOptions.StandardDeviation = noiseVal;
    agentOpts.NoiseOptions.StandardDeviationDecayRate = 1e-5;
    
    % Creazione Agente Finale
    agent = rlDDPGAgent(actor, critic, agentOpts);  % Assemblaggio Finale
    
    % 6. TRAINING
    cpPath = fullfile('agents', 'checkpoints');  %Gestione dei Salvataggi (Checkpoints)
    if ~exist(cpPath,'dir'), mkdir(cpPath); end  %Crea una cartella sicura (agents/checkpoints) dove salvare le versioni intermedie dell'agente.
    
    steps_per_hour = 60 / Cfg.StepMinutes; %Conversione del Tempo (Umano --> Macchina)
    max_steps = ceil(Cfg.RL.EpisodeDuration * steps_per_hour);
    
    trainOpts = rlTrainingOptions(...
        'MaxEpisodes', Cfg.RL.MaxEpisodes, ...
        'MaxStepsPerEpisode', max_steps, ...
        'ScoreAveragingWindowLength', 50, ...  %Questa opzione dice a MATLAB: "Non guardare il singolo episodio, fammi vedere la media degli ultimi 50 episodi". Serve a capire il trend reale (se sta imparando o no).
        'Plots', 'training-progress', ...
        'StopTrainingCriteria', 'AverageReward', ...
        'StopTrainingValue', Cfg.RL.StopValue, ...  % Target positivo (se hai applicato Grid Zero)
        'SaveAgentCriteria', 'EpisodeCount', ...
        'SaveAgentValue', 500, ...
        'SaveAgentDirectory', cpPath); 
    
    % 7. START
    trainingStats = train(agent, env, trainOpts);
    
    % 8. SAVE
    FileName = sprintf('Agent_DDPG_%s_W%.0f_H%dh_%s.mat', ...
        Cfg.Season, Cfg.Deg.w_penalty, Cfg.RL.EpisodeDuration, datestr(now,'mm-dd_HH-MM'));
    save(fullfile('agents', FileName), 'agent', 'trainingStats', 'Cfg');
    fprintf('Agente salvato in: agents/%s\n', FileName);
end