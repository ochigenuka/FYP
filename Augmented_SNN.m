%% SNN Robustness Analysis on Augmented Data
clear; clc; close all;

%% --- 1. DATA LOADING ---
filename = 'Augmented_Solar_Data.csv';
fprintf('Loading Augmented Data: %s...\n', filename);

% Use detectImportOptions to handle potential Chinese headers safely
opts = detectImportOptions(filename);
opts.VariableNamingRule = 'preserve';
fullTable = readtable(filename, opts);

%% --- 2. FEATURE ENGINEERING ---
% 1. Extract Hour from Timestamp (Column 1)
% Checks if column is text or datetime and converts accordingly
try
    timeData = datetime(fullTable{:, 1}, 'InputFormat', 'yyyy-MM-dd HH:mm:ss');
catch
    % Fallback for generic formats
    timeData = datetime(fullTable{:, 1});
end
Hour = hour(timeData);

% 2. Target Variable: Power (Column 7)
solar_raw = fullTable{:, 7};

% 3. Create Lagged Feature (t-1) -> The "Hint"
Lagged_Solar = [solar_raw(1); solar_raw(1:end-1)];

% 4. Weather Variables (Columns 2-6)
WeatherVars = fullTable{:, 2:6};

% 5. Combine & Remove Missing Values (NaNs from Lag)
% Format: [Hour, Weather(1-5), Lag, Target]
dataCombined = [Hour, WeatherVars, Lagged_Solar, solar_raw];
dataCombined = rmmissing(dataCombined);

% Define Inputs (X) and Target (Y)
% Transpose (') is needed because Neural Nets in MATLAB expect [Features x Samples]
X = dataCombined(:, 1:7)'; 
Y = dataCombined(:, 8)';   

%% --- 3. TRAIN/TEST SPLIT ---
numSamples = size(X, 2);
trainRatio = 0.8;
numTrain = floor(numSamples * trainRatio);

XTrain = X(:, 1:numTrain);
YTrain = Y(:, 1:numTrain);
XTest  = X(:, numTrain+1:end);
YTest  = Y(:, numTrain+1:end);

%% --- 4. TRAIN SNN (Standard Neural Network) ---
fprintf('\nTraining SNN (With Lag) on Augmented Data...\n');

% Setup Network: 20 Hidden Neurons, Levenberg-Marquardt algo
net = fitnet(20, 'trainlm');

% We perform manual splitting, so disable internal random splitting
net.divideParam.trainRatio = 1.0; 
net.divideParam.valRatio   = 0.0;
net.divideParam.testRatio  = 0.0;

% Optional: Turn off the pop-up window for faster running
net.trainParam.showWindow  = true; 

% Train the Network
[net, tr] = train(net, XTrain, YTrain);

%% --- 5. PREDICTION & METRICS ---
YPred = net(XTest);

% Calculate R-Squared (R2)
SSR = sum((YTest - YPred).^2);
SST = sum((YTest - mean(YTest)).^2);
R2 = 1 - (SSR / SST);

% Calculate Mean Squared Error (MSE)
MSE = mean((YTest - YPred).^2);

fprintf('------------------------------------------------\n');
fprintf('SNN RESULTS (AUGMENTED DATA)\n');
fprintf('------------------------------------------------\n');
fprintf('R^2 Score : %.4f\n', R2);
fprintf('MSE       : %.0f\n', MSE);
fprintf('------------------------------------------------\n');

%% --- 6. VISUALIZATION ---
figure('Color', 'w', 'Position', [100 100 900 400]);

% Plot a subset (first 150 hours of test set) for clarity
subset = 150;
t = 1:subset;

plot(t, YTest(1:subset), 'k-', 'LineWidth', 1.5); hold on;
plot(t, YPred(1:subset), 'g--', 'LineWidth', 1.5);

title(sprintf('SNN Performance on Synthetic-Augmented Data (R^2 = %.4f)', R2), 'FontSize', 12);
xlabel('Time Steps (Hours)');
ylabel('Power Generation (kW)');
legend('Actual Power (Mixed)', 'SNN Prediction');
grid on;