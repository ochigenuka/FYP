% Clear workspace, close figures, and clear command window
clear all; close all; clc;

%% --- 1. DATA LOADING ---
filename = 'Augmented_Solar_Data.csv';

fprintf('Loading Augmented Data from %s...\n', filename);
opts = detectImportOptions(filename);
opts.VariableNamingRule = 'preserve';
fullTable = readtable(filename, opts);

%% --- 2. FEATURE ENGINEERING ---
% A. Extract Hour
% Check if '年份' (Year/Time) exists, otherwise use 1st column
if any(strcmp('年份', fullTable.Properties.VariableNames))
    timeData = datetime(fullTable.('年份')); 
else
    timeData = datetime(fullTable{:, 1});
end
Hour = hour(timeData);

% B. Target Variable (Assuming '光伏发电' or similar is in Column 7 based on your CSV)
% Adjust column index (7) if necessary
target_col_idx = 7; 
solar_raw = fullTable{:, target_col_idx};

% C. Create Lagged Solar Power (t-1)
Lagged_Solar = [solar_raw(1); solar_raw(1:end-1)];

% D. Extract Weather Variables (Temp, Hum, Radiation, etc.)
% Assuming cols 3 to 6 match your Python script (Tem, Hum, SurfRad, AtmRad)
WeatherVars = fullTable{:, 3:6}; 

% E. Identify Real vs Synthetic Rows (Column 8 'Is_Synthetic')
% If column 8 is 'Is_Synthetic', 0 = Real, 1 = Synthetic
is_synthetic = fullTable{:, 8}; 

% F. Combine: [Hour, 4 Weather Vars, Lagged_Solar, Target, Is_Synthetic]
dataCombined = [Hour, WeatherVars, Lagged_Solar, solar_raw, is_synthetic];
dataCombined = rmmissing(dataCombined); 

%% --- 3. SPLITTING & STANDARDIZATION ---
% Train on first 80% (Mixed Real + Synthetic)
TOTAL_SAMPLES = size(dataCombined, 1);
TRAIN_RATIO = 0.80;
TRAIN_SIZE = floor(TOTAL_SAMPLES * TRAIN_RATIO);

% Separate Train and Test Sets
trainData = dataCombined(1:TRAIN_SIZE, :);
testData_raw = dataCombined(TRAIN_SIZE+1:end, :);

% CRITICAL: Filter Test Set to keep ONLY Real Data (Is_Synthetic == 0)
real_indices = testData_raw(:, end) == 0;
testData_real = testData_raw(real_indices, :);

fprintf('Training on %d samples (Augmented).\n', size(trainData,1));
fprintf('Testing on %d samples (Real Data Only).\n', size(testData_real,1));

% Calculate Mean/Std from Training Data Only (to avoid data leakage)
% Columns 1-7 are features+target. Column 8 is flag (ignore for scaling).
mu = mean(trainData(:, 1:7));
sig = std(trainData(:, 1:7));

% Standardize Train Data
trainData_norm = (trainData(:, 1:7) - mu) ./ sig;

% Standardize Test Data (using Train stats)
testData_norm = (testData_real(:, 1:7) - mu) ./ sig;

% Prepare Network Inputs (Transposed for LSTM: Features x Time)
% Features: Columns 1-6 (Hour, Weather, Lag) -> Inputs
% Target: Column 7 (Solar) -> Response
XTrain = trainData_norm(:, 1:6)';
YTrain = trainData_norm(:, 7)';

XTest = testData_norm(:, 1:6)';
YTest_actual = testData_real(:, 7)'; % Keep raw for final comparison

%% --- 4. LSTM NETWORK SETUP ---
numFeatures = 6; % Hour, 4 Weather, Lag
numResponses = 1;
numHiddenUnits = 200;

layers = [ ...
    sequenceInputLayer(numFeatures)
    lstmLayer(numHiddenUnits, 'OutputMode', 'sequence')
    dropoutLayer(0.1)
    fullyConnectedLayer(numResponses)
    regressionLayer];

options = trainingOptions('adam', ...
    'MaxEpochs', 150, ...
    'GradientThreshold', 1, ...
    'InitialLearnRate', 0.005, ...
    'LearnRateSchedule', 'piecewise', ...
    'LearnRateDropPeriod', 100, ...
    'LearnRateDropFactor', 0.2, ...
    'Verbose', 0, ...
    'Plots', 'training-progress');

% Train the network
net = trainNetwork(XTrain, YTrain, layers, options);

%% --- 5. STATEFUL FORECASTING ---
net = resetState(net);
[net, ~] = predictAndUpdateState(net, XTrain); 

numTestSamples = size(XTest, 2);
YPred_std = zeros(1, numTestSamples);

for i = 1:numTestSamples
    [net, YPred_std(i)] = predictAndUpdateState(net, XTest(:,i));
end

% Un-standardize predictions (Target is at index 7 of mu/sig)
YPred_actual = (YPred_std * sig(7)) + mu(7);

%% --- 6. RESULTS & VISUALIZATION ---
MSE = mean((YPred_actual - YTest_actual').^2);
RMSE = sqrt(MSE);
[R_mat, ~] = corrcoef(YTest_actual, YPred_actual);
R_square = R_mat(1,2)^2;

fprintf('\n--- FINAL STANDARD LSTM METRICS (Augmented Data) ---\n');
fprintf('MSE: %.0f\n', MSE);
fprintf('Testing RMSE: %.2f\n', RMSE);
fprintf('R-squared: %.4f\n', R_square);

% Plot Results
figure('Color', 'w');
subplot(2,1,1);
plot(YTest_actual, 'b'); hold on;
plot(YPred_actual, 'r--');
title(['Standard LSTM on Augmented Data (R^2 = ', num2str(R_square, '%.4f'), ')']);
legend('Actual (Real Data)', 'Predicted');
grid on;

subplot(2,1,2);
scatter(YTest_actual, YPred_actual, 10, 'filled', 'MarkerFaceAlpha', 0.4);
xlabel('Actual Power'); ylabel('Predicted Power');
title('Regression Accuracy');
grid on;