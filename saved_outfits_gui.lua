local HttpService = game:GetService("HttpService")
local TweenService = game:GetService("TweenService")
local UserInputService = game:GetService("UserInputService")
local CoreGui = game:GetService("CoreGui")

local TARGET_USERNAME = "frl_13k11"
local GUI_WIDTH = 620
local GUI_HEIGHT = 385
local REQUEST_DELAY = 0.35
local MAX_RETRIES = 4
local THUMB_SIZE = "150x150"

local requestFunc = (syn and syn.request) or (http and http.request) or http_request or request or (fluxus and fluxus.request)
if not requestFunc then
    error("Votre executor ne supporte pas les requêtes HTTP.")
end

local lastRequestAt = 0

local function sleepBetweenRequests()
    local now = os.clock()
    local diff = now - lastRequestAt
    if diff < REQUEST_DELAY then
        task.wait(REQUEST_DELAY - diff)
    end
    lastRequestAt = os.clock()
end

local function extractRetryDelay(headers)
    if type(headers) ~= "table" then
        return nil
    end
    for k, v in pairs(headers) do
        if tostring(k):lower() == "retry-after" then
            local num = tonumber(v)
            if num then
                return math.clamp(num, 1, 10)
            end
        end
    end
    return nil
end

local function requestJSON(url, method, body, retries)
    retries = retries or MAX_RETRIES

    for attempt = 1, retries do
        sleepBetweenRequests()

        local ok, response = pcall(function()
            return requestFunc({
                Url = url,
                Method = method or "GET",
                Headers = {
                    ["Accept"] = "application/json",
                    ["Content-Type"] = "application/json"
                },
                Body = body and HttpService:JSONEncode(body) or nil
            })
        end)

        if ok and response then
            local status = response.StatusCode or response.Status or response.status_code or 0
            local rawBody = response.Body or response.body or ""
            local headers = response.Headers or response.headers

            if status >= 200 and status < 300 then
                local success, decoded = pcall(function()
                    return HttpService:JSONDecode(rawBody)
                end)
                if success then
                    return decoded
                end
                return nil, "JSON decode failed"
            end

            if status == 429 then
                local retryDelay = extractRetryDelay(headers) or (attempt * 1.25)
                task.wait(retryDelay)
            elseif status >= 500 and status <= 599 then
                task.wait(attempt * 0.8)
            else
                return nil, "HTTP " .. tostring(status)
            end
        else
            task.wait(attempt * 0.7)
        end
    end

    return nil, "HTTP 429 / Too many requests"
end

local function resolveUserId(username)
    local data, err = requestJSON("https://users.roblox.com/v1/usernames/users", "POST", {
        usernames = {username},
        excludeBannedUsers = false
    })

    if not data or not data.data or not data.data[1] then
        return nil, err or "User not found"
    end

    return data.data[1].id
end

local function getUserOutfits(userId)
    local data, err = requestJSON("https://avatar.roblox.com/v1/users/" .. userId .. "/outfits?itemsPerPage=100", "GET")
    if not data then
        return nil, err
    end
    return data.data or {}
end

local function getOutfitDetails(outfitId)
    local data, err = requestJSON("https://avatar.roblox.com/v1/outfits/" .. outfitId .. "/details", "GET")
    if not data then
        return nil, err
    end
    return data
end

local function getOutfitThumbnail(outfitId)
    local url = "https://thumbnails.roblox.com/v1/users/outfits?userOutfitIds=" .. tostring(outfitId) .. "&size=" .. THUMB_SIZE .. "&format=Png&isCircular=false"
    local data = requestJSON(url, "GET", nil, 3)
    if not data or not data.data or not data.data[1] then
        return nil
    end
    return data.data[1].imageUrl
end

local function create(className, props)
    local obj = Instance.new(className)
    for k, v in pairs(props) do
        obj[k] = v
    end
    return obj
end

local function addCorner(parent, radius)
    local corner = Instance.new("UICorner")
    corner.CornerRadius = UDim.new(0, radius)
    corner.Parent = parent
    return corner
end

local function addStroke(parent, color, thickness, transparency)
    local stroke = Instance.new("UIStroke")
    stroke.Color = color or Color3.fromRGB(70, 70, 95)
    stroke.Thickness = thickness or 1
    stroke.Transparency = transparency or 0
    stroke.Parent = parent
    return stroke
end

pcall(function()
    local old = CoreGui:FindFirstChild("SavedOutfitsGui")
    if old then
        old:Destroy()
    end
end)

local screenGui = create("ScreenGui", {
    Name = "SavedOutfitsGui",
    ResetOnSpawn = false,
    ZIndexBehavior = Enum.ZIndexBehavior.Global
})

if gethui then
    screenGui.Parent = gethui()
elseif syn and syn.protect_gui then
    syn.protect_gui(screenGui)
    screenGui.Parent = CoreGui
else
    screenGui.Parent = CoreGui
end

local main = create("Frame", {
    Parent = screenGui,
    Size = UDim2.new(0, GUI_WIDTH, 0, GUI_HEIGHT),
    Position = UDim2.new(0.5, -GUI_WIDTH / 2, 0.5, -GUI_HEIGHT / 2),
    BackgroundColor3 = Color3.fromRGB(18, 18, 24),
    BorderSizePixel = 0
})
addCorner(main, 16)
addStroke(main, Color3.fromRGB(65, 65, 90), 1.2, 0.1)

local topBar = create("Frame", {
    Parent = main,
    Size = UDim2.new(1, 0, 0, 44),
    BackgroundColor3 = Color3.fromRGB(26, 26, 35),
    BorderSizePixel = 0
})
addCorner(topBar, 16)

create("Frame", {
    Parent = topBar,
    Size = UDim2.new(1, 0, 0, 16),
    Position = UDim2.new(0, 0, 1, -16),
    BackgroundColor3 = Color3.fromRGB(26, 26, 35),
    BorderSizePixel = 0
})

create("TextLabel", {
    Parent = topBar,
    BackgroundTransparency = 1,
    Size = UDim2.new(1, -96, 1, 0),
    Position = UDim2.new(0, 14, 0, 0),
    Font = Enum.Font.GothamBold,
    Text = "Roblox Saved Outfits",
    TextSize = 17,
    TextColor3 = Color3.fromRGB(255,255,255),
    TextXAlignment = Enum.TextXAlignment.Left
})

local closeButton = create("TextButton", {
    Parent = topBar,
    Size = UDim2.new(0, 28, 0, 28),
    Position = UDim2.new(1, -36, 0.5, -14),
    BackgroundColor3 = Color3.fromRGB(210, 80, 80),
    BorderSizePixel = 0,
    Text = "✕",
    Font = Enum.Font.GothamBold,
    TextSize = 15,
    TextColor3 = Color3.fromRGB(255,255,255)
})
addCorner(closeButton, 10)

local leftPanel = create("Frame", {
    Parent = main,
    Size = UDim2.new(0, 255, 1, -56),
    Position = UDim2.new(0, 10, 0, 46),
    BackgroundColor3 = Color3.fromRGB(24, 24, 32),
    BorderSizePixel = 0
})
addCorner(leftPanel, 14)

local rightPanel = create("Frame", {
    Parent = main,
    Size = UDim2.new(1, -275, 1, -56),
    Position = UDim2.new(0, 265, 0, 46),
    BackgroundColor3 = Color3.fromRGB(24, 24, 32),
    BorderSizePixel = 0
})
addCorner(rightPanel, 14)

local searchBox = create("TextBox", {
    Parent = leftPanel,
    Size = UDim2.new(1, -16, 0, 34),
    Position = UDim2.new(0, 8, 0, 8),
    BackgroundColor3 = Color3.fromRGB(35, 35, 46),
    BorderSizePixel = 0,
    ClearTextOnFocus = false,
    PlaceholderText = "Search outfit...",
    Text = "",
    Font = Enum.Font.Gotham,
    TextSize = 13,
    TextColor3 = Color3.fromRGB(255,255,255)
})
addCorner(searchBox, 10)

local scroll = create("ScrollingFrame", {
    Parent = leftPanel,
    Size = UDim2.new(1, -16, 1, -52),
    Position = UDim2.new(0, 8, 0, 44),
    BackgroundTransparency = 1,
    BorderSizePixel = 0,
    ScrollBarThickness = 4,
    CanvasSize = UDim2.new(0,0,0,0)
})

local listLayout = create("UIListLayout", {
    Parent = scroll,
    Padding = UDim.new(0, 8),
    SortOrder = Enum.SortOrder.LayoutOrder
})

local rightTitle = create("TextLabel", {
    Parent = rightPanel,
    BackgroundTransparency = 1,
    Size = UDim2.new(1, -16, 0, 28),
    Position = UDim2.new(0, 8, 0, 8),
    Font = Enum.Font.GothamBold,
    Text = "Loading...",
    TextSize = 18,
    TextColor3 = Color3.fromRGB(255,255,255),
    TextXAlignment = Enum.TextXAlignment.Left
})

local rightSub = create("TextLabel", {
    Parent = rightPanel,
    BackgroundTransparency = 1,
    Size = UDim2.new(1, -16, 0, 20),
    Position = UDim2.new(0, 8, 0, 34),
    Font = Enum.Font.Gotham,
    Text = "",
    TextSize = 12,
    TextColor3 = Color3.fromRGB(170,170,190),
    TextXAlignment = Enum.TextXAlignment.Left
})

local previewImage = create("ImageLabel", {
    Parent = rightPanel,
    Size = UDim2.new(0, 132, 0, 132),
    Position = UDim2.new(0, 8, 0, 62),
    BackgroundColor3 = Color3.fromRGB(34, 34, 45),
    BorderSizePixel = 0,
    Image = "",
    ScaleType = Enum.ScaleType.Fit
})
addCorner(previewImage, 12)

local previewFallback = create("TextLabel", {
    Parent = previewImage,
    Size = UDim2.new(1, 0, 1, 0),
    BackgroundTransparency = 1,
    Text = "No\nImage",
    Font = Enum.Font.GothamSemibold,
    TextSize = 18,
    TextColor3 = Color3.fromRGB(140,140,165),
    TextWrapped = true,
    Visible = true
})

local detailsBox = create("TextLabel", {
    Parent = rightPanel,
    Size = UDim2.new(1, -156, 0, 132),
    Position = UDim2.new(0, 148, 0, 62),
    BackgroundColor3 = Color3.fromRGB(31, 31, 42),
    BorderSizePixel = 0,
    Font = Enum.Font.Code,
    Text = "",
    TextSize = 13,
    TextColor3 = Color3.fromRGB(235,235,235),
    TextXAlignment = Enum.TextXAlignment.Left,
    TextYAlignment = Enum.TextYAlignment.Top,
    TextWrapped = false
})
addCorner(detailsBox, 12)

local detailsPadding = Instance.new("UIPadding")
detailsPadding.PaddingTop = UDim.new(0, 10)
detailsPadding.PaddingBottom = UDim.new(0, 10)
detailsPadding.PaddingLeft = UDim.new(0, 10)
detailsPadding.PaddingRight = UDim.new(0, 10)
detailsPadding.Parent = detailsBox

create("TextLabel", {
    Parent = rightPanel,
    BackgroundTransparency = 1,
    Size = UDim2.new(1, -16, 0, 20),
    Position = UDim2.new(0, 8, 0, 202),
    Font = Enum.Font.GothamBold,
    Text = "Assets",
    TextSize = 14,
    TextColor3 = Color3.fromRGB(255,255,255),
    TextXAlignment = Enum.TextXAlignment.Left
})

local assetsScroll = create("ScrollingFrame", {
    Parent = rightPanel,
    Size = UDim2.new(1, -16, 1, -230),
    Position = UDim2.new(0, 8, 0, 226),
    BackgroundColor3 = Color3.fromRGB(31, 31, 42),
    BorderSizePixel = 0,
    ScrollBarThickness = 4,
    CanvasSize = UDim2.new(0,0,0,0)
})
addCorner(assetsScroll, 12)

local assetsLayout = create("UIListLayout", {
    Parent = assetsScroll,
    Padding = UDim.new(0, 6),
    SortOrder = Enum.SortOrder.LayoutOrder
})

local dragging = false
local dragStart
local startPos

topBar.InputBegan:Connect(function(input)
    if input.UserInputType == Enum.UserInputType.MouseButton1 then
        dragging = true
        dragStart = input.Position
        startPos = main.Position
    end
end)

UserInputService.InputChanged:Connect(function(input)
    if dragging and input.UserInputType == Enum.UserInputType.MouseMovement then
        local delta = input.Position - dragStart
        main.Position = UDim2.new(startPos.X.Scale, startPos.X.Offset + delta.X, startPos.Y.Scale, startPos.Y.Offset + delta.Y)
    end
end)

UserInputService.InputEnded:Connect(function(input)
    if input.UserInputType == Enum.UserInputType.MouseButton1 then
        dragging = false
    end
end)

closeButton.MouseButton1Click:Connect(function()
    screenGui:Destroy()
end)

local outfitCache = {}
local outfitButtons = {}
local thumbnailMap = {}
local currentThumbnailToken = 0

local function updateScrollCanvas(scrollingFrame, layout, extra)
    task.wait()
    scrollingFrame.CanvasSize = UDim2.new(0, 0, 0, layout.AbsoluteContentSize.Y + (extra or 8))
end

local function clearButtons()
    for _, obj in ipairs(outfitButtons) do
        if obj and obj.Parent then
            obj:Destroy()
        end
    end
    outfitButtons = {}
end

local function clearAssets()
    for _, child in ipairs(assetsScroll:GetChildren()) do
        if not child:IsA("UIListLayout") and not child:IsA("UICorner") then
            child:Destroy()
        end
    end
end

local function setPreviewImage(url)
    previewImage.Image = url or ""
    previewFallback.Visible = not (url and url ~= "")
end

local function formatDetails(detail)
    local avatarType = tostring(detail.avatarType or "Unknown")
    local lines = {
        "ID: " .. tostring(detail.id or "Unknown"),
        "Type: " .. avatarType
    }

    if detail.scale then
        table.insert(lines, "Height: " .. tostring(detail.scale.height or "?"))
        table.insert(lines, "Width: " .. tostring(detail.scale.width or "?"))
        table.insert(lines, "Head: " .. tostring(detail.scale.head or "?"))
    end

    return table.concat(lines, "\n")
end

local function loadThumbnailForOutfit(outfitId, imageObject, fallbackObject)
    if thumbnailMap[outfitId] ~= nil then
        imageObject.Image = thumbnailMap[outfitId] or ""
        fallbackObject.Visible = thumbnailMap[outfitId] == false or thumbnailMap[outfitId] == nil or thumbnailMap[outfitId] == ""
        return
    end

    imageObject.Image = ""
    fallbackObject.Visible = true

    task.spawn(function()
        local imageUrl = getOutfitThumbnail(outfitId)
        thumbnailMap[outfitId] = imageUrl or false
        if imageObject and imageObject.Parent then
            imageObject.Image = imageUrl or ""
            fallbackObject.Visible = not imageUrl
        end
    end)
end

local function showOutfit(outfit)
    currentThumbnailToken += 1
    local myToken = currentThumbnailToken

    rightTitle.Text = outfit.name or "Unknown Outfit"
    rightSub.Text = "Outfit ID: " .. tostring(outfit.id)
    setPreviewImage(nil)
    detailsBox.Text = "Loading..."
    clearAssets()

    task.spawn(function()
        local imageUrl = thumbnailMap[outfit.id]
        if imageUrl == nil then
            imageUrl = getOutfitThumbnail(outfit.id)
            thumbnailMap[outfit.id] = imageUrl or false
        elseif imageUrl == false then
            imageUrl = nil
        end

        if myToken == currentThumbnailToken then
            setPreviewImage(imageUrl)
        end
    end)

    task.spawn(function()
        local detail, err = getOutfitDetails(outfit.id)
        if myToken ~= currentThumbnailToken then
            return
        end

        if not detail then
            if tostring(err):find("429", 1, true) then
                detailsBox.Text = "Roblox limite temporairement les requêtes.\nRéessaie dans quelques secondes."
            else
                detailsBox.Text = "Erreur: " .. tostring(err)
            end
            return
        end

        detailsBox.Text = formatDetails(detail)

        if detail.assets then
            for _, asset in ipairs(detail.assets) do
                create("TextLabel", {
                    Parent = assetsScroll,
                    Size = UDim2.new(1, -10, 0, 24),
                    BackgroundTransparency = 1,
                    Text = "• " .. tostring(asset.name or "Unknown") .. " (" .. tostring(asset.id or "?") .. ")",
                    Font = Enum.Font.Gotham,
                    TextSize = 12,
                    TextColor3 = Color3.fromRGB(235,235,235),
                    TextXAlignment = Enum.TextXAlignment.Left
                })
            end
        end

        updateScrollCanvas(assetsScroll, assetsLayout, 10)
    end)
end

local function createOutfitButton(outfit)
    local button = create("TextButton", {
        Parent = scroll,
        Size = UDim2.new(1, -4, 0, 74),
        BackgroundColor3 = Color3.fromRGB(34, 34, 46),
        BorderSizePixel = 0,
        Text = ""
    })
    addCorner(button, 12)

    local thumb = create("ImageLabel", {
        Parent = button,
        Size = UDim2.new(0, 58, 0, 58),
        Position = UDim2.new(0, 8, 0, 8),
        BackgroundColor3 = Color3.fromRGB(45, 45, 58),
        BorderSizePixel = 0,
        Image = "",
        ScaleType = Enum.ScaleType.Fit
    })
    addCorner(thumb, 10)

    local thumbFallback = create("TextLabel", {
        Parent = thumb,
        Size = UDim2.new(1, 0, 1, 0),
        BackgroundTransparency = 1,
        Text = "IMG",
        Font = Enum.Font.GothamBold,
        TextSize = 12,
        TextColor3 = Color3.fromRGB(140,140,165),
        Visible = true
    })

    create("TextLabel", {
        Parent = button,
        BackgroundTransparency = 1,
        Size = UDim2.new(1, -78, 0, 24),
        Position = UDim2.new(0, 72, 0, 12),
        Font = Enum.Font.GothamSemibold,
        Text = outfit.name or "Unknown Outfit",
        TextSize = 13,
        TextColor3 = Color3.fromRGB(255,255,255),
        TextXAlignment = Enum.TextXAlignment.Left
    })

    create("TextLabel", {
        Parent = button,
        BackgroundTransparency = 1,
        Size = UDim2.new(1, -78, 0, 18),
        Position = UDim2.new(0, 72, 0, 38),
        Font = Enum.Font.Gotham,
        Text = "ID: " .. tostring(outfit.id),
        TextSize = 11,
        TextColor3 = Color3.fromRGB(170,170,190),
        TextXAlignment = Enum.TextXAlignment.Left
    })

    loadThumbnailForOutfit(outfit.id, thumb, thumbFallback)

    button.MouseButton1Click:Connect(function()
        showOutfit(outfit)
    end)

    table.insert(outfitButtons, button)
end

local function refreshList(filterText)
    clearButtons()
    filterText = string.lower(filterText or "")

    for _, outfit in ipairs(outfitCache) do
        local name = string.lower(tostring(outfit.name or ""))
        if filterText == "" or string.find(name, filterText, 1, true) then
            createOutfitButton(outfit)
        end
    end

    updateScrollCanvas(scroll, listLayout, 8)
end

searchBox:GetPropertyChangedSignal("Text"):Connect(function()
    refreshList(searchBox.Text)
end)

rightTitle.Text = "Loading user..."
rightSub.Text = TARGET_USERNAME
detailsBox.Text = "Chargement des tenues..."

setPreviewImage(nil)

task.spawn(function()
    local userId, err = resolveUserId(TARGET_USERNAME)
    if not userId then
        rightTitle.Text = "Erreur"
        detailsBox.Text = tostring(err)
        return
    end

    local outfits, outfitsErr = getUserOutfits(userId)
    if not outfits then
        rightTitle.Text = "Erreur"
        detailsBox.Text = tostring(outfitsErr)
        return
    end

    outfitCache = outfits
    rightTitle.Text = TARGET_USERNAME
    rightSub.Text = "User ID: " .. tostring(userId) .. " | Outfits: " .. tostring(#outfitCache)

    if #outfitCache == 0 then
        detailsBox.Text = "Aucune tenue publique trouvée."
        return
    end

    refreshList("")
    showOutfit(outfitCache[1])
end)
