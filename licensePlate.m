clc;
clear;
close all;

%% Select and Load Image Folder
imageFolder = uigetdir(pwd, 'Select Image Folder');
if imageFolder == 0
    error('No folder selected. Exiting.');
end

% Get list of image files in the selected folder (support multiple formats)
imageFiles = dir(fullfile(imageFolder, '*.*'));
imageFiles = imageFiles(~[imageFiles.isdir]); % Exclude folders

% Filter only valid image extensions
validExtensions = {'.jpg', '.jpeg', '.png', '.bmp', '.tif', '.tiff'};
imageFiles = imageFiles(arrayfun(@(x) any(endsWith(lower(x.name), validExtensions)), imageFiles));

if isempty(imageFiles)
    error('No valid images found in the selected folder.');
end

%% Display All Images and Let the User Choose One
figure;
tiledlayout('flow');
for i = 1:length(imageFiles)
    imgPath = fullfile(imageFolder, imageFiles(i).name);
    img = imread(imgPath);
    nexttile;
    imshow(img);
    title(sprintf('%d: %s', i, imageFiles(i).name), 'Interpreter', 'none');
end

selectedIndex = input(sprintf('Select an image (1-%d): ', length(imageFiles)));
if selectedIndex < 1 || selectedIndex > length(imageFiles)
    error('Invalid selection. Exiting.');
end

imagePath = fullfile(imageFolder, imageFiles(selectedIndex).name);
originalImage = imread(imagePath);

%% Resize the Image if Too Small
[minHeight, minWidth] = deal(600, 800);
[height, width, ~] = size(originalImage);
if height < minHeight && width < minWidth
    scaleFactor = max(minHeight / height, minWidth / width);
    originalImage = imresize(originalImage, round([height, width] * scaleFactor));
end

%% Convert Image to HSV and Define Yellow Mask
hsvImage = rgb2hsv(originalImage);
hueChannel = hsvImage(:, :, 1);
saturationChannel = hsvImage(:, :, 2);
valueChannel = hsvImage(:, :, 3);

% Define the yellow color range in HSV
yellowMask = (hueChannel >= 0.1 & hueChannel <= 0.3) & ...
             (saturationChannel >= 0.4 & saturationChannel <= 1) & ...
             (valueChannel >= 0.4 & valueChannel <= 1);

% Remove small noise and close gaps
yellowMask = bwareaopen(yellowMask, 150);
yellowMask = imclose(yellowMask, strel('rectangle', [10, 10]));

%% Detect Potential License Plate Regions
stats = regionprops(yellowMask, 'BoundingBox', 'Area', 'Orientation');

% Filter regions based on size and aspect ratio
minArea = 3000;
maxArea = 30000;
aspectRatioRange = [2, 6];
plates = [];

% Mark all detected yellow regions
figure;
imshow(originalImage);
hold on;
title('Detected Yellow Regions');

for i = 1:length(stats)
    boundingBox = stats(i).BoundingBox;
    width = boundingBox(3);
    height = boundingBox(4);
    aspectRatio = width / height;
    if stats(i).Area > minArea && stats(i).Area < maxArea && ...
       aspectRatio > aspectRatioRange(1) && aspectRatio < aspectRatioRange(2)
        rectangle('Position', boundingBox, 'EdgeColor', 'r', 'LineWidth', 2);
        plates = [plates; stats(i)];
    end
end
hold off;

%% Verify if Any Plate Regions Were Found
if isempty(plates)
    error('No potential license plates detected. Try adjusting parameters.');
end

%% Extract, Align, and Process Each Plate
for i = 1:length(plates)
    boundingBox = plates(i).BoundingBox;
    dominantAngle = -plates(i).Orientation; % Negative to correct rotation
    
    % Crop the yellow region from the original image
    croppedPlate = imcrop(originalImage, boundingBox);
    
    % Rotate the cropped plate to align it horizontally
    alignedPlate = imrotate(croppedPlate, dominantAngle, 'bilinear', 'crop');
    
    % Resize and preprocess the plate for OCR
    targetSize = [100, 400];
    alignedPlate = imresize(alignedPlate, targetSize);
    GrayPlate = rgb2gray(alignedPlate);
    
    % Enhance the plate for better OCR
    GrayPlate = imadjust(GrayPlate);
    GrayPlate = imgaussfilt(GrayPlate, 2);
    GrayPlate = imsharpen(GrayPlate, 'Radius', 2, 'Amount', 0.5);
    GrayPlate = imbinarize(GrayPlate, 'adaptive', 'ForegroundPolarity', 'dark', 'Sensitivity', 0.24);
    GrayPlate = imclearborder(~GrayPlate);
    GrayPlate = bwareaopen(GrayPlate, 300);
    figure;
    imshow(GrayPlate);
    % Perform OCR
    ocrResults = ocr(GrayPlate, 'TextLayout', 'word');
    detectedText = strtrim(ocrResults.Text);
    
    % Sanitize the detected text
    numericText = regexprep(detectedText, '[^0-9]', ''); % Keep only numbers
    
    if length(numericText) >= 7 && length(numericText) <= 8
        fprintf('Detected License Plate: %s\n', numericText);
        
        % Overlay text on the original image
        figure;
        imshow(originalImage);
        hold on;
        rectangle('Position', boundingBox, 'EdgeColor', 'g', 'LineWidth', 2);
        text(boundingBox(1), boundingBox(2) - 10, numericText, 'Color', 'g', 'FontSize', 20, 'FontWeight', 'bold');
        title(sprintf('Detected License Plate: %s', numericText));
    else
        disp('Invalid license plate detected.');
    end
end
