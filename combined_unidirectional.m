% Clear workspace, close figures, and clear command window
clear all; close all; clc;

%% --- 1. DATA LOADING AND MERGING ---
% List of seasonal files
filenames = {
    'PV solar spring power gen.xlsx', ...
    'PV solar summer power gen.xlsx', ...
    'PV solar autumn power gen.xlsx', ...
    'PV solar winter power gen.xlsx'
};

fullTable = table();
fprintf('Importing and Merging Seasonal Data...\n');

for i = 1:length(filenames)
    if isfile(filenames{i})
        % Read file - preserving headers for engineering
        opts = detectImportOptions(filenames{i});
        opts.VariableNamingRule = 'preserve';
        T_temp = readtable(filenames{i}, opts);
        
        % Append to the main table
        fullTable = [fullTable; T_temp];
        fprintf('Successfully added %s\n', filenames{i});
    else
        warning('File %s not found. Check filename extensions!', filenames{i});
    end
end

%% --- 2. FEATURE ENGINEERING ---
% A. Extract Hour from Time Index (Column 1)
% Note: If your data uses a different format, adjust 'InputFormat'
timeData = datetime(fullTable{:, 1}, 'InputFormat', 'yyyy/MM/dd HH:mm');
Hour = hour(timeData);

% B. Target Variable (Column 7: PV Power Generation)
solar_raw = fullTable{:, 7};

% C. Create Lagged Solar Power (t-1)
% This provides the model with the previous time step's power as a hint
Lagged_Solar = [solar_raw(1); solar_raw(1:end-1)];

% D. Extract Weather Variables (Columns 2 through 6)
WeatherVars = fullTable{:, 2:6};

% 3. Combine: [Hour, 5 Weather Vars, Lagged_Solar, Target]
% Total 7 Independent Variables (X) and 1 Dependent Variable (Y)
dataCombined = [Hour, WeatherVars, Lagged_Solar, solar_raw];
dataCombined = rmmissing(dataCombined); % Remove any sensor errors/NaNs

TOTAL_SAMPLES = size(dataCombined, 1);
TRAIN_RATIO = 0.80;
TRAIN_SIZE = floor(TOTAL_SAMPLES * TRAIN_RATIO);
TEST_SIZE = TOTAL_SAMPLES - TRAIN_SIZE;

%% --- 3. STANDARDIZATION ---
mu = mean(dataCombined(1:TRAIN_SIZE, :)); 
sig = std(dataCombined(1:TRAIN_SIZE, :)); 
dataStandardized = (dataCombined - mu) ./ sig;

% Prepare Matrices
XTrain = dataStandardized(1:TRAIN_SIZE, 1:7)';
YTrain = dataStandardized(1:TRAIN_SIZE, 8)';
XTest = dataStandardized(TRAIN_SIZE+1:end, 1:7)';
YTest_actual = dataCombined(TRAIN_SIZE+1:end, 8)';

%% --- 4. LSTM NETWORK SETUP ---
numFeatures = 7; 
numResponses = 1;
numHiddenUnits = 200;

layers = [ ...
    sequenceInputLayer(numFeatures)
    lstmLayer(numHiddenUnits, 'OutputMode', 'sequence')
    dropoutLayer(0.1) % Prevents overfitting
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
% We use predictAndUpdateState to maintain temporal memory
net = resetState(net);
[net, ~] = predictAndUpdateState(net, XTrain); 

YPred_std = zeros(1, TEST_SIZE);
for i = 1:TEST_SIZE
    [net, YPred_std(i)] = predictAndUpdateState(net, XTest(:,i));
end

% Un-standardize predictions
YPred_actual = (YPred_std * sig(8)) + mu(8);

%% --- 6. RESULTS & VISUALIZATION ---
% Calculate Metrics
RMSE = sqrt(mean((YPred_actual - YTest_actual').^2));
[R_mat, ~] = corrcoef(YTest_actual, YPred_actual);
R_square = R_mat(1,2)^2;

fprintf('\n--- FINAL PERFORMANCE METRICS ---\n');
fprintf('Testing RMSE: %.2f\n', RMSE);
fprintf('R-squared: %.4f\n', R_square);

% Plot 1: Time Series Comparison
figure('Color', 'w', 'Position', [100, 100, 800, 400]);
subplot(2,1,1);
plot(YTest_actual, 'b'); hold on;
plot(YPred_actual, 'r--');
title(['Time Series Forecast (R^2 = ', num2str(R_square, '%.4f'), ')']);
legend('Actual', 'Predicted');
grid on;

% Plot 2: Scatter Plot (Regression Accuracy)
subplot(2,1,2);
scatter(YTest_actual, YPred_actual, 10, 'filled', 'MarkerFaceAlpha', 0.4);
hold on;
refLine = [min(YTest_actual), max(YTest_actual)];
plot(refLine, refLine, 'k--', 'LineWidth', 2);
xlabel('Actual Power'); ylabel('Predicted Power');
title('Regression Accuracy: Predicted vs. Actual');
grid on;