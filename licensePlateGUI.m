function licensePlateGUI()
    % Create the main figure
    fig = figure('Name', 'License Plate Detector', 'NumberTitle', 'off', 'Position', [100, 100, 800, 600]);
    
    % UI Controls
    uicontrol('Style', 'pushbutton', 'String', 'Select Image Folder', ...
              'Position', [20, 550, 150, 30], 'Callback', @selectFolder);
    
    imageList = uicontrol('Style', 'listbox', 'Position', [20, 100, 150, 400], ...
                          'Callback', @selectImage);
    
    processButton = uicontrol('Style', 'pushbutton', 'String', 'Process Image', ...
                              'Position', [20, 60, 150, 30], 'Callback', @processImage);
    
    ax = axes('Units', 'pixels', 'Position', [200, 50, 550, 500]);
    
    % Global variables
    imageFolder = '';
    imageFiles = [];
    selectedImage = '';
    
    function selectFolder(~, ~)
        imageFolder = uigetdir(pwd, 'Select Image Folder');
        if imageFolder == 0
            return;
        end
        
        % Get image files
        fileData = dir(fullfile(imageFolder, '*.*'));
        validExtensions = {'.jpg', '.jpeg', '.png', '.bmp', '.tif', '.tiff'};
        imageFiles = fileData(arrayfun(@(x) any(endsWith(lower(x.name), validExtensions)), fileData));
        
        if isempty(imageFiles)
            errordlg('No valid images found!', 'Error');
            return;
        end
        
        % Update listbox
        imageList.String = {imageFiles.name};
    end
    
    function selectImage(src, ~)
        selectedIndex = src.Value;
        if isempty(imageFiles)
            return;
        end
        selectedImage = fullfile(imageFolder, imageFiles(selectedIndex).name);
        imshow(imread(selectedImage), 'Parent', ax);
    end
    
    function processImage(~, ~)
        if isempty(selectedImage)
            errordlg('Please select an image first!', 'Error');
            return;
        end
         originalImage = imread(selectedImage);
        
        % Resize the Image if Too Small
        [minHeight, minWidth] = deal(600, 800);
        [height, width, ~] = size(originalImage);
        if height < minHeight && width < minWidth
            scaleFactor = max(minHeight / height, minWidth / width);
            originalImage = imresize(originalImage, round([height, width] * scaleFactor));
        end
        hsvImage = rgb2hsv(originalImage);
        hueChannel = hsvImage(:, :, 1);
        saturationChannel = hsvImage(:, :, 2);
        valueChannel = hsvImage(:, :, 3);
        
        % Yellow mask
        yellowMask = (hueChannel >= 0.1 & hueChannel <= 0.3) & ...
                     (saturationChannel >= 0.4 & saturationChannel <= 1) & ...
                     (valueChannel >= 0.4 & valueChannel <= 1);
        yellowMask = bwareaopen(yellowMask, 150);
        yellowMask = imclose(yellowMask, strel('rectangle', [10, 10]));
        
        % Detect regions
        stats = regionprops(yellowMask, 'BoundingBox', 'Area', 'Orientation');
        plates = [];
        minArea = 3000;
        maxArea = 30000;
        aspectRatioRange = [2, 6];
        
        % Detect valid plates
        for i = 1:length(stats)
            boundingBox = stats(i).BoundingBox;
            aspectRatio = boundingBox(3) / boundingBox(4);
            if stats(i).Area > minArea && stats(i).Area < maxArea && ...
               aspectRatio > aspectRatioRange(1) && aspectRatio < aspectRatioRange(2)
                plates = [plates; stats(i)];
            end
        end
        
        if isempty(plates)
            errordlg('No potential license plates detected!', 'Error');
            return;
        end
        
        % Display results
        imshow(originalImage, 'Parent', ax);
        hold(ax, 'on');
        
        for i = 1:length(plates)
            boundingBox = plates(i).BoundingBox;
            rectangle('Position', boundingBox, 'EdgeColor', 'r', 'LineWidth', 2, 'Parent', ax);
            
            croppedPlate = imcrop(originalImage, boundingBox);
            alignedPlate = imrotate(croppedPlate, -plates(i).Orientation, 'bilinear', 'crop');
            GrayPlate = rgb2gray(imresize(alignedPlate, [100, 400]));
             GrayPlate = imadjust(GrayPlate);
             GrayPlate = imgaussfilt(GrayPlate, 2);
            GrayPlate = imsharpen(GrayPlate, 'Radius', 2, 'Amount', 0.5);

              GrayPlate = imbinarize(GrayPlate, 'adaptive', 'ForegroundPolarity', 'dark', 'Sensitivity', 0.24);
            GrayPlate = imclearborder(~GrayPlate);
            GrayPlate = bwareaopen(GrayPlate, 300);
            
            % OCR Processing
            ocrResults = ocr(GrayPlate, 'TextLayout', 'word');
            detectedText = strtrim(regexprep(ocrResults.Text, '[^0-9]', ''));
            
            if length(detectedText) >= 7 && length(detectedText) <= 8
                text(boundingBox(1), boundingBox(2) - 10, detectedText, 'Color', 'g', 'FontSize', 12, 'FontWeight', 'bold', 'Parent', ax);
            end
        end
        hold(ax, 'off');
    end
end
