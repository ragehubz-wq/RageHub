--[[
	Neverwite Key UI Library
	Modern dark UI with red branding
]]

local function parentGui(gui, preferredParent)
	local function tryParent(target)
		if not target then return false end
		return pcall(function()
			gui.Parent = target
		end)
	end

	if preferredParent and tryParent(preferredParent) then
		return
	end

	local getHidden = gethui or get_hidden_gui
	if getHidden then
		local ok, result = pcall(getHidden)
		if ok and result and tryParent(result) then
			return
		end
	end

	if tryParent(game:GetService("CoreGui")) then
		return
	end

	local lp = game:GetService("Players").LocalPlayer
	if lp then
		local pg = lp:FindFirstChildOfClass("PlayerGui") or lp:WaitForChild("PlayerGui", 5)
		if tryParent(pg) then
			return
		end
	end

	gui:Destroy()
	error("Unable to open key window.", 0)
end

local TweenService = game:GetService("TweenService")
local UserInputService = game:GetService("UserInputService")

-- Fonts
local FontRegular = Font.new("rbxasset://fonts/families/GothamSSm.json", Enum.FontWeight.SemiBold, Enum.FontStyle.Normal)
local FontBold    = Font.new("rbxasset://fonts/families/GothamSSm.json", Enum.FontWeight.Bold, Enum.FontStyle.Normal)

-- Modern Dark + Red Palette
local Colors = {
	Bg          = Color3.fromRGB(12, 12, 14),
	Surface     = Color3.fromRGB(18, 18, 21),
	Surface2    = Color3.fromRGB(26, 26, 30),
	Surface3    = Color3.fromRGB(34, 34, 39),
	Border      = Color3.fromRGB(48, 48, 55),
	Text        = Color3.fromRGB(245, 245, 250),
	TextDim     = Color3.fromRGB(160, 160, 170),
	TextMuted   = Color3.fromRGB(110, 110, 120),
	Accent      = Color3.fromRGB(255, 59, 74),      -- Neverwite Red
	AccentSoft  = Color3.fromRGB(255, 90, 105),
	Success     = Color3.fromRGB(80, 220, 140),
	Warning     = Color3.fromRGB(255, 195, 80),
	Error       = Color3.fromRGB(255, 85, 95),
}

local TweenInfos = {
	[0.08] = TweenInfo.new(0.08, Enum.EasingStyle.Sine, Enum.EasingDirection.Out),
	[0.12] = TweenInfo.new(0.12, Enum.EasingStyle.Sine, Enum.EasingDirection.Out),
	[0.15] = TweenInfo.new(0.15, Enum.EasingStyle.Quad, Enum.EasingDirection.Out),
	[0.22] = TweenInfo.new(0.22, Enum.EasingStyle.Quad, Enum.EasingDirection.Out),
}

local WaveTween = TweenInfo.new(2.8, Enum.EasingStyle.Sine, Enum.EasingDirection.InOut, -1, true)

local IconFolders = {"neverwite/menu", "neverwite/menu/icons"}
local Icons = {
	Key      = "fa6-solid--key.png",
	Discord  = "akar-icons--discord-fill.png",
	Wordmark = "neverwite-wordmark.png" -- you can replace with your own asset
}

return {
	Create = function(config)
		config = config or {}
		local isMobile = UserInputService.TouchEnabled
		local scaleFactor = isMobile and 0.92 or 1

		local btnH = isMobile and 46 or 36
		local inputH = isMobile and 46 or 38
		local contentStartY = 98 + (inputH - 38)
		local btnRowY = contentStartY + inputH + 10
		local discordY = btnRowY + btnH + 10
		local windowH = discordY + btnH + 18

		-- Root
		local screenGui = Instance.new("ScreenGui")
		screenGui.Name = "NeverwiteKeyUI"
		screenGui.IgnoreGuiInset = not isMobile
		if isMobile then
			screenGui.SafeAreaCompatibility = Enum.SafeAreaCompatibility.None
		end
		screenGui.ResetOnSpawn = false
		screenGui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
		screenGui.DisplayOrder = 2147483647
		parentGui(screenGui, config.Parent)

		-- Viewport (for clamping)
		local viewport = Instance.new("Frame")
		viewport.Name = "Viewport"
		viewport.Size = UDim2.fromScale(1, 1)
		viewport.BackgroundTransparency = 1
		viewport.BorderSizePixel = 0
		viewport.Active = false
		viewport.ZIndex = 0
		viewport.Parent = screenGui

		-- Main Window
		local window = Instance.new("Frame")
		window.Name = "Window"
		window.AnchorPoint = Vector2.new(0.5, 0.5)
		window.Position = UDim2.fromScale(0.5, 0.5)
		window.Size = UDim2.fromOffset(340, windowH)
		window.BackgroundColor3 = Colors.Bg
		window.BorderSizePixel = 0
		window.Active = true
		window.Parent = screenGui

		local uiScale = Instance.new("UIScale")
		uiScale.Scale = scaleFactor
		uiScale.Parent = window

		local corner = Instance.new("UICorner")
		corner.CornerRadius = UDim.new(0, 14)
		corner.Parent = window

		-- Soft border
		local stroke = Instance.new("UIStroke")
		stroke.Color = Colors.Border
		stroke.Thickness = 1
		stroke.Transparency = 0.55
		stroke.Parent = window

		-- State
		local connections = {}
		local tweens = {}
		local deferred = {}
		local buttons = {}
		local alive = true
		local locked = false
		local dragging = false
		local dragInput = nil
		local dragStart = Vector2.zero
		local startPos = window.Position
		local targetPos = window.Position
		local layoutDirty = false
		local layoutQueued = false

		local api = {}

		local function connect(signal, fn)
			table.insert(connections, signal:Connect(function(...)
				if alive then fn(...) end
			end))
		end

		local function defer(fn)
			local thread = task.defer(function()
				pcall(fn)
				deferred[coroutine.running()] = nil
			end)
			deferred[thread] = true
		end

		local function safeTween(obj, props, duration)
			if tweens[obj] then
				tweens[obj]:Cancel()
				tweens[obj] = nil
			end
			local needs = false
			for k, v in props do
				if obj[k] ~= v then
					needs = true
					break
				end
			end
			if not needs then return end
			local t = TweenService:Create(obj, TweenInfos[duration] or TweenInfos[0.12], props)
			tweens[obj] = t
			t:Play()
		end

		local function updateLayout()
			if not alive then return end
			local size = viewport.AbsoluteSize
			if size.X <= 0 or size.Y <= 0 then
				window.Position = targetPos
				return
			end

			local pad = math.min(10, size.X / 4, size.Y / 4)
			local scale = math.min(scaleFactor, (size.X - pad * 2) / 340, (size.Y - pad * 2) / windowH)
			local halfW = 340 * scale / 2
			local halfH = windowH * scale / 2

			local x = size.X * targetPos.X.Scale + targetPos.X.Offset
			local y = size.Y * targetPos.Y.Scale + targetPos.Y.Offset

			x = math.clamp(x, halfW + pad, math.max(halfW + pad, size.X - halfW - pad))
			y = math.clamp(y, halfH + pad, math.max(halfH + pad, size.Y - halfH - pad))

			-- Keyboard avoidance (mobile)
			if isMobile and UserInputService.OnScreenKeyboardVisible then
				local kbPos = UserInputService.OnScreenKeyboardPosition - viewport.AbsolutePosition
				local kbSize = UserInputService.OnScreenKeyboardSize
				if kbSize.X > 0 and kbSize.Y > 0 then
					local winLeft = x - halfW
					local winRight = x + halfW
					local winTop = y - halfH
					local winBottom = y + halfH
					local kbLeft, kbRight = kbPos.X, kbPos.X + kbSize.X
					local kbTop, kbBottom = kbPos.Y, kbPos.Y + kbSize.Y

					if winRight > kbLeft and winLeft < kbRight and winBottom > kbTop and winTop < kbBottom then
						-- Prefer move above keyboard
						local preferredY = kbTop - halfH - 12
						if preferredY > halfH + pad then
							y = preferredY
						end
					end
				end
			end

			uiScale.Scale = scale
			window.Position = UDim2.fromOffset(x, y)
		end

		local function queueLayout()
			layoutDirty = true
			if layoutQueued then return end
			layoutQueued = true
			defer(function()
				layoutQueued = false
				if dragging then return end
				for _, b in buttons do
					if b.Down then return end
				end
				layoutDirty = false
				updateLayout()
			end)
		end

		local function setButtonVisual(btnState, duration)
			local textCol = locked and Colors.TextMuted or Colors.Text
			local bg
			if locked then
				bg = Colors.Surface
			elseif btnState.Down then
				bg = Colors.Surface3
			elseif btnState.Over then
				bg = Colors.Surface2
			else
				bg = Colors.Surface
			end

			safeTween(btnState.Item, {BackgroundColor3 = bg, TextColor3 = textCol}, duration or 0.12)
			local s = 1
			if not locked then
				if btnState.Down then s = 0.97
				elseif btnState.Over then s = 1.03 end
			end
			safeTween(btnState.Scale, {Scale = s}, duration or 0.12)
			if btnState.Caption then
				safeTween(btnState.Caption, {TextColor3 = textCol}, duration or 0.12)
			end
			if btnState.Icon then
				safeTween(btnState.Icon, {ImageColor3 = textCol}, duration or 0.12)
			end
		end

		local function setLocked(state)
			if not alive then return end
			locked = state
			for _, b in buttons do
				b.Over = false
				b.Down = nil
				b.Item.Interactable = not state
				b.Item.Selectable = not state
				setButtonVisual(b, 0.15)
			end
		end

		-- ========== Brand / Logo ==========
		local brand = Instance.new("Frame")
		brand.Name = "Brand"
		brand.AnchorPoint = Vector2.new(0.5, 0)
		brand.Position = UDim2.new(0.5, 0, 0, 22)
		brand.Size = UDim2.fromOffset(260, 52)
		brand.BackgroundTransparency = 1
		brand.BorderSizePixel = 0
		brand.ZIndex = 2
		brand.Parent = window

		-- Soft red glow behind logo
		local glow = Instance.new("Frame")
		glow.Name = "Glow"
		glow.AnchorPoint = Vector2.new(0.5, 0.5)
		glow.Position = UDim2.fromScale(0.5, 0.5)
		glow.Size = UDim2.fromOffset(180, 36)
		glow.BackgroundColor3 = Colors.Accent
		glow.BackgroundTransparency = 0.88
		glow.BorderSizePixel = 0
		glow.ZIndex = 1
		glow.Parent = brand
		local glowCorner = Instance.new("UICorner")
		glowCorner.CornerRadius = UDim.new(1, 0)
		glowCorner.Parent = glow

		-- Main title (text fallback if no wordmark image)
		local title = Instance.new("TextLabel")
		title.Name = "Title"
		title.Size = UDim2.fromScale(1, 1)
		title.BackgroundTransparency = 1
		title.BorderSizePixel = 0
		title.FontFace = FontBold
		title.Text = "Neverwite"
		title.TextSize = 28
		title.TextColor3 = Colors.Accent
		title.TextXAlignment = Enum.TextXAlignment.Center
		title.ZIndex = 3
		title.Parent = brand

		-- Subtle shine gradient on title
		local titleGrad = Instance.new("UIGradient")
		titleGrad.Color = ColorSequence.new({
			ColorSequenceKeypoint.new(0, Color3.fromRGB(255, 80, 95)),
			ColorSequenceKeypoint.new(0.45, Color3.fromRGB(255, 140, 150)),
			ColorSequenceKeypoint.new(0.55, Color3.fromRGB(255, 255, 255)),
			ColorSequenceKeypoint.new(0.65, Color3.fromRGB(255, 140, 150)),
			ColorSequenceKeypoint.new(1, Color3.fromRGB(255, 80, 95)),
		})
		titleGrad.Rotation = 15
		titleGrad.Offset = Vector2.new(-0.9, 0)
		titleGrad.Parent = title

		-- Status
		local status = Instance.new("TextLabel")
		status.Name = "Status"
		status.AnchorPoint = Vector2.new(0.5, 0)
		status.Position = UDim2.new(0.5, 0, 0, 72)
		status.Size = UDim2.new(1, -28, 0, 18)
		status.BackgroundTransparency = 1
		status.BorderSizePixel = 0
		status.FontFace = FontRegular
		status.TextSize = 13
		status.Text = ""
		status.TextColor3 = Colors.Warning
		status.TextTruncate = Enum.TextTruncate.AtEnd
		status.Visible = false
		status.ZIndex = 3
		status.Parent = window

		function api:SetStatus(text, kind)
			if not alive then return end
			status.Text = text or ""
			status.TextColor3 = Colors[kind or "Warning"] or Colors.Warning
			status.Visible = (text ~= nil and text ~= "")
		end

		-- Key Input
		local keyHolder = Instance.new("Frame")
		keyHolder.Name = "KeyHolder"
		keyHolder.Position = UDim2.fromOffset(16, contentStartY)
		keyHolder.Size = UDim2.new(1, -32, 0, inputH)
		keyHolder.BackgroundColor3 = Colors.Surface
		keyHolder.BorderSizePixel = 0
		keyHolder.ZIndex = 3
		keyHolder.Parent = window
		local keyCorner = Instance.new("UICorner")
		keyCorner.CornerRadius = UDim.new(0, 10)
		keyCorner.Parent = keyHolder
		local keyStroke = Instance.new("UIStroke")
		keyStroke.Color = Colors.Border
		keyStroke.Thickness = 1
		keyStroke.Transparency = 0.4
		keyStroke.Parent = keyHolder

		local keyIcon = Instance.new("ImageLabel")
		keyIcon.Name = "KeyIcon"
		keyIcon.AnchorPoint = Vector2.new(0, 0.5)
		keyIcon.Position = UDim2.new(0, 12, 0.5, 0)
		keyIcon.Size = UDim2.fromOffset(18, 18)
		keyIcon.BackgroundTransparency = 1
		keyIcon.ImageColor3 = Colors.TextDim
		keyIcon.ScaleType = Enum.ScaleType.Fit
		keyIcon.Visible = false
		keyIcon.ZIndex = 4
		keyIcon.Parent = keyHolder

		local keyBox = Instance.new("TextBox")
		keyBox.Name = "Key"
		keyBox.Position = UDim2.fromOffset(12, 0)
		keyBox.Size = UDim2.new(1, -24, 1, 0)
		keyBox.BackgroundTransparency = 1
		keyBox.ClearTextOnFocus = false
		keyBox.MultiLine = false
		keyBox.FontFace = FontRegular
		keyBox.TextSize = 14
		keyBox.Text = ""
		keyBox.PlaceholderText = "Enter key..."
		keyBox.PlaceholderColor3 = Colors.TextMuted
		keyBox.TextColor3 = Colors.Text
		keyBox.TextXAlignment = Enum.TextXAlignment.Left
		keyBox.ClipsDescendants = true
		keyBox.ZIndex = 3
		keyBox.Parent = keyHolder

		local function safeCall(fn, errMsg, ...)
			if not fn then return end
			if not pcall(fn, ...) and alive then
				api:SetStatus(errMsg, "Error")
			end
		end

		local function onGetKey()
			safeCall(config.OnGetKey, "Unable to get key link. Try again.")
		end

		local function onDiscord()
			if config.OnDiscord then
				safeCall(config.OnDiscord, "Discord is unavailable. Try again.")
			else
				api:SetStatus("Discord coming soon.", "Warning")
			end
		end

		local function onCheckKey()
			if not alive or locked then return end
			setLocked(true)
			safeCall(config.OnCheckKey, "Unable to check key. Try again.", keyBox.Text)
			setLocked(false)
		end

		local submitFromKeyboard = false
		connect(keyBox.Focused, function()
			submitFromKeyboard = false
			if isMobile then queueLayout() end
		end)
		connect(keyBox.FocusLost, function(enter)
			if isMobile then queueLayout() end
			if enter then
				submitFromKeyboard = true
				onCheckKey()
			end
		end)
		table.insert(connections, keyBox.ReturnPressedFromOnScreenKeyboard:Connect(function()
			if alive then onCheckKey() end
		end))

		-- Buttons helper
		local function createButton(name, text, pos, size, callback)
			local btn = Instance.new("TextButton")
			btn.Name = name
			btn.AnchorPoint = Vector2.new(0.5, 0.5)
			btn.Position = UDim2.fromScale((pos.X + size.X / 2) / 340, (pos.Y + size.Y / 2) / windowH)
			btn.Size = UDim2.fromOffset(size.X, size.Y)
			btn.BackgroundColor3 = Colors.Surface
			btn.BorderSizePixel = 0
			btn.AutoButtonColor = false
			btn.FontFace = FontRegular
			btn.Text = text
			btn.TextSize = 14
			btn.TextColor3 = Colors.Text
			btn.ZIndex = 3
			btn.Parent = window

			local c = Instance.new("UICorner")
			c.CornerRadius = UDim.new(0, 10)
			c.Parent = btn
			local s = Instance.new("UIStroke")
			s.Color = Colors.Border
			s.Thickness = 1
			s.Transparency = 0.45
			s.Parent = btn

			local scale = Instance.new("UIScale")
			scale.Parent = btn

			local state = {Item = btn, Scale = scale, Over = false, Down = nil}
			table.insert(buttons, state)

			connect(btn.MouseEnter, function()
				if locked or isMobile then return end
				state.Over = true
				setButtonVisual(state, 0.12)
			end)
			connect(btn.MouseLeave, function()
				if locked or isMobile then return end
				state.Over = false
				setButtonVisual(state, 0.12)
			end)
			connect(btn.InputBegan, function(input)
				if locked then return end
				if input.UserInputType ~= Enum.UserInputType.MouseButton1 and input.UserInputType ~= Enum.UserInputType.Touch then
					return
				end
				if state.Down then return end
				state.Down = input
				setButtonVisual(state, 0.08)
			end)
			connect(btn.Activated, function()
				if not locked and callback then
					callback()
				end
			end)

			return btn, state
		end

		createButton("GetKey", "Get Key", Vector2.new(16, btnRowY), Vector2.new(148, btnH), onGetKey)
		createButton("CheckKey", "Check Key", Vector2.new(176, btnRowY), Vector2.new(148, btnH), onCheckKey)

		local discordBtn, discordState = createButton("Discord", "", Vector2.new(16, discordY), Vector2.new(308, btnH), onDiscord)

		-- Discord content (icon + text)
		local content = Instance.new("Frame")
		content.Name = "Content"
		content.AnchorPoint = Vector2.new(0.5, 0.5)
		content.Position = UDim2.fromScale(0.5, 0.5)
		content.Size = UDim2.fromOffset(0, 18)
		content.AutomaticSize = Enum.AutomaticSize.X
		content.BackgroundTransparency = 1
		content.ZIndex = 4
		content.Parent = discordBtn

		local list = Instance.new("UIListLayout")
		list.FillDirection = Enum.FillDirection.Horizontal
		list.VerticalAlignment = Enum.VerticalAlignment.Center
		list.SortOrder = Enum.SortOrder.LayoutOrder
		list.Padding = UDim.new(0, 8)
		list.Parent = content

		local discordIcon = Instance.new("ImageLabel")
		discordIcon.Name = "DiscordIcon"
		discordIcon.Size = UDim2.fromOffset(18, 18)
		discordIcon.BackgroundTransparency = 1
		discordIcon.ImageColor3 = Colors.Text
		discordIcon.ScaleType = Enum.ScaleType.Fit
		discordIcon.LayoutOrder = 1
		discordIcon.Visible = false
		discordIcon.ZIndex = 4
		discordIcon.Parent = content

		local caption = Instance.new("TextLabel")
		caption.Name = "Caption"
		caption.Size = UDim2.fromOffset(0, 18)
		caption.AutomaticSize = Enum.AutomaticSize.X
		caption.BackgroundTransparency = 1
		caption.FontFace = FontRegular
		caption.Text = "Discord"
		caption.TextSize = 14
		caption.TextColor3 = Colors.Text
		caption.LayoutOrder = 2
		caption.ZIndex = 4
		caption.Parent = content

		discordState.Caption = caption
		discordState.Icon = discordIcon

		-- Close button
		local closeSize = isMobile and 40 or 28
		local close = Instance.new("TextButton")
		close.Name = "Close"
		close.Position = UDim2.new(1, -closeSize - 8, 0, 8)
		close.Size = UDim2.fromOffset(closeSize, closeSize)
		close.BackgroundTransparency = 1
		close.AutoButtonColor = false
		close.FontFace = FontRegular
		close.Text = "×"
		close.TextSize = 22
		close.TextColor3 = Colors.TextMuted
		close.ZIndex = 5
		close.Parent = window

		connect(close.MouseEnter, function()
			if not isMobile then
				safeTween(close, {TextColor3 = Colors.Text}, 0.12)
			end
		end)
		connect(close.MouseLeave, function()
			if not isMobile then
				safeTween(close, {TextColor3 = Colors.TextMuted}, 0.12)
			end
		end)

		-- Cleanup
		local function cleanup()
			if not alive then return end
			alive = false
			dragInput = nil
			for _, c in connections do c:Disconnect() end
			table.clear(connections)
			table.clear(buttons)
			for t in deferred do pcall(task.cancel, t) end
			table.clear(deferred)
			for _, t in tweens do t:Cancel() end
			table.clear(tweens)
			keyBox:ReleaseFocus(false)
			keyBox.Text = ""
		end

		function api:Destroy()
			if not alive then return end
			cleanup()
			screenGui:Destroy()
		end

		connect(screenGui.Destroying, function()
			local wasAlive = alive
			cleanup()
			if wasAlive then
				task.defer(function()
					safeCall(config.OnClose, "")
				end)
			end
		end)

		connect(close.Activated, function()
			if not alive then return end
			api:Destroy()
			safeCall(config.OnClose, "")
		end)

		-- Drag
		local dragArea = Instance.new("Frame")
		dragArea.Name = "DragArea"
		dragArea.Size = UDim2.fromScale(1, 1)
		dragArea.BackgroundTransparency = 1
		dragArea.Active = true
		dragArea.ZIndex = 2
		dragArea.Parent = window

		local function beginDrag(input)
			if input.UserInputType ~= Enum.UserInputType.MouseButton1 and input.UserInputType ~= Enum.UserInputType.Touch then
				return
			end
			if dragging then return end
			dragging = true
			dragInput = input
			dragStart = Vector2.new(input.Position.X, input.Position.Y)
			startPos = window.Position
		end

		table.insert(connections, dragArea.InputBegan:Connect(function(...)
			if alive then beginDrag(...) end
		end))
		table.insert(connections, status.InputBegan:Connect(function(...)
			if alive then beginDrag(...) end
		end))

		local function endDrag(input)
			if input == dragInput then
				dragging = false
				dragInput = nil
			end
			for _, b in buttons do
				if b.Down == input then
					b.Down = nil
					if input.UserInputType == Enum.UserInputType.Touch then
						b.Over = false
					end
					setButtonVisual(b, 0.12)
				end
			end
			if layoutDirty then queueLayout() end
		end

		table.insert(connections, UserInputService.InputEnded:Connect(function(...)
			if alive then endDrag(...) end
		end))

		connect(UserInputService.InputChanged, function(input)
			if input.UserInputState == Enum.UserInputState.Cancel then
				endDrag(input)
				return
			end
			if not dragging then return end
			if dragInput and dragInput.UserInputType == Enum.UserInputType.Touch then
				if input ~= dragInput then return end
			elseif input.UserInputType ~= Enum.UserInputType.MouseMovement then
				return
			end

			local delta = Vector2.new(input.Position.X, input.Position.Y) - dragStart
			targetPos = startPos + UDim2.fromOffset(delta.X, delta.Y)
			updateLayout()
			dragStart = Vector2.new(input.Position.X, input.Position.Y)
			startPos = window.Position
			targetPos = startPos
		end)

		connect(UserInputService.WindowFocusReleased, function()
			dragging = false
			dragInput = nil
			for _, b in buttons do
				if b.Over or b.Down then
					b.Over = false
					b.Down = nil
					setButtonVisual(b, 0.12)
				end
			end
			if layoutDirty then queueLayout() end
		end)

		-- Resize / keyboard listeners
		table.insert(connections, viewport:GetPropertyChangedSignal("AbsoluteSize"):Connect(function()
			if alive then queueLayout() end
		end))
		table.insert(connections, viewport:GetPropertyChangedSignal("AbsolutePosition"):Connect(function()
			if alive then queueLayout() end
		end))

		if isMobile then
			for _, prop in {"OnScreenKeyboardVisible", "OnScreenKeyboardPosition", "OnScreenKeyboardSize"} do
				table.insert(connections, UserInputService:GetPropertyChangedSignal(prop):Connect(function()
					if alive then queueLayout() end
				end))
			end
		end

		-- Optional icon loading (keeps original asset pipeline idea)
		local function loadIcons()
			local getAsset = getcustomasset or getsynasset
			local httpReq = request or http_request or (http and http.request)
			if not (isfolder and isfile and getAsset) then return end
			if not (alive and isfolder("neverwite")) then return end

			local function ensureFolders()
				for _, folder in IconFolders do
					if not isfolder(folder) then
						if makefolder then
							pcall(makefolder, folder)
						end
						if not isfolder(folder) then return false end
					end
				end
				return true
			end

			for key, filename in Icons do
				defer(function()
					if not alive then return end
					local path = "neverwite/menu/icons/" .. filename
					if not isfile(path) then
						if not (writefile and ensureFolders()) then return end
						local url = "https://raw.githubusercontent.com/Vel2367/Atafami-Release/main/menu/icons/" .. filename
						local res = httpReq and httpReq({Url = url, Method = "GET"}) or game:HttpGet(url)
						local body = type(res) == "string" and res or (type(res) == "table" and res.StatusCode == 200 and res.Body)
						if type(body) ~= "string" or body:sub(1, 8) ~= "\137PNG\r\n\26\n" then return end
						if not isfile(path) and isfolder("neverwite") then
							writefile(path, body)
						end
					end
					if not alive then return end
					local asset = getAsset(path)
					if not alive then return end

					if key == "Key" then
						keyIcon.Image = asset
						keyIcon.Visible = true
						keyBox.Position = UDim2.fromOffset(38, 0)
						keyBox.Size = UDim2.new(1, -50, 1, 0)
					elseif key == "Discord" then
						discordIcon.Image = asset
						discordIcon.Visible = true
					elseif key == "Wordmark" then
						-- Optional: if you have a wordmark image, hide text title and show it
						-- title.Visible = false
						-- wordmark.Image = asset
						-- wordmark.Visible = true
					end
				end)
			end
		end

		-- Init
		updateLayout()
		api:SetStatus("Enter your key…", "Warning")

		-- Shine animation on title
		local shine = TweenService:Create(titleGrad, WaveTween, {Offset = Vector2.new(0.9, 0)})
		tweens[titleGrad] = shine
		shine:Play()

		defer(loadIcons)

		return api
	end,
}
