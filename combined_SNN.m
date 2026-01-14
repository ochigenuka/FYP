%% SNN Comparison: With Lag vs. Without Lag (Updated with MSE)
clear; clc; close all;

%% --- 1. DATA LOADING ---
filenames = {'PV solar spring power gen.xlsx', 'PV solar summer power gen.xlsx', ...
             'PV solar autumn power gen.xlsx', 'PV solar winter power gen.xlsx'};

fullTable = table();
for i = 1:length(filenames)
    if isfile(filenames{i})
        fullTable = [fullTable; readtable(filenames{i}, 'VariableNamingRule', 'preserve')];
    end
end

% Feature Engineering
timeData = datetime(fullTable{:, 1}, 'InputFormat', 'yyyy/MM/dd HH:mm');
Hour = hour(timeData);
solar_raw = fullTable{:, 7};

% Create Lag (Memory)
Lagged_Solar = [solar_raw(1); solar_raw(1:end-1)]; 
WeatherVars = fullTable{:, 2:6};

TRAIN_RATIO = 0.8;
numTrain = floor(size(fullTable, 1) * TRAIN_RATIO);

%% --- 2. EXPERIMENT 1: SNN WITH LAG (The Hint) ---
fprintf('Training SNN WITH Lag...\n');
data1 = rmmissing([Hour, WeatherVars, Lagged_Solar, solar_raw]);
X1 = data1(:, 1:7); Y1 = data1(:, 8);

net1 = fitnet(20, 'trainlm'); 
net1.trainParam.showWindow = false;
net1 = train(net1, X1(1:numTrain,:)', Y1(1:numTrain,:)');

YPred1 = net1(X1(numTrain+1:end,:)')';
actual1 = Y1(numTrain+1:end);

% --- Calculate Metrics ---
rsq1 = 1 - sum((actual1 - YPred1).^2) / sum((actual1 - mean(actual1)).^2);
mse1 = mean((actual1 - YPred1).^2);  % <--- ADDED MSE CALCULATION

fprintf('Experiment 1 -> R^2: %.4f | MSE: %.4f\n', rsq1, mse1);

%% --- 3. EXPERIMENT 2: SNN WITHOUT LAG (No Hint) ---
fprintf('Training SNN WITHOUT Lag...\n');
data2 = rmmissing([Hour, WeatherVars, solar_raw]);
X2 = data2(:, 1:6); Y2 = data2(:, 7);

net2 = fitnet(20, 'trainlm'); 
net2.trainParam.showWindow = false;
net2 = train(net2, X2(1:numTrain,:)', Y2(1:numTrain,:)');

YPred2 = net2(X2(numTrain+1:end,:)')';
actual2 = Y2(numTrain+1:end);

% --- Calculate Metrics ---
rsq2 = 1 - sum((actual2 - YPred2).^2) / sum((actual2 - mean(actual2)).^2);
mse2 = mean((actual2 - YPred2).^2);  % <--- ADDED MSE CALCULATION

fprintf('Experiment 2 -> R^2: %.4f | MSE: %.4f\n', rsq2, mse2);

%% --- 4. RESULTS & VISUALIZATION ---
figure('Color', 'w', 'Name', 'SNN Performance Analysis');

% Bar Chart with Labels (R-Squared)
subplot(1,2,1);
hBar = bar([rsq1, rsq2], 0.6, 'FaceColor', [0.2 0.5 0.8]);
set(gca, 'XTickLabel', {'With Lag', 'Without Lag'});
ylabel('R-Squared Value');
title('SNN Accuracy Comparison');
grid on; ylim([0 1.2]);

% Add text labels on top of bars
text(1, rsq1 + 0.05, sprintf('R^2=%.3f\nMSE=%.0f', rsq1, mse1), 'Horiz','center', 'FontWeight','bold');
text(2, rsq2 + 0.05, sprintf('R^2=%.3f\nMSE=%.0f', rsq2, mse2), 'Horiz','center', 'FontWeight','bold');

% Line Plot Comparison
subplot(1,2,2);
plot(actual1(1:150), 'k', 'LineWidth', 1.5); hold on;
plot(YPred1(1:150), 'g--', 'LineWidth', 1);
plot(YPred2(1:150), 'r:', 'LineWidth', 1);
legend('Actual Power', 'SNN (With Lag)', 'SNN (No Lag)');
title('Predicting Power (Test Set Samples)');
xlabel('Time Steps'); ylabel('Power Units (kW)');
grid on;

% Add a text box with BOTH metrics
dim = [0.65 0.65 0.2 0.15];
str = {['With Lag:'], ...
       ['  R^2: ', num2str(rsq1, '%.4f')], ...
       ['  MSE: ', num2str(mse1, '%.2f')], ...
       [' '], ...
       ['No Lag:'], ...
       ['  R^2: ', num2str(rsq2, '%.4f')], ...
       ['  MSE: ', num2str(mse2, '%.2f')]};
annotation('textbox', dim, 'String', str, 'FitBoxToText','on', 'BackgroundColor', 'w', 'EdgeColor', 'k');