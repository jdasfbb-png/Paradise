-- AsphaltUI Library (Rayfield-compatible API)
-- Built from AsphaltUI layout

local AsphaltLib = {
	Flags = {},
	Theme = {
		Accent = Color3.fromRGB(235, 245, 255),
		ToggleOn = Color3.fromRGB(45, 45, 45),
	},
	_connections = {},
	_configsFolder = "AsphaltUI",
	_configFile = "default",
	_autoloadFile = "_autoload.txt",
	_configEnabled = false,
	_flagSetters = {},
	_flagGetters = {},
	_gui = nil,
}

local Players = game:GetService("Players")
local TweenService = game:GetService("TweenService")
local UserInputService = game:GetService("UserInputService")
local HttpService = game:GetService("HttpService")
local CoreGui = game:GetService("CoreGui")

local LocalPlayer = Players.LocalPlayer

--// Helpers
local function Create(className, props, children)
	local inst = Instance.new(className)
	for k, v in pairs(props or {}) do
		if k ~= "Parent" then
			inst[k] = v
		end
	end
	for _, child in ipairs(children or {}) do
		child.Parent = inst
	end
	if props and props.Parent then
		inst.Parent = props.Parent
	end
	return inst
end

local function Tween(obj, info, props)
	local t = TweenService:Create(obj, info, props)
	t:Play()
	return t
end

local TWEEN_FAST = TweenInfo.new(0.16, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)
local TWEEN_SMOOTH = TweenInfo.new(0.22, Enum.EasingStyle.Quart, Enum.EasingDirection.Out)

local function Connect(signal, fn)
	local conn = signal:Connect(fn)
	table.insert(AsphaltLib._connections, conn)
	return conn
end

local function AddShadow(parent, sizeOffset)
	sizeOffset = sizeOffset or 0
	local shadow = Create("Frame", {
		Name = "UI-Shadow",
		Parent = parent,
		AnchorPoint = Vector2.new(1, 0.5),
		BackgroundTransparency = 1,
		Position = UDim2.new(1, 0, 0.5, 0),
		Size = UDim2.new(0, 19 + sizeOffset, 0, 19 + sizeOffset),
		ZIndex = -1,
	})
	for _, name in ipairs({ "umbraShadow", "penumbraShadow", "ambientShadow" }) do
		Create("ImageLabel", {
			Name = name,
			Parent = shadow,
			AnchorPoint = Vector2.new(0.5, 0.5),
			BackgroundTransparency = 1,
			Position = UDim2.new(0.5, 0, 0.5, 2),
			Size = UDim2.new(1, 2, 1, 2),
			Image = "rbxassetid://1316045217",
			ImageColor3 = Color3.fromRGB(0, 0, 0),
			ImageTransparency = name == "umbraShadow" and 0.86 or 0.88,
			ScaleType = Enum.ScaleType.Slice,
			SliceCenter = Rect.new(10, 10, 118, 118),
		})
	end
	return shadow
end

local function MakeDraggable(dragHandle, targetFrame)
	local dragging = false
	local dragInput, dragStart, startPos

	Connect(dragHandle.InputBegan, function(input)
		if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
			dragging = true
			dragStart = input.Position
			startPos = targetFrame.Position

			input.Changed:Connect(function()
				if input.UserInputState == Enum.UserInputState.End then
					dragging = false
				end
			end)
		end
	end)

	Connect(dragHandle.InputChanged, function(input)
		if input.UserInputType == Enum.UserInputType.MouseMovement or input.UserInputType == Enum.UserInputType.Touch then
			dragInput = input
		end
	end)

	Connect(UserInputService.InputChanged, function(input)
		if input == dragInput and dragging then
			local delta = input.Position - dragStart
			targetFrame.Position = UDim2.new(
				startPos.X.Scale,
				startPos.X.Offset + delta.X,
				startPos.Y.Scale,
				startPos.Y.Offset + delta.Y
			)
		end
	end)
end

local function ColorToHex(c)
	return string.format("#%02X%02X%02X", math.floor(c.R * 255 + 0.5), math.floor(c.G * 255 + 0.5), math.floor(c.B * 255 + 0.5))
end

local function HexToColor(hex)
	hex = hex:gsub("#", "")
	if #hex ~= 6 then
		return nil
	end
	local r = tonumber(hex:sub(1, 2), 16)
	local g = tonumber(hex:sub(3, 4), 16)
	local b = tonumber(hex:sub(5, 6), 16)
	if r and g and b then
		return Color3.fromRGB(r, g, b)
	end
	return nil
end

local function NormalizeAsset(id)
	if not id then
		return nil
	end
	if type(id) == "number" then
		return "rbxassetid://" .. tostring(id)
	end
	if type(id) == "string" then
		if id:match("^%d+$") then
			return "rbxassetid://" .. id
		end
		return id
	end
	return nil
end

--// File System Helpers (Safe for Studio & Executors)
local function CanWriteFiles()
	return type(writefile) == "function" and type(readfile) == "function" and type(isfile) == "function"
end

local function EnsureFolder(path)
	if type(isfolder) == "function" and type(makefolder) == "function" then
		if not isfolder(path) then
			pcall(makefolder, path)
		end
	end
end

function AsphaltLib:SaveConfiguration(configName)
	if not self._configEnabled or not CanWriteFiles() then
		return
	end
	configName = configName or self._configFile
	EnsureFolder(self._configsFolder)

	local data = {}
	for flag, getter in pairs(self._flagGetters) do
		local ok, val = pcall(getter)
		if ok and val ~= nil then
			if typeof(val) == "Color3" then
				data[flag] = { __type = "Color3", r = val.R, g = val.G, b = val.B }
			elseif typeof(val) == "EnumItem" then
				data[flag] = { __type = "KeyCode", name = val.Name }
			else
				data[flag] = val
			end
		end
	end

	local ok, encoded = pcall(HttpService.JSONEncode, HttpService, data)
	if ok then
		pcall(writefile, self._configsFolder .. "/" .. configName .. ".json", encoded)
	end
end

function AsphaltLib:LoadConfiguration(configName)
	if not CanWriteFiles() then
		return
	end
	configName = configName or self._configFile
	local path = self._configsFolder .. "/" .. configName .. ".json"
	if not isfile(path) then
		return
	end

	local okRead, raw = pcall(readfile, path)
	if not okRead or not raw then
		return
	end

	local okDecode, data = pcall(HttpService.JSONDecode, HttpService, raw)
	if not okDecode or type(data) ~= "table" then
		return
	end

	self._configFile = configName
	for flag, val in pairs(data) do
		local setter = self._flagSetters[flag]
		if setter then
			if type(val) == "table" and val.__type == "Color3" then
				pcall(setter, Color3.new(val.r, val.g, val.b))
			elseif type(val) == "table" and val.__type == "KeyCode" then
				pcall(setter, val.name)
			else
				pcall(setter, val)
			end
		end
	end
end

function AsphaltLib:Destroy()
	for _, conn in ipairs(self._connections) do
		pcall(function()
			conn:Disconnect()
		end)
	end
	table.clear(self._connections)
	if self._gui then
		self._gui:Destroy()
		self._gui = nil
	end
end

--// Notifications (Rayfield-style API)
function AsphaltLib:Notify(opts)
	opts = opts or {}
	local title = opts.Title or "Notification"
	local content = opts.Content or ""
	local duration = opts.Duration or 4
	local image = NormalizeAsset(opts.Image)

	if not self._notifHolder then
		return
	end

	local card = Create("Frame", {
		Name = "Notification",
		Parent = self._notifHolder,
		BackgroundColor3 = Color3.fromRGB(15, 15, 15),
		BackgroundTransparency = 0.05,
		BorderSizePixel = 0,
		Size = UDim2.new(1, 0, 0, 0),
		AutomaticSize = Enum.AutomaticSize.Y,
		ClipsDescendants = true,
	}, {
		Create("UICorner", { CornerRadius = UDim.new(0, 5) }),
		Create("UIStroke", {
			Color = Color3.fromRGB(255, 255, 255),
			Transparency = 0.90,
			ApplyStrokeMode = Enum.ApplyStrokeMode.Border,
		}),
		Create("UIGradient", {
			Color = ColorSequence.new({
				ColorSequenceKeypoint.new(0, Color3.fromRGB(255, 255, 255)),
				ColorSequenceKeypoint.new(0.47, Color3.fromRGB(222, 222, 222)),
				ColorSequenceKeypoint.new(1, Color3.fromRGB(212, 212, 212)),
			}),
			Rotation = 45,
		}),
		Create("UIPadding", {
			PaddingTop = UDim.new(0, 10),
			PaddingBottom = UDim.new(0, 10),
			PaddingLeft = UDim.new(0, 12),
			PaddingRight = UDim.new(0, 12),
		}),
	})

	local header = Create("Frame", {
		Parent = card,
		BackgroundTransparency = 1,
		Size = UDim2.new(1, 0, 0, 18),
	}, {
		Create("UIListLayout", {
			FillDirection = Enum.FillDirection.Horizontal,
			VerticalAlignment = Enum.VerticalAlignment.Center,
			Padding = UDim.new(0, 6),
		}),
	})

	if image then
		Create("ImageLabel", {
			Parent = header,
			BackgroundTransparency = 1,
			Size = UDim2.new(0, 14, 0, 14),
			Image = image,
			ImageTransparency = 0.15,
		})
	end

	Create("TextLabel", {
		Parent = header,
		BackgroundTransparency = 1,
		Size = UDim2.new(1, -20, 1, 0),
		Font = Enum.Font.GothamBold,
		Text = title,
		TextColor3 = Color3.fromRGB(240, 240, 240),
		TextSize = 14,
		TextXAlignment = Enum.TextXAlignment.Left,
	})

	Create("TextLabel", {
		Parent = card,
		BackgroundTransparency = 1,
		Position = UDim2.new(0, 0, 0, 22),
		Size = UDim2.new(1, 0, 0, 0),
		AutomaticSize = Enum.AutomaticSize.Y,
		Font = Enum.Font.GothamMedium,
		Text = content,
		TextColor3 = Color3.fromRGB(180, 180, 180),
		TextSize = 13,
		TextWrapped = true,
		TextXAlignment = Enum.TextXAlignment.Left,
	})

	task.delay(duration, function()
		if card and card.Parent then
			Tween(card, TWEEN_SMOOTH, { BackgroundTransparency = 1 })
			for _, desc in ipairs(card:GetDescendants()) do
				if desc:IsA("TextLabel") then
					Tween(desc, TWEEN_SMOOTH, { TextTransparency = 1 })
				elseif desc:IsA("ImageLabel") then
					Tween(desc, TWEEN_SMOOTH, { ImageTransparency = 1 })
				elseif desc:IsA("UIStroke") then
					Tween(desc, TWEEN_SMOOTH, { Transparency = 1 })
				end
			end
			task.wait(0.24)
			if card then
				card:Destroy()
			end
		end
	end)
end

--// Main Window Creation
function AsphaltLib:CreateWindow(settings)
	settings = settings or {}
	local windowTitle = settings.Name or "ASPHALT UI"
	local subTitle = settings.SubTitle or settings.LoadingSubtitle or "v1.0.0"
	local toggleKey = settings.ToggleUIKeybind or Enum.KeyCode.RightShift
	if type(toggleKey) == "string" then
		toggleKey = Enum.KeyCode[toggleKey] or Enum.KeyCode.RightShift
	end

	local cfgSaving = settings.ConfigurationSaving or {}
	self._configEnabled = cfgSaving.Enabled == true
	self._configsFolder = cfgSaving.FolderName or "AsphaltUI"
	self._configFile = cfgSaving.FileName or "default"

	-- Destroy previous instance if re-executed
	if self._gui then
		self:Destroy()
	end

	local parentGui = (type(gethui) == "function" and gethui()) or (pcall(function()
		return CoreGui.Name
	end) and CoreGui) or LocalPlayer:WaitForChild("PlayerGui")

	local ScreenGui = Create("ScreenGui", {
		Name = "AsphaltUI",
		Parent = parentGui,
		ZIndexBehavior = Enum.ZIndexBehavior.Sibling,
		ResetOnSpawn = false,
	})
	self._gui = ScreenGui

	-- Notifications container
	self._notifHolder = Create("Frame", {
		Name = "Notifications",
		Parent = ScreenGui,
		AnchorPoint = Vector2.new(1, 1),
		BackgroundTransparency = 1,
		Position = UDim2.new(1, -18, 1, -18),
		Size = UDim2.new(0, 270, 0, 400),
		ZIndex = 20000,
	}, {
		Create("UIListLayout", {
			SortOrder = Enum.SortOrder.LayoutOrder,
			VerticalAlignment = Enum.VerticalAlignment.Bottom,
			Padding = UDim.new(0, 8),
		}),
	})

	-- Tooltip frame for (?) descriptions
	local Tooltip = Create("Frame", {
		Name = "Tooltip",
		Parent = ScreenGui,
		BackgroundColor3 = Color3.fromRGB(22, 22, 24),
		BackgroundTransparency = 0.04,
		BorderSizePixel = 0,
		Size = UDim2.new(0, 200, 0, 0),
		AutomaticSize = Enum.AutomaticSize.Y,
		Visible = false,
		ZIndex = 25000,
	}, {
		Create("UICorner", { CornerRadius = UDim.new(0, 4) }),
		Create("UIStroke", {
			Color = Color3.fromRGB(255, 255, 255),
			Transparency = 0.88,
			ApplyStrokeMode = Enum.ApplyStrokeMode.Border,
		}),
		Create("UIPadding", {
			PaddingTop = UDim.new(0, 6),
			PaddingBottom = UDim.new(0, 6),
			PaddingLeft = UDim.new(0, 8),
			PaddingRight = UDim.new(0, 8),
		}),
	})

	local TooltipText = Create("TextLabel", {
		Parent = Tooltip,
		BackgroundTransparency = 1,
		Size = UDim2.new(1, 0, 0, 0),
		AutomaticSize = Enum.AutomaticSize.Y,
		Font = Enum.Font.GothamMedium,
		Text = "",
		TextColor3 = Color3.fromRGB(220, 220, 220),
		TextSize = 12,
		TextWrapped = true,
		TextXAlignment = Enum.TextXAlignment.Left,
		ZIndex = 25001,
	})

	local function BindTooltip(descLabel, text)
		if not text or text == "" then
			descLabel.Visible = false
			return
		end
		descLabel.Visible = true
		descLabel.Active = true
		Connect(descLabel.MouseEnter, function()
			TooltipText.Text = text
			Tooltip.Visible = true
		end)
		Connect(descLabel.MouseMoved, function(x, y)
			Tooltip.Position = UDim2.fromOffset(x + 14, y + 14)
		end)
		Connect(descLabel.MouseLeave, function()
			Tooltip.Visible = false
		end)
	end

	-- Main Window
	local UIWindow = Create("Frame", {
		Name = "UIWindow",
		Parent = ScreenGui,
		AnchorPoint = Vector2.new(0.5, 0.5),
		BackgroundColor3 = Color3.fromRGB(15, 15, 15),
		BackgroundTransparency = 0.05,
		BorderSizePixel = 0,
		Position = UDim2.new(0.5, 0, 0.5, 0),
		Size = UDim2.new(0, 720, 0, 520),
		ZIndex = 9999,
	}, {
		Create("UICorner", { CornerRadius = UDim.new(0, 5) }),
		Create("UIStroke", {
			Color = Color3.fromRGB(255, 255, 255),
			Transparency = 0.91,
			ApplyStrokeMode = Enum.ApplyStrokeMode.Border,
		}),
		Create("UIGradient", {
			Color = ColorSequence.new({
				ColorSequenceKeypoint.new(0, Color3.fromRGB(255, 255, 255)),
				ColorSequenceKeypoint.new(0.47, Color3.fromRGB(222, 222, 222)),
				ColorSequenceKeypoint.new(1, Color3.fromRGB(212, 212, 212)),
			}),
			Rotation = 45,
		}),
	})

	-- TopBar
	local TopBar = Create("Frame", {
		Name = "TopBar",
		Parent = UIWindow,
		AnchorPoint = Vector2.new(0.5, 0),
		BackgroundTransparency = 1,
		Position = UDim2.new(0.5, 0, 0, 0),
		Size = UDim2.new(1, 0, 0, 50),
	}, {
		Create("UICorner", { CornerRadius = UDim.new(0, 10) }),
		Create("Frame", {
			Name = "Stroke",
			BackgroundColor3 = Color3.fromRGB(255, 255, 255),
			BackgroundTransparency = 0.91,
			BorderSizePixel = 0,
			Position = UDim2.new(0, 0, 1, 0),
			Size = UDim2.new(1, 0, 0, 1),
			ZIndex = 0,
		}),
	})

	MakeDraggable(TopBar, UIWindow)

	-- Title & SubTitle
	local TitleHolder = Create("Frame", {
		Name = "Title",
		Parent = TopBar,
		AnchorPoint = Vector2.new(0, 0.5),
		BackgroundTransparency = 1,
		Position = UDim2.new(0, 14, 0.5, 0),
		Size = UDim2.new(0, 190, 1, 0),
	}, {
		Create("UIListLayout", {
			FillDirection = Enum.FillDirection.Vertical,
			HorizontalAlignment = Enum.HorizontalAlignment.Left,
			VerticalAlignment = Enum.VerticalAlignment.Center,
			SortOrder = Enum.SortOrder.LayoutOrder,
			Padding = UDim.new(0, 1),
		}),
	})

	local TitleLabel = Create("TextLabel", {
		Name = "Title",
		Parent = TitleHolder,
		BackgroundTransparency = 1,
		LayoutOrder = 1,
		Size = UDim2.new(1, 0, 0, 20),
		Font = Enum.Font.GothamBold,
		Text = windowTitle,
		TextColor3 = Color3.fromRGB(240, 240, 240),
		TextSize = 18,
		TextXAlignment = Enum.TextXAlignment.Left,
	})

	local SubTitleLabel = Create("TextLabel", {
		Name = "SubTitle",
		Parent = TitleHolder,
		BackgroundTransparency = 1,
		LayoutOrder = 2,
		Size = UDim2.new(1, 0, 0, 14),
		Font = Enum.Font.GothamMedium,
		Text = subTitle,
		TextColor3 = Color3.fromRGB(150, 150, 150),
		TextSize = 11,
		TextXAlignment = Enum.TextXAlignment.Left,
	})

	-- SearchBar
	local SearchBar = Create("Frame", {
		Name = "SearchBar",
		Parent = TopBar,
		AnchorPoint = Vector2.new(0, 0.5),
		BackgroundTransparency = 1,
		Position = UDim2.new(0.33, 0, 0.5, 0),
		Size = UDim2.new(0.5, 0, 0.6, 0),
	}, {
		Create("UICorner", { CornerRadius = UDim.new(0, 6) }),
		Create("UIStroke", {
			Color = Color3.fromRGB(255, 255, 255),
			Transparency = 0.90,
			ApplyStrokeMode = Enum.ApplyStrokeMode.Border,
		}),
	})

	local SearchBox = Create("TextBox", {
		Parent = SearchBar,
		BackgroundTransparency = 1,
		Position = UDim2.new(0, 10, 0, 0),
		Size = UDim2.new(1, -16, 1, 0),
		Font = Enum.Font.GothamMedium,
		PlaceholderColor3 = Color3.fromRGB(150, 150, 150),
		PlaceholderText = "Search In Tab..",
		Text = "",
		TextColor3 = Color3.fromRGB(220, 220, 220),
		TextSize = 13,
		TextXAlignment = Enum.TextXAlignment.Left,
		ClearTextOnFocus = false,
	})

	-- Close / Hide Button in TopBar RightSideHolder
	local RightSideHolder = Create("Frame", {
		Name = "RightSideHolder",
		Parent = TopBar,
		AnchorPoint = Vector2.new(1, 0),
		BackgroundTransparency = 1,
		Position = UDim2.new(1, 0, 0, 0),
		Size = UDim2.new(0, 55, 1, 0),
	}, {
		Create("UIListLayout", {
			HorizontalAlignment = Enum.HorizontalAlignment.Right,
			VerticalAlignment = Enum.VerticalAlignment.Center,
		}),
		Create("UIPadding", { PaddingRight = UDim.new(0, 12) }),
	})

	local CloseBtn = Create("ImageButton", {
		Name = "Icon",
		Parent = RightSideHolder,
		BackgroundTransparency = 1,
		Size = UDim2.new(0, 22, 0, 22),
		Image = "rbxassetid://98382625135946",
		ImageTransparency = 0.30,
	})

	Connect(CloseBtn.MouseEnter, function()
		Tween(CloseBtn, TWEEN_FAST, { ImageTransparency = 0 })
	end)
	Connect(CloseBtn.MouseLeave, function()
		Tween(CloseBtn, TWEEN_FAST, { ImageTransparency = 0.30 })
	end)
	Connect(CloseBtn.MouseButton1Click, function()
		UIWindow.Visible = false
		AsphaltLib:Notify({
			Title = windowTitle,
			Content = "UI скрыто. Нажмите " .. toggleKey.Name .. ", чтобы открыть снова.",
			Duration = 3,
		})
	end)

	-- Toggle UI Keybind
	Connect(UserInputService.InputBegan, function(input, gpe)
		if not gpe and input.KeyCode == toggleKey then
			UIWindow.Visible = not UIWindow.Visible
		end
	end)

	-- Left Sidebar (TabSection)
	local TabSection = Create("Frame", {
		Name = "TabSection",
		Parent = UIWindow,
		AnchorPoint = Vector2.new(0, 1),
		BackgroundColor3 = Color3.fromRGB(27, 27, 27),
		BackgroundTransparency = 1,
		Position = UDim2.new(0, 0, 1, 0),
		Size = UDim2.new(0, 150, 1, -50),
		ZIndex = 3,
	}, {
		Create("UICorner", { CornerRadius = UDim.new(0, 10) }),
		Create("Frame", {
			Name = "Stroke",
			AnchorPoint = Vector2.new(0, 1),
			BackgroundColor3 = Color3.fromRGB(255, 255, 255),
			BackgroundTransparency = 0.91,
			BorderSizePixel = 0,
			Position = UDim2.new(1, 0, 1, 0),
			Size = UDim2.new(0, 1, 1, -1),
			ZIndex = 3,
		}),
	})

	local TabsHolder = Create("Frame", {
		Name = "TabsHolder",
		Parent = TabSection,
		BackgroundTransparency = 1,
		Size = UDim2.new(1, 0, 1, 0),
	}, {
		Create("UIListLayout", { SortOrder = Enum.SortOrder.LayoutOrder }),
	})

	local TabsContainer = Create("ScrollingFrame", {
		Name = "TabsContainer",
		Parent = TabsHolder,
		BackgroundTransparency = 1,
		BorderSizePixel = 0,
		LayoutOrder = -2,
		Size = self._configEnabled and UDim2.new(1, 0, 0.62, 0) or UDim2.new(1, 0, 1, 0),
		CanvasSize = UDim2.new(0, 0, 0, 0),
		AutomaticCanvasSize = Enum.AutomaticSize.Y,
		ScrollBarThickness = 1,
		ScrollBarImageColor3 = Color3.fromRGB(200, 200, 200),
	}, {
		Create("UIPadding", {
			PaddingTop = UDim.new(0, 8),
			PaddingBottom = UDim.new(0, 5),
			PaddingLeft = UDim.new(0, 6),
			PaddingRight = UDim.new(0, 6),
		}),
		Create("UIListLayout", {
			HorizontalAlignment = Enum.HorizontalAlignment.Center,
			SortOrder = Enum.SortOrder.LayoutOrder,
			Padding = UDim.new(0, 5),
		}),
	})

	-- Content Area
	local ContentHolder = Create("Frame", {
		Name = "ContentHolder",
		Parent = UIWindow,
		BackgroundTransparency = 1,
		Position = UDim2.new(0, 155, 0, 55),
		Size = UDim2.new(1, -160, 1, -60),
	}, {
		Create("UICorner", { CornerRadius = UDim.new(0, 4) }),
	})

	-- Overhead Popups Container (ColorPicker, Dropdown, Prompts, ContextMenu)
	local Overhead = Create("Frame", {
		Name = "OverheadElementsContainer",
		Parent = UIWindow,
		BackgroundTransparency = 1,
		Size = UDim2.new(1, 0, 1, 0),
		ZIndex = 999,
	})

	--// Shared Dropdown Popup
	local DropdownPopup = Create("Frame", {
		Name = "DropdownPopup",
		Parent = Overhead,
		BackgroundColor3 = Color3.fromRGB(34, 35, 36),
		BorderSizePixel = 0,
		Size = UDim2.new(0, 150, 0, 100),
		Visible = false,
		ZIndex = 1200,
	}, {
		Create("UICorner", { CornerRadius = UDim.new(0, 5) }),
		Create("UIStroke", {
			Color = Color3.fromRGB(255, 255, 255),
			Transparency = 0.91,
			ApplyStrokeMode = Enum.ApplyStrokeMode.Border,
		}),
		Create("UIGradient", {
			Color = ColorSequence.new({
				ColorSequenceKeypoint.new(0, Color3.fromRGB(255, 255, 255)),
				ColorSequenceKeypoint.new(0.47, Color3.fromRGB(222, 222, 222)),
				ColorSequenceKeypoint.new(1, Color3.fromRGB(212, 212, 212)),
			}),
			Rotation = 45,
		}),
	})

	local DropdownOptionsContainer = Create("ScrollingFrame", {
		Name = "OptionsContainer",
		Parent = DropdownPopup,
		BackgroundTransparency = 1,
		BorderSizePixel = 0,
		Size = UDim2.new(1, 0, 1, 0),
		CanvasSize = UDim2.new(0, 0, 0, 0),
		AutomaticCanvasSize = Enum.AutomaticSize.Y,
		ScrollBarThickness = 2,
		ScrollBarImageColor3 = Color3.fromRGB(220, 220, 220),
		ZIndex = 1201,
	}, {
		Create("UIListLayout", { SortOrder = Enum.SortOrder.LayoutOrder }),
		Create("UIPadding", { PaddingTop = UDim.new(0, 3), PaddingBottom = UDim.new(0, 3) }),
	})

	local activeDropdownOwner = nil
	local function CloseDropdownPopup()
		DropdownPopup.Visible = false
		if activeDropdownOwner and activeDropdownOwner._arrow then
			Tween(activeDropdownOwner._arrow, TWEEN_FAST, { Rotation = 0 })
		end
		activeDropdownOwner = nil
	end

	--// Shared ColorPicker Popup (from AsphaltUI layout)
	local ColorPopup = Create("Frame", {
		Name = "ColorPickerPopup",
		Parent = Overhead,
		BackgroundColor3 = Color3.fromRGB(15, 15, 15),
		BackgroundTransparency = 0.03,
		BorderSizePixel = 0,
		Size = UDim2.new(0, 240, 0, 228),
		Visible = false,
		ZIndex = 1250,
	}, {
		Create("UICorner", { CornerRadius = UDim.new(0, 5) }),
		Create("UIStroke", {
			Color = Color3.fromRGB(255, 255, 255),
			Transparency = 0.90,
			ApplyStrokeMode = Enum.ApplyStrokeMode.Border,
		}),
		Create("UIGradient", {
			Color = ColorSequence.new({
				ColorSequenceKeypoint.new(0, Color3.fromRGB(255, 255, 255)),
				ColorSequenceKeypoint.new(0.47, Color3.fromRGB(187, 193, 167)),
				ColorSequenceKeypoint.new(1, Color3.fromRGB(212, 212, 212)),
			}),
			Rotation = 45,
		}),
		Create("UIPadding", {
			PaddingTop = UDim.new(0, 10),
			PaddingBottom = UDim.new(0, 10),
			PaddingLeft = UDim.new(0, 10),
			PaddingRight = UDim.new(0, 10),
		}),
		Create("UIListLayout", {
			SortOrder = Enum.SortOrder.LayoutOrder,
			Padding = UDim.new(0, 8),
		}),
	})

	local SVHolder = Create("Frame", {
		Name = "ColorPickerHolder",
		Parent = ColorPopup,
		BackgroundColor3 = Color3.fromRGB(255, 0, 0),
		BorderSizePixel = 0,
		LayoutOrder = 1,
		Size = UDim2.new(1, 0, 0, 140),
		ZIndex = 1251,
	}, {
		Create("UICorner", { CornerRadius = UDim.new(0, 2) }),
		Create("UIStroke", {
			Color = Color3.fromRGB(255, 255, 255),
			Transparency = 0.90,
			ApplyStrokeMode = Enum.ApplyStrokeMode.Border,
		}),
	})

	local SVImage = Create("ImageButton", {
		Name = "ColorPicker",
		Parent = SVHolder,
		BackgroundTransparency = 1,
		AutoButtonColor = false,
		Size = UDim2.new(1, 0, 1, 0),
		Image = "rbxassetid://11413591840",
		ZIndex = 1252,
	}, {
		Create("UICorner", { CornerRadius = UDim.new(0, 2) }),
	})

	local SVPoint = Create("Frame", {
		Name = "Point",
		Parent = SVImage,
		AnchorPoint = Vector2.new(0.5, 0.5),
		BackgroundColor3 = Color3.fromRGB(255, 255, 255),
		BorderSizePixel = 0,
		Position = UDim2.new(1, 0, 0, 0),
		Size = UDim2.new(0, 6, 0, 6),
		ZIndex = 1254,
	}, {
		Create("UICorner", { CornerRadius = UDim.new(1, 0) }),
		Create("UIStroke", {
			Color = Color3.fromRGB(20, 20, 20),
			Thickness = 1.5,
			ApplyStrokeMode = Enum.ApplyStrokeMode.Border,
		}),
	})

	local CP_SlidersHolder = Create("Frame", {
		Name = "SlidersHolder",
		Parent = ColorPopup,
		BackgroundTransparency = 1,
		LayoutOrder = 2,
		Size = UDim2.new(1, 0, 0, 24),
		ZIndex = 1251,
	}, {
		Create("UIListLayout", { SortOrder = Enum.SortOrder.LayoutOrder, Padding = UDim.new(0, 8) }),
	})

	-- Hue Slider
	local HueTrack = Create("TextButton", {
		Name = "GradientSlider",
		Parent = CP_SlidersHolder,
		BackgroundColor3 = Color3.fromRGB(255, 255, 255),
		BorderSizePixel = 0,
		AutoButtonColor = false,
		Text = "",
		Size = UDim2.new(1, 0, 0, 8),
		ZIndex = 1252,
	}, {
		Create("UICorner", { CornerRadius = UDim.new(0, 2) }),
		Create("UIStroke", {
			Color = Color3.fromRGB(255, 255, 255),
			Transparency = 0.92,
			ApplyStrokeMode = Enum.ApplyStrokeMode.Border,
		}),
		Create("UIGradient", {
			Color = ColorSequence.new({
				ColorSequenceKeypoint.new(0.00, Color3.fromRGB(255, 0, 0)),
				ColorSequenceKeypoint.new(0.17, Color3.fromRGB(255, 255, 0)),
				ColorSequenceKeypoint.new(0.33, Color3.fromRGB(0, 255, 0)),
				ColorSequenceKeypoint.new(0.50, Color3.fromRGB(0, 255, 255)),
				ColorSequenceKeypoint.new(0.67, Color3.fromRGB(0, 0, 255)),
				ColorSequenceKeypoint.new(0.83, Color3.fromRGB(255, 0, 255)),
				ColorSequenceKeypoint.new(1.00, Color3.fromRGB(255, 0, 0)),
			}),
		}),
	})

	local HueKnob = Create("Frame", {
		Name = "Knob",
		Parent = HueTrack,
		AnchorPoint = Vector2.new(0.5, 0.5),
		BackgroundColor3 = Color3.fromRGB(255, 255, 255),
		BorderSizePixel = 0,
		Position = UDim2.new(0, 0, 0.5, 0),
		Size = UDim2.new(0, 6, 1, 4),
		ZIndex = 1253,
	}, {
		Create("UICorner", { CornerRadius = UDim.new(0, 2) }),
	})

	-- Alpha Slider
	local AlphaTrack = Create("ImageButton", {
		Name = "TransparentSlider",
		Parent = CP_SlidersHolder,
		BackgroundTransparency = 1,
		AutoButtonColor = false,
		Size = UDim2.new(1, 0, 0, 8),
		Image = "rbxassetid://117785366512595",
		ScaleType = Enum.ScaleType.Tile,
		TileSize = UDim2.new(0, 8, 0, 8),
		ZIndex = 1252,
	}, {
		Create("UICorner", { CornerRadius = UDim.new(0, 2) }),
		Create("UIStroke", {
			Color = Color3.fromRGB(255, 255, 255),
			Transparency = 0.92,
			ApplyStrokeMode = Enum.ApplyStrokeMode.Border,
		}),
	})

	local AlphaBar = Create("Frame", {
		Name = "SliderBarHolder",
		Parent = AlphaTrack,
		BackgroundColor3 = Color3.fromRGB(255, 0, 0),
		BorderSizePixel = 0,
		Size = UDim2.new(1, 0, 1, 0),
		ZIndex = 1253,
	}, {
		Create("UICorner", { CornerRadius = UDim.new(0, 2) }),
		Create("UIGradient", {
			Transparency = NumberSequence.new({
				NumberSequenceKeypoint.new(0, 1),
				NumberSequenceKeypoint.new(1, 0),
			}),
		}),
	})

	local AlphaKnob = Create("Frame", {
		Name = "Knob",
		Parent = AlphaTrack,
		AnchorPoint = Vector2.new(0.5, 0.5),
		BackgroundColor3 = Color3.fromRGB(255, 255, 255),
		BorderSizePixel = 0,
		Position = UDim2.new(1, 0, 0.5, 0),
		Size = UDim2.new(0, 6, 1, 4),
		ZIndex = 1254,
	}, {
		Create("UICorner", { CornerRadius = UDim.new(0, 2) }),
	})

	-- Hex & RGB Inputs
	local ColorsInput = Create("Frame", {
		Name = "ColorsInput",
		Parent = ColorPopup,
		BackgroundTransparency = 1,
		LayoutOrder = 3,
		Size = UDim2.new(1, 0, 0, 26),
		ZIndex = 1251,
	}, {
		Create("UIListLayout", {
			FillDirection = Enum.FillDirection.Horizontal,
			HorizontalAlignment = Enum.HorizontalAlignment.Center,
			SortOrder = Enum.SortOrder.LayoutOrder,
			Padding = UDim.new(0, 6),
		}),
	})

	local HexFrame = Create("Frame", {
		Name = "HexText",
		Parent = ColorsInput,
		BackgroundColor3 = Color3.fromRGB(255, 255, 255),
		BackgroundTransparency = 0.96,
		Size = UDim2.new(0.45, -3, 1, 0),
		ZIndex = 1252,
	}, {
		Create("UICorner", { CornerRadius = UDim.new(0, 2) }),
		Create("UIStroke", {
			Color = Color3.fromRGB(255, 255, 255),
			Transparency = 0.90,
			ApplyStrokeMode = Enum.ApplyStrokeMode.Border,
		}),
		Create("UIPadding", { PaddingLeft = UDim.new(0, 6), PaddingRight = UDim.new(0, 6) }),
	})

	local HexInput = Create("TextBox", {
		Parent = HexFrame,
		BackgroundTransparency = 1,
		Size = UDim2.new(1, 0, 1, 0),
		ClearTextOnFocus = false,
		Font = Enum.Font.GothamMedium,
		PlaceholderText = "#FFFFFF",
		Text = "#FF0000",
		TextColor3 = Color3.fromRGB(240, 240, 240),
		TextSize = 12,
		TextXAlignment = Enum.TextXAlignment.Left,
		ZIndex = 1253,
	})

	local RgbFrame = Create("Frame", {
		Name = "RgbText",
		Parent = ColorsInput,
		BackgroundColor3 = Color3.fromRGB(255, 255, 255),
		BackgroundTransparency = 0.96,
		Size = UDim2.new(0.55, -3, 1, 0),
		ZIndex = 1252,
	}, {
		Create("UICorner", { CornerRadius = UDim.new(0, 2) }),
		Create("UIStroke", {
			Color = Color3.fromRGB(255, 255, 255),
			Transparency = 0.90,
			ApplyStrokeMode = Enum.ApplyStrokeMode.Border,
		}),
		Create("UIPadding", { PaddingLeft = UDim.new(0, 6), PaddingRight = UDim.new(0, 6) }),
	})

	local RgbInput = Create("TextBox", {
		Parent = RgbFrame,
		BackgroundTransparency = 1,
		Size = UDim2.new(1, 0, 1, 0),
		ClearTextOnFocus = false,
		Font = Enum.Font.GothamMedium,
		PlaceholderText = "255, 255, 255",
		Text = "255, 0, 0",
		TextColor3 = Color3.fromRGB(240, 240, 240),
		TextSize = 12,
		TextXAlignment = Enum.TextXAlignment.Left,
		ZIndex = 1253,
	})

	local activeColorPicker = nil
	local cpHue, cpSat, cpVal, cpAlpha = 0, 1, 1, 1

	local function SyncColorPopupVisuals(fireCallback)
		local col = Color3.fromHSV(cpHue, cpSat, cpVal)
		SVHolder.BackgroundColor3 = Color3.fromHSV(cpHue, 1, 1)
		AlphaBar.BackgroundColor3 = col
		SVPoint.Position = UDim2.new(cpSat, 0, 1 - cpVal, 0)
		HueKnob.Position = UDim2.new(cpHue, 0, 0.5, 0)
		AlphaKnob.Position = UDim2.new(cpAlpha, 0, 0.5, 0)
		HexInput.Text = ColorToHex(col)
		RgbInput.Text = string.format("%d, %d, %d", math.floor(col.R * 255 + 0.5), math.floor(col.G * 255 + 0.5), math.floor(col.B * 255 + 0.5))

		if activeColorPicker then
			activeColorPicker:_apply(col, cpAlpha, fireCallback)
		end
	end

	local draggingSV, draggingHue, draggingAlpha = false, false, false

	local function UpdateSVFromMouse(pos)
		local relX = math.clamp((pos.X - SVImage.AbsolutePosition.X) / math.max(SVImage.AbsoluteSize.X, 1), 0, 1)
		local relY = math.clamp((pos.Y - SVImage.AbsolutePosition.Y) / math.max(SVImage.AbsoluteSize.Y, 1), 0, 1)
		cpSat = relX
		cpVal = 1 - relY
		SyncColorPopupVisuals(true)
	end

	local function UpdateHueFromMouse(pos)
		local relX = math.clamp((pos.X - HueTrack.AbsolutePosition.X) / math.max(HueTrack.AbsoluteSize.X, 1), 0, 1)
		cpHue = relX
		SyncColorPopupVisuals(true)
	end

	local function UpdateAlphaFromMouse(pos)
		local relX = math.clamp((pos.X - AlphaTrack.AbsolutePosition.X) / math.max(AlphaTrack.AbsoluteSize.X, 1), 0, 1)
		cpAlpha = relX
		SyncColorPopupVisuals(true)
	end

	Connect(SVImage.InputBegan, function(input)
		if input.UserInputType == Enum.UserInputType.MouseButton1 then
			draggingSV = true
			UpdateSVFromMouse(input.Position)
		end
	end)
	Connect(HueTrack.InputBegan, function(input)
		if input.UserInputType == Enum.UserInputType.MouseButton1 then
			draggingHue = true
			UpdateHueFromMouse(input.Position)
		end
	end)
	Connect(AlphaTrack.InputBegan, function(input)
		if input.UserInputType == Enum.UserInputType.MouseButton1 then
			draggingAlpha = true
			UpdateAlphaFromMouse(input.Position)
		end
	end)
	Connect(UserInputService.InputChanged, function(input)
		if input.UserInputType == Enum.UserInputType.MouseMovement then
			if draggingSV then
				UpdateSVFromMouse(input.Position)
			elseif draggingHue then
				UpdateHueFromMouse(input.Position)
			elseif draggingAlpha then
				UpdateAlphaFromMouse(input.Position)
			end
		end
	end)
	Connect(UserInputService.InputEnded, function(input)
		if input.UserInputType == Enum.UserInputType.MouseButton1 then
			draggingSV, draggingHue, draggingAlpha = false, false, false
		end
	end)

	Connect(HexInput.FocusLost, function()
		local c = HexToColor(HexInput.Text)
		if c then
			cpHue, cpSat, cpVal = Color3.toHSV(c)
			SyncColorPopupVisuals(true)
		else
			SyncColorPopupVisuals(false)
		end
	end)

	Connect(RgbInput.FocusLost, function()
		local r, g, b = RgbInput.Text:match("(%d+)%s*,%s*(%d+)%s*,%s*(%d+)")
		if r and g and b then
			local c = Color3.fromRGB(math.clamp(tonumber(r), 0, 255), math.clamp(tonumber(g), 0, 255), math.clamp(tonumber(b), 0, 255))
			cpHue, cpSat, cpVal = Color3.toHSV(c)
			SyncColorPopupVisuals(true)
		else
			SyncColorPopupVisuals(false)
		end
	end)

	local function OpenColorPopup(pickerObj, anchorGui)
		if activeColorPicker == pickerObj and ColorPopup.Visible then
			ColorPopup.Visible = false
			activeColorPicker = nil
			return
		end
		CloseDropdownPopup()
		activeColorPicker = pickerObj
		cpHue, cpSat, cpVal = Color3.toHSV(pickerObj.Color)
		cpAlpha = pickerObj.Alpha or 1
		SyncColorPopupVisuals(false)

		local absPos = anchorGui.AbsolutePosition - Overhead.AbsolutePosition
		local targetX = math.clamp(absPos.X - 246, 8, Overhead.AbsoluteSize.X - 248)
		local targetY = math.clamp(absPos.Y, 54, Overhead.AbsoluteSize.Y - 234)
		ColorPopup.Position = UDim2.fromOffset(targetX, targetY)
		ColorPopup.Visible = true
	end

	--// Built-in Config Manager Sidebar (from AsphaltUI layout)
	if self._configEnabled then
		EnsureFolder(self._configsFolder)

		local ConfigHolder = Create("Frame", {
			Name = "ConfigHolder",
			Parent = TabsHolder,
			BackgroundTransparency = 1,
			LayoutOrder = -1,
			Size = UDim2.new(1, 0, 0.38, 0),
		}, {
			Create("UIListLayout", { SortOrder = Enum.SortOrder.LayoutOrder }),
		})

		local CfgTopbar = Create("TextButton", {
			Name = "Topbar",
			Parent = ConfigHolder,
			BackgroundColor3 = Color3.fromRGB(255, 255, 255),
			BackgroundTransparency = 0.95,
			BorderSizePixel = 0,
			AutoButtonColor = false,
			Text = "",
			LayoutOrder = -1,
			Size = UDim2.new(1, 0, 0, 30),
		}, {
			Create("Frame", {
				Name = "Stroke",
				AnchorPoint = Vector2.new(0, 1),
				BackgroundColor3 = Color3.fromRGB(255, 255, 255),
				BackgroundTransparency = 0.91,
				BorderSizePixel = 0,
				Position = UDim2.new(0, 0, 1, 0),
				Size = UDim2.new(1, 0, 0, 1),
			}),
			Create("Frame", {
				Name = "StrokeTop",
				BackgroundColor3 = Color3.fromRGB(255, 255, 255),
				BackgroundTransparency = 0.91,
				BorderSizePixel = 0,
				Size = UDim2.new(1, 0, 0, 1),
			}),
		})

		local CfgTitleHolder = Create("Frame", {
			Parent = CfgTopbar,
			AnchorPoint = Vector2.new(1, 0),
			BackgroundTransparency = 1,
			Position = UDim2.new(1, 0, 0, 0),
			Size = UDim2.new(1, -8, 1, 0),
		}, {
			Create("UIListLayout", {
				FillDirection = Enum.FillDirection.Horizontal,
				VerticalAlignment = Enum.VerticalAlignment.Center,
				Padding = UDim.new(0, 5),
			}),
			Create("ImageLabel", {
				BackgroundTransparency = 1,
				Size = UDim2.new(0, 15, 0, 15),
				Image = "rbxassetid://137406614018357",
				ImageTransparency = 0.2,
			}),
			Create("TextLabel", {
				BackgroundTransparency = 1,
				Size = UDim2.new(1, -38, 1, 0),
				Font = Enum.Font.GothamMedium,
				Text = "Configs",
				TextColor3 = Color3.fromRGB(255, 255, 255),
				TextSize = 14,
				TextTransparency = 0.1,
				TextXAlignment = Enum.TextXAlignment.Left,
			}),
		})

		local CfgArrow = Create("ImageLabel", {
			Parent = CfgTopbar,
			AnchorPoint = Vector2.new(1, 0.5),
			BackgroundTransparency = 1,
			Position = UDim2.new(1, -6, 0.5, 0),
			Size = UDim2.new(0, 13, 0, 13),
			Image = "rbxassetid://120673198521684",
		})

		local ConfigContainer = Create("ScrollingFrame", {
			Name = "ConfigContainer",
			Parent = ConfigHolder,
			BackgroundTransparency = 1,
			BorderSizePixel = 0,
			Size = UDim2.new(1, 0, 1, -30),
			CanvasSize = UDim2.new(0, 0, 0, 0),
			AutomaticCanvasSize = Enum.AutomaticSize.Y,
			ScrollBarThickness = 1,
		}, {
			Create("UIPadding", {
				PaddingTop = UDim.new(0, 4),
				PaddingBottom = UDim.new(0, 5),
				PaddingLeft = UDim.new(0, 8),
				PaddingRight = UDim.new(0, 8),
			}),
			Create("UIListLayout", {
				HorizontalAlignment = Enum.HorizontalAlignment.Center,
				SortOrder = Enum.SortOrder.LayoutOrder,
				Padding = UDim.new(0, 3),
			}),
		})

		-- Context Menu & Prompt from AsphaltUI
		local CfgContext = Create("Frame", {
			Name = "CFGContextMenu",
			Parent = Overhead,
			BackgroundColor3 = Color3.fromRGB(34, 35, 36),
			BackgroundTransparency = 0.04,
			BorderSizePixel = 0,
			Size = UDim2.new(0, 125, 0, 132),
			Visible = false,
			ZIndex = 1300,
		}, {
			Create("UICorner", { CornerRadius = UDim.new(0, 4) }),
			Create("UIStroke", {
				Color = Color3.fromRGB(255, 255, 255),
				Transparency = 0.91,
				ApplyStrokeMode = Enum.ApplyStrokeMode.Border,
			}),
			Create("UIListLayout", { SortOrder = Enum.SortOrder.LayoutOrder }),
			Create("UIPadding", { PaddingTop = UDim.new(0, 3), PaddingBottom = UDim.new(0, 3) }),
		})

		local PromptOverlay = Create("Frame", {
			Name = "Prompt",
			Parent = Overhead,
			BackgroundColor3 = Color3.fromRGB(15, 15, 15),
			BackgroundTransparency = 0.35,
			BorderSizePixel = 0,
			Size = UDim2.new(1, 0, 1, 0),
			Visible = false,
			ZIndex = 1400,
		}, {
			Create("UICorner", { CornerRadius = UDim.new(0, 5) }),
		})

		local PromptBox = Create("Frame", {
			Parent = PromptOverlay,
			AnchorPoint = Vector2.new(0.5, 0.5),
			BackgroundColor3 = Color3.fromRGB(34, 35, 36),
			Position = UDim2.new(0.5, 0, 0.5, 0),
			Size = UDim2.new(0, 270, 0, 125),
			ZIndex = 1401,
		}, {
			Create("UICorner", { CornerRadius = UDim.new(0, 4) }),
			Create("UIStroke", {
				Color = Color3.fromRGB(255, 255, 255),
				Transparency = 0.90,
				ApplyStrokeMode = Enum.ApplyStrokeMode.Border,
			}),
			Create("UIPadding", {
				PaddingTop = UDim.new(0, 10),
				PaddingBottom = UDim.new(0, 10),
				PaddingLeft = UDim.new(0, 10),
				PaddingRight = UDim.new(0, 10),
			}),
		})

		local PromptTitle = Create("TextLabel", {
			Parent = PromptBox,
			BackgroundTransparency = 1,
			Size = UDim2.new(1, 0, 0, 36),
			Font = Enum.Font.GothamMedium,
			Text = "Enter Config Name",
			TextColor3 = Color3.fromRGB(240, 240, 240),
			TextSize = 13,
			TextWrapped = true,
			TextYAlignment = Enum.TextYAlignment.Top,
			ZIndex = 1402,
		})

		local PromptInputHolder = Create("Frame", {
			Parent = PromptBox,
			BackgroundColor3 = Color3.fromRGB(26, 27, 28),
			Position = UDim2.new(0, 0, 0, 34),
			Size = UDim2.new(1, 0, 0, 30),
			ZIndex = 1402,
		}, {
			Create("UICorner", { CornerRadius = UDim.new(0, 3) }),
			Create("UIStroke", {
				Color = Color3.fromRGB(255, 255, 255),
				Transparency = 0.91,
				ApplyStrokeMode = Enum.ApplyStrokeMode.Border,
			}),
			Create("UIPadding", { PaddingLeft = UDim.new(0, 8), PaddingRight = UDim.new(0, 8) }),
		})

		local PromptInput = Create("TextBox", {
			Parent = PromptInputHolder,
			BackgroundTransparency = 1,
			Size = UDim2.new(1, 0, 1, 0),
			Font = Enum.Font.GothamMedium,
			PlaceholderText = "Config name...",
			Text = "",
			TextColor3 = Color3.fromRGB(255, 255, 255),
			TextSize = 13,
			TextXAlignment = Enum.TextXAlignment.Left,
			ZIndex = 1403,
		})

		local PromptButtons = Create("Frame", {
			Parent = PromptBox,
			AnchorPoint = Vector2.new(0, 1),
			BackgroundTransparency = 1,
			Position = UDim2.new(0, 0, 1, 0),
			Size = UDim2.new(1, 0, 0, 30),
			ZIndex = 1402,
		}, {
			Create("UIListLayout", {
				FillDirection = Enum.FillDirection.Horizontal,
				Padding = UDim.new(0, 8),
			}),
		})

		local CancelBtn = Create("TextButton", {
			Parent = PromptButtons,
			BackgroundColor3 = Color3.fromRGB(42, 43, 45),
			Size = UDim2.new(0.5, -4, 1, 0),
			Font = Enum.Font.GothamMedium,
			Text = "Cancel",
			TextColor3 = Color3.fromRGB(220, 220, 220),
			TextSize = 13,
			ZIndex = 1403,
		}, {
			Create("UICorner", { CornerRadius = UDim.new(0, 3) }),
		})

		local ConfirmBtn = Create("TextButton", {
			Parent = PromptButtons,
			BackgroundColor3 = Color3.fromRGB(55, 57, 60),
			Size = UDim2.new(0.5, -4, 1, 0),
			Font = Enum.Font.GothamBold,
			Text = "Confirm",
			TextColor3 = Color3.fromRGB(255, 255, 255),
			TextSize = 13,
			ZIndex = 1403,
		}, {
			Create("UICorner", { CornerRadius = UDim.new(0, 3) }),
		})

		local selectedCfg = self._configFile
		local promptCallback = nil

		Connect(CancelBtn.MouseButton1Click, function()
			PromptOverlay.Visible = false
			promptCallback = nil
		end)

		Connect(ConfirmBtn.MouseButton1Click, function()
			PromptOverlay.Visible = false
			if promptCallback then
				promptCallback(PromptInput.Text)
				promptCallback = nil
			end
		end)

		local function OpenPrompt(mode, text, cb)
			PromptTitle.Text = text
			PromptInput.Text = ""
			PromptInputHolder.Visible = (mode == "input")
			promptCallback = cb
			PromptOverlay.Visible = true
		end

		local RefreshConfigList

		local contextActions = {
			{
				Name = "Load",
				Action = function()
					self:LoadConfiguration(selectedCfg)
					self:Notify({ Title = "Config", Content = "Загружен конфиг: " .. selectedCfg, Duration = 2.5 })
					RefreshConfigList()
				end,
			},
			{
				Name = "Save",
				Action = function()
					self:SaveConfiguration(selectedCfg)
					self:Notify({ Title = "Config", Content = "Сохранён конфиг: " .. selectedCfg, Duration = 2.5 })
					RefreshConfigList()
				end,
			},
			{
				Name = "Create config",
				Action = function()
					OpenPrompt("input", "Enter Config Name", function(name)
						name = name:gsub("[^%w_%-]", "")
						if name ~= "" then
							selectedCfg = name
							self._configFile = name
							self:SaveConfiguration(name)
							RefreshConfigList()
						end
					end)
				end,
			},
			{
				Name = "Set As Autoload",
				Action = function()
					if CanWriteFiles() then
						pcall(writefile, self._configsFolder .. "/" .. self._autoloadFile, selectedCfg)
						self:Notify({ Title = "Autoload", Content = "Автозагрузка: " .. selectedCfg, Duration = 2.5 })
					end
				end,
			},
			{
				Name = "Delete",
				Action = function()
					OpenPrompt("confirm", "Are you sure you want to delete '" .. selectedCfg .. "'?", function()
						if type(delfile) == "function" and isfile(self._configsFolder .. "/" .. selectedCfg .. ".json") then
							pcall(delfile, self._configsFolder .. "/" .. selectedCfg .. ".json")
						end
						RefreshConfigList()
					end)
				end,
			},
		}

		for _, item in ipairs(contextActions) do
			local row = Create("TextButton", {
				Parent = CfgContext,
				BackgroundTransparency = 1,
				Size = UDim2.new(1, 0, 0, 25),
				Text = "",
				ZIndex = 1301,
			}, {
				Create("UIPadding", { PaddingLeft = UDim.new(0, 8) }),
				Create("TextLabel", {
					BackgroundTransparency = 1,
					Size = UDim2.new(1, 0, 1, 0),
					Font = Enum.Font.GothamMedium,
					Text = item.Name,
					TextColor3 = Color3.fromRGB(255, 255, 255),
					TextSize = 13,
					TextTransparency = 0.25,
					TextXAlignment = Enum.TextXAlignment.Left,
					ZIndex = 1302,
				}),
			})
			Connect(row.MouseButton1Click, function()
				CfgContext.Visible = false
				item.Action()
			end)
		end

		RefreshConfigList = function()
			for _, ch in ipairs(ConfigContainer:GetChildren()) do
				if ch:IsA("TextButton") then
					ch:Destroy()
				end
			end

			local names = { self._configFile }
			if type(listfiles) == "function" and type(isfolder) == "function" and isfolder(self._configsFolder) then
				local ok, files = pcall(listfiles, self._configsFolder)
				if ok and type(files) == "table" then
					names = {}
					for _, f in ipairs(files) do
						local n = f:match("([^/\\]+)%.json$")
						if n then
							table.insert(names, n)
						end
					end
					if #names == 0 then
						table.insert(names, self._configFile)
					end
				end
			end

			for _, cfgName in ipairs(names) do
				local isCurrent = (cfgName == self._configFile)
				local btn = Create("TextButton", {
					Parent = ConfigContainer,
					BackgroundTransparency = 1,
					Size = UDim2.new(1, 0, 0, 24),
					Text = "",
				}, {
					Create("UIListLayout", {
						FillDirection = Enum.FillDirection.Horizontal,
						VerticalAlignment = Enum.VerticalAlignment.Center,
						Padding = UDim.new(0, 5),
					}),
					Create("ImageLabel", {
						BackgroundTransparency = 1,
						Size = UDim2.new(0, 14, 0, 14),
						Image = "rbxassetid://137406614018357",
						ImageTransparency = isCurrent and 0.1 or 0.45,
					}),
					Create("TextLabel", {
						BackgroundTransparency = 1,
						Size = UDim2.new(1, -20, 1, 0),
						Font = Enum.Font.GothamMedium,
						Text = cfgName,
						TextColor3 = Color3.fromRGB(240, 240, 240),
						TextSize = 13,
						TextTransparency = isCurrent and 0.1 or 0.45,
						TextXAlignment = Enum.TextXAlignment.Left,
					}),
				})

				Connect(btn.MouseButton1Click, function()
					selectedCfg = cfgName
					local pos = btn.AbsolutePosition - Overhead.AbsolutePosition
					CfgContext.Position = UDim2.fromOffset(pos.X + 10, math.min(pos.Y, Overhead.AbsoluteSize.Y - 140))
					CfgContext.Visible = not CfgContext.Visible
				end)
			end
		end

		local cfgExpanded = true
		Connect(CfgTopbar.MouseButton1Click, function()
			cfgExpanded = not cfgExpanded
			ConfigContainer.Visible = cfgExpanded
			Tween(CfgArrow, TWEEN_FAST, { Rotation = cfgExpanded and 0 or 180 })
			Tween(ConfigHolder, TWEEN_FAST, { Size = cfgExpanded and UDim2.new(1, 0, 0.38, 0) or UDim2.new(1, 0, 0, 30) })
			Tween(TabsContainer, TWEEN_FAST, { Size = cfgExpanded and UDim2.new(1, 0, 0.62, 0) or UDim2.new(1, 0, 1, -30) })
		end)

		RefreshConfigList()
	end

	-- Window State & Tab Management
	local Window = {
		_tabs = {},
		_activeTab = nil,
	}

	-- Live Search Filter in TopBar
	Connect(SearchBox:GetPropertyChangedSignal("Text"), function()
		local query = string.lower(SearchBox.Text)
		local active = Window._activeTab
		if not active then
			return
		end

		for _, sec in ipairs(active._sections) do
			local anyVisible = false
			for _, item in ipairs(sec._items) do
				local match = (query == "" or string.find(string.lower(item.Name), query, 1, true) ~= nil)
				item.Frame.Visible = match
				if match then
					anyVisible = true
				end
			end
			sec.Frame.Visible = (query == "" or anyVisible)
		end
	end)

	local function SelectTab(tabObj)
		CloseDropdownPopup()
		ColorPopup.Visible = false

		for _, t in ipairs(Window._tabs) do
			local isSelected = (t == tabObj)
			t._page.Visible = isSelected
			Tween(t._button, TWEEN_FAST, {
				BackgroundTransparency = isSelected and 0.90 or 1,
			})
			Tween(t._titleLabel, TWEEN_FAST, {
				TextTransparency = isSelected and 0.15 or 0.50,
			})
			Tween(t._iconLabel, TWEEN_FAST, {
				ImageTransparency = isSelected and 0.15 or 0.50,
			})
		end
		Window._activeTab = tabObj
		SearchBox.Text = ""
	end

	--// Tab Creation (Rayfield: Window:CreateTab(Name, Image))
	function Window:CreateTab(tabName, tabImage)
		tabName = tabName or "Tab"
		local iconAsset = NormalizeAsset(tabImage) or "rbxassetid://132393166944285"

		local TabBtn = Create("TextButton", {
			Name = tabName,
			Parent = TabsContainer,
			BackgroundColor3 = Color3.fromRGB(255, 255, 255),
			BackgroundTransparency = 1,
			BorderSizePixel = 0,
			AutoButtonColor = false,
			Text = "",
			Size = UDim2.new(1, 0, 0, 31),
		}, {
			Create("UICorner", { CornerRadius = UDim.new(0, 4) }),
			Create("UIPadding", { PaddingLeft = UDim.new(0, 10), PaddingRight = UDim.new(0, 10) }),
			Create("UIListLayout", {
				FillDirection = Enum.FillDirection.Horizontal,
				VerticalAlignment = Enum.VerticalAlignment.Center,
				SortOrder = Enum.SortOrder.LayoutOrder,
				Padding = UDim.new(0, 6),
			}),
		})

		local TabIcon = Create("ImageLabel", {
			Name = "Icon",
			Parent = TabBtn,
			BackgroundTransparency = 1,
			LayoutOrder = 0,
			Size = UDim2.new(0, 16, 0, 16),
			Image = iconAsset,
			ImageColor3 = Color3.fromRGB(235, 245, 255),
			ImageTransparency = 0.50,
		})

		local TabTitle = Create("TextLabel", {
			Name = "Title",
			Parent = TabBtn,
			BackgroundTransparency = 1,
			LayoutOrder = 1,
			Size = UDim2.new(1, -22, 1, 0),
			Font = Enum.Font.GothamMedium,
			Text = tabName,
			TextColor3 = Color3.fromRGB(235, 245, 255),
			TextSize = 13,
			TextTransparency = 0.50,
			TextXAlignment = Enum.TextXAlignment.Left,
		})

		-- Tab Page with 2 Columns (matching AsphaltUI's Category1 & Category1_2)
		local ElementsHolder = Create("ScrollingFrame", {
			Name = tabName .. "_Page",
			Parent = ContentHolder,
			BackgroundTransparency = 1,
			BorderSizePixel = 0,
			Size = UDim2.new(1, 0, 1, 0),
			CanvasSize = UDim2.new(0, 0, 0, 0),
			AutomaticCanvasSize = Enum.AutomaticSize.Y,
			ScrollBarThickness = 2,
			ScrollBarImageColor3 = Color3.fromRGB(230, 230, 230),
			Visible = false,
		}, {
			Create("UIPadding", {
				PaddingTop = UDim.new(0, 5),
				PaddingBottom = UDim.new(0, 8),
				PaddingLeft = UDim.new(0, 5),
				PaddingRight = UDim.new(0, 5),
			}),
			Create("UIListLayout", {
				FillDirection = Enum.FillDirection.Horizontal,
				SortOrder = Enum.SortOrder.LayoutOrder,
				Padding = UDim.new(0, 8),
			}),
		})

		local LeftCol = Create("Frame", {
			Name = "Column1",
			Parent = ElementsHolder,
			BackgroundTransparency = 1,
			LayoutOrder = 1,
			Size = UDim2.new(0.5, -4, 0, 0),
			AutomaticSize = Enum.AutomaticSize.Y,
		}, {
			Create("UIListLayout", { SortOrder = Enum.SortOrder.LayoutOrder, Padding = UDim.new(0, 8) }),
		})

		local RightCol = Create("Frame", {
			Name = "Column2",
			Parent = ElementsHolder,
			BackgroundTransparency = 1,
			LayoutOrder = 2,
			Size = UDim2.new(0.5, -4, 0, 0),
			AutomaticSize = Enum.AutomaticSize.Y,
		}, {
			Create("UIListLayout", { SortOrder = Enum.SortOrder.LayoutOrder, Padding = UDim.new(0, 8) }),
		})

		local Tab = {
			_button = TabBtn,
			_titleLabel = TabTitle,
			_iconLabel = TabIcon,
			_page = ElementsHolder,
			_columns = { LeftCol, RightCol },
			_sections = {},
			_defaultSection = nil,
		}

		Connect(TabBtn.MouseButton1Click, function()
			SelectTab(Tab)
		end)

		--// Section Creation (Rayfield: Tab:CreateSection(Name))
		function Tab:CreateSection(sectionName, side)
			sectionName = sectionName or "General"

			-- Auto-balance between Left & Right columns if side isn't forced
			local targetCol = LeftCol
			if side == 2 or side == "Right" then
				targetCol = RightCol
			elseif side == nil then
				if #RightCol:GetChildren() < #LeftCol:GetChildren() then
					targetCol = RightCol
				end
			end

			local SubCategory = Create("Frame", {
				Name = "SubCategory",
				Parent = targetCol,
				BackgroundColor3 = Color3.fromRGB(255, 255, 255),
				BackgroundTransparency = 0.97,
				BorderSizePixel = 0,
				Size = UDim2.new(1, 0, 0, 0),
				AutomaticSize = Enum.AutomaticSize.Y,
			}, {
				Create("UIListLayout", { SortOrder = Enum.SortOrder.LayoutOrder }),
				Create("UIStroke", {
					Color = Color3.fromRGB(255, 255, 255),
					Transparency = 0.93,
					ApplyStrokeMode = Enum.ApplyStrokeMode.Border,
				}),
				Create("UICorner", { CornerRadius = UDim.new(0, 3) }),
			})

			local SecTopbar = Create("Frame", {
				Name = "Topbar",
				Parent = SubCategory,
				BackgroundTransparency = 1,
				LayoutOrder = 1,
				Size = UDim2.new(1, 0, 0, 34),
			}, {
				Create("UIPadding", { PaddingLeft = UDim.new(0, 8), PaddingRight = UDim.new(0, 8) }),
				Create("Frame", {
					Name = "Stroke",
					AnchorPoint = Vector2.new(0.5, 1),
					BackgroundColor3 = Color3.fromRGB(255, 255, 255),
					BackgroundTransparency = 0.88,
					BorderSizePixel = 0,
					Position = UDim2.new(0.5, 0, 1, 0),
					Size = UDim2.new(1, 16, 0, 1),
				}),
			})

			local TextHolder = Create("Frame", {
				Name = "TextHolder",
				Parent = SecTopbar,
				BackgroundTransparency = 1,
				Size = UDim2.new(1, 0, 1, 0),
			}, {
				Create("UIListLayout", {
					FillDirection = Enum.FillDirection.Horizontal,
					VerticalAlignment = Enum.VerticalAlignment.Center,
					SortOrder = Enum.SortOrder.LayoutOrder,
					Padding = UDim.new(0, 5),
				}),
				Create("ImageLabel", {
					Name = "Icon",
					BackgroundTransparency = 1,
					LayoutOrder = -1,
					Size = UDim2.new(0, 15, 0, 15),
					Image = "rbxassetid://120741402499294",
					ImageTransparency = 0.25,
				}),
			})

			local CategoryTitle = Create("TextLabel", {
				Name = "CategoryTitle",
				Parent = TextHolder,
				BackgroundTransparency = 1,
				Size = UDim2.new(1, -22, 1, 0),
				Font = Enum.Font.GothamMedium,
				Text = sectionName,
				TextColor3 = Color3.fromRGB(255, 255, 255),
				TextSize = 14,
				TextTransparency = 0.25,
				TextXAlignment = Enum.TextXAlignment.Left,
			})

			local ElementsContainer = Create("Frame", {
				Name = "ElementsContainer",
				Parent = SubCategory,
				BackgroundTransparency = 1,
				LayoutOrder = 2,
				Size = UDim2.new(1, 0, 0, 0),
				AutomaticSize = Enum.AutomaticSize.Y,
			}, {
				Create("UIPadding", {
					PaddingTop = UDim.new(0, 4),
					PaddingBottom = UDim.new(0, 8),
					PaddingLeft = UDim.new(0, 8),
					PaddingRight = UDim.new(0, 8),
				}),
				Create("UIListLayout", {
					SortOrder = Enum.SortOrder.LayoutOrder,
					Padding = UDim.new(0, 5),
				}),
			})

			local Section = {
				Frame = SubCategory,
				_container = ElementsContainer,
				_items = {},
			}
			table.insert(Tab._sections, Section)

			function Section:Set(newName)
				CategoryTitle.Text = tostring(newName)
			end

			--// 1. Toggle
			function Section:CreateToggle(opts)
				opts = opts or {}
				local name = opts.Name or "Toggle"
				local state = opts.CurrentValue == true
				local flag = opts.Flag
				local info = opts.Info or opts.Description
				local callback = opts.Callback or function() end

				local Row = Create("TextButton", {
					Name = "Toggle",
					Parent = ElementsContainer,
					BackgroundTransparency = 1,
					AutoButtonColor = false,
					Text = "",
					Size = UDim2.new(1, 0, 0, 32),
				})
				table.insert(Section._items, { Name = name, Frame = Row })

				local Title = Create("TextLabel", {
					Name = "Title",
					Parent = Row,
					BackgroundTransparency = 1,
					Size = UDim2.new(1, -75, 1, 0),
					Font = Enum.Font.GothamMedium,
					Text = name,
					TextColor3 = Color3.fromRGB(255, 255, 255),
					TextSize = 13,
					TextTransparency = state and 0.15 or 0.50,
					TextXAlignment = Enum.TextXAlignment.Left,
					TextTruncate = Enum.TextTruncate.AtEnd,
				})

				local RightContainer = Create("Frame", {
					Name = "RightSiteContainer",
					Parent = Row,
					AnchorPoint = Vector2.new(1, 0),
					BackgroundTransparency = 1,
					Position = UDim2.new(1, 0, 0, 0),
					Size = UDim2.new(0, 80, 1, 0),
				}, {
					Create("UIListLayout", {
						FillDirection = Enum.FillDirection.Horizontal,
						HorizontalAlignment = Enum.HorizontalAlignment.Right,
						VerticalAlignment = Enum.VerticalAlignment.Center,
						SortOrder = Enum.SortOrder.LayoutOrder,
						Padding = UDim.new(0, 5),
					}),
				})

				local Desc = Create("TextLabel", {
					Name = "Description",
					Parent = RightContainer,
					BackgroundTransparency = 1,
					LayoutOrder = 1,
					Size = UDim2.new(0, 18, 0, 18),
					Font = Enum.Font.GothamMedium,
					Text = "(?)",
					TextColor3 = Color3.fromRGB(150, 150, 150),
					TextSize = 13,
					Visible = false,
				})
				BindTooltip(Desc, info)

				local ToggleHolder = Create("Frame", {
					Name = "ToggleHolder",
					Parent = RightContainer,
					BackgroundTransparency = 1,
					LayoutOrder = 4,
					Size = UDim2.new(0, 40, 1, 0),
				})

				local MainToggle = Create("Frame", {
					Name = "MainToggle",
					Parent = ToggleHolder,
					AnchorPoint = Vector2.new(0, 0.5),
					BackgroundColor3 = state and AsphaltLib.Theme.ToggleOn or Color3.fromRGB(255, 255, 255),
					BackgroundTransparency = state and 0 or 0.96,
					Position = UDim2.new(0, 0, 0.5, 0),
					Size = UDim2.new(1, 0, 0, 20),
				}, {
					Create("UICorner", { CornerRadius = UDim.new(1, 0) }),
					Create("UIPadding", { PaddingLeft = UDim.new(0, 2), PaddingRight = UDim.new(0, 2) }),
				})

				local ToggleStroke = Create("UIStroke", {
					Parent = MainToggle,
					Color = Color3.fromRGB(255, 255, 255),
					Transparency = state and 1 or 0.93,
					ApplyStrokeMode = Enum.ApplyStrokeMode.Border,
				})

				local Knob = Create("ImageLabel", {
					Name = "Knob",
					Parent = MainToggle,
					AnchorPoint = Vector2.new(1, 0.5),
					BackgroundTransparency = 1,
					Position = state and UDim2.new(1, 0, 0.5, 0) or UDim2.new(0.51, 0, 0.5, 0),
					Size = UDim2.new(0, 18, 0, 18),
					ZIndex = 2,
					Image = "rbxassetid://97439682908313",
					ImageTransparency = state and 0 or 0.30,
				})
				AddShadow(MainToggle, -1)

				local ToggleObj = { CurrentValue = state }

				function ToggleObj:Set(newVal, silent)
					state = newVal == true
					ToggleObj.CurrentValue = state
					if flag then
						AsphaltLib.Flags[flag] = state
					end

					Tween(Title, TWEEN_FAST, { TextTransparency = state and 0.15 or 0.50 })
					Tween(MainToggle, TWEEN_FAST, {
						BackgroundColor3 = state and AsphaltLib.Theme.ToggleOn or Color3.fromRGB(255, 255, 255),
						BackgroundTransparency = state and 0 or 0.96,
					})
					Tween(ToggleStroke, TWEEN_FAST, { Transparency = state and 1 or 0.93 })
					Tween(Knob, TWEEN_FAST, {
						Position = state and UDim2.new(1, 0, 0.5, 0) or UDim2.new(0.51, 0, 0.5, 0),
						ImageTransparency = state and 0 or 0.30,
					})

					if not silent then
						task.spawn(callback, state)
					end
				end

				Connect(Row.MouseButton1Click, function()
					ToggleObj:Set(not state, false)
				end)

				if flag then
					AsphaltLib.Flags[flag] = state
					AsphaltLib._flagSetters[flag] = function(v)
						ToggleObj:Set(v, false)
					end
					AsphaltLib._flagGetters[flag] = function()
						return state
					end
				end

				return ToggleObj
			end

			--// 2. Button
			function Section:CreateButton(opts)
				opts = opts or {}
				local name = opts.Name or "Button"
				local callback = opts.Callback or function() end

				local Row = Create("Frame", {
					Name = "Button",
					Parent = ElementsContainer,
					BackgroundTransparency = 1,
					Size = UDim2.new(1, 0, 0, 30),
				})
				table.insert(Section._items, { Name = name, Frame = Row })

				local TitleHolder = Create("TextButton", {
					Name = "TitleHolder",
					Parent = Row,
					AnchorPoint = Vector2.new(0.5, 0),
					BackgroundColor3 = Color3.fromRGB(255, 255, 255),
					BackgroundTransparency = 0.96,
					AutoButtonColor = false,
					Text = "",
					Position = UDim2.new(0.5, 0, 0, 0),
					Size = UDim2.new(1, 0, 1, 0),
				}, {
					Create("UICorner", { CornerRadius = UDim.new(0, 2) }),
					Create("UIStroke", {
						Color = Color3.fromRGB(255, 255, 255),
						Transparency = 0.94,
						ApplyStrokeMode = Enum.ApplyStrokeMode.Border,
					}),
					Create("UIGradient", {
						Color = ColorSequence.new({
							ColorSequenceKeypoint.new(0, Color3.fromRGB(255, 255, 255)),
							ColorSequenceKeypoint.new(0.47, Color3.fromRGB(222, 222, 222)),
							ColorSequenceKeypoint.new(1, Color3.fromRGB(212, 212, 212)),
						}),
						Rotation = 45,
					}),
				})

				local Title = Create("TextLabel", {
					Name = "Title",
					Parent = TitleHolder,
					BackgroundTransparency = 1,
					Position = UDim2.new(0, 8, 0, 0),
					Size = UDim2.new(1, -16, 1, 0),
					Font = Enum.Font.GothamMedium,
					Text = name,
					TextColor3 = Color3.fromRGB(255, 255, 255),
					TextSize = 13,
					TextTransparency = 0.45,
					TextXAlignment = Enum.TextXAlignment.Left,
				})

				Connect(TitleHolder.MouseEnter, function()
					Tween(TitleHolder, TWEEN_FAST, { BackgroundTransparency = 0.93 })
					Tween(Title, TWEEN_FAST, { TextTransparency = 0.15 })
				end)
				Connect(TitleHolder.MouseLeave, function()
					Tween(TitleHolder, TWEEN_FAST, { BackgroundTransparency = 0.96 })
					Tween(Title, TWEEN_FAST, { TextTransparency = 0.45 })
				end)
				Connect(TitleHolder.MouseButton1Click, function()
					Tween(TitleHolder, TweenInfo.new(0.08), { BackgroundTransparency = 0.89 })
					task.delay(0.08, function()
						Tween(TitleHolder, TWEEN_FAST, { BackgroundTransparency = 0.93 })
					end)
					task.spawn(callback)
				end)

				local ButtonObj = {}
				function ButtonObj:Set(newName)
					Title.Text = tostring(newName)
				end
				return ButtonObj
			end

			--// 3. Slider
			function Section:CreateSlider(opts)
				opts = opts or {}
				local name = opts.Name or "Slider"
				local range = opts.Range or { 0, 100 }
				local minVal, maxVal = range[1] or 0, range[2] or 100
				local increment = opts.Increment or 1
				local suffix = opts.Suffix and (" " .. opts.Suffix) or ""
				local current = math.clamp(opts.CurrentValue or minVal, minVal, maxVal)
				local flag = opts.Flag
				local callback = opts.Callback or function() end

				local decimals = 0
				if increment < 1 then
					local s = tostring(increment):match("%.(%d+)")
					decimals = s and #s or 2
				end

				local function RoundStep(val)
					val = math.clamp(val, minVal, maxVal)
					val = minVal + math.floor((val - minVal) / increment + 0.5) * increment
					val = math.clamp(val, minVal, maxVal)
					if decimals > 0 then
						return tonumber(string.format("%." .. decimals .. "f", val))
					end
					return math.floor(val + 0.5)
				end

				current = RoundStep(current)

				local Row = Create("Frame", {
					Name = "Slider",
					Parent = ElementsContainer,
					BackgroundTransparency = 1,
					Size = UDim2.new(1, 0, 0, 44),
				}, {
					Create("UIPadding", { PaddingTop = UDim.new(0, 4) }),
					Create("UIListLayout", { SortOrder = Enum.SortOrder.LayoutOrder, Padding = UDim.new(0, 4) }),
				})
				table.insert(Section._items, { Name = name, Frame = Row })

				local TextHolder = Create("Frame", {
					Name = "SliderTextHolder",
					Parent = Row,
					BackgroundTransparency = 1,
					Size = UDim2.new(1, 0, 0, 16),
				})

				Create("TextLabel", {
					Name = "Title",
					Parent = TextHolder,
					BackgroundTransparency = 1,
					Size = UDim2.new(1, -55, 1, 0),
					Font = Enum.Font.GothamMedium,
					Text = name,
					TextColor3 = Color3.fromRGB(255, 255, 255),
					TextSize = 13,
					TextTransparency = 0.45,
					TextXAlignment = Enum.TextXAlignment.Left,
				})

				local InputBox = Create("TextBox", {
					Name = "Input",
					Parent = TextHolder,
					AnchorPoint = Vector2.new(1, 0),
					BackgroundColor3 = Color3.fromRGB(255, 255, 255),
					BackgroundTransparency = 0.96,
					Position = UDim2.new(1, 0, 0, 0),
					Size = UDim2.new(0, 48, 1, 0),
					ClearTextOnFocus = false,
					Font = Enum.Font.GothamMedium,
					Text = tostring(current) .. suffix,
					TextColor3 = Color3.fromRGB(255, 255, 255),
					TextSize = 11,
					TextTransparency = 0.35,
				}, {
					Create("UICorner", { CornerRadius = UDim.new(0, 2) }),
					Create("UIStroke", {
						Color = Color3.fromRGB(255, 255, 255),
						Transparency = 0.90,
						ApplyStrokeMode = Enum.ApplyStrokeMode.Border,
					}),
				})

				local SliderHolder = Create("Frame", {
					Name = "SliderHolder",
					Parent = Row,
					BackgroundTransparency = 1,
					Size = UDim2.new(1, 0, 0, 18),
				})

				local Track = Create("TextButton", {
					Name = "Slider",
					Parent = SliderHolder,
					AnchorPoint = Vector2.new(0, 0.5),
					BackgroundColor3 = Color3.fromRGB(255, 255, 255),
					BackgroundTransparency = 0.96,
					AutoButtonColor = false,
					Text = "",
					Position = UDim2.new(0, 0, 0.5, 0),
					Size = UDim2.new(1, 0, 0, 9),
				}, {
					Create("UICorner", { CornerRadius = UDim.new(0, 2) }),
					Create("UIStroke", {
						Color = Color3.fromRGB(255, 255, 255),
						Transparency = 0.94,
						ApplyStrokeMode = Enum.ApplyStrokeMode.Border,
					}),
				})

				local initAlpha = (maxVal > minVal) and ((current - minVal) / (maxVal - minVal)) or 0

				local SliderBar = Create("Frame", {
					Name = "SliderBar",
					Parent = Track,
					BackgroundColor3 = Color3.fromRGB(255, 255, 255),
					BackgroundTransparency = 0.88,
					BorderSizePixel = 0,
					Size = UDim2.new(initAlpha, 0, 1, 0),
				}, {
					Create("UICorner", { CornerRadius = UDim.new(0, 2) }),
				})

				Create("Frame", {
					Name = "Knob",
					Parent = SliderBar,
					AnchorPoint = Vector2.new(0.5, 0.5),
					BackgroundColor3 = Color3.fromRGB(255, 255, 255),
					BackgroundTransparency = 0.15,
					BorderSizePixel = 0,
					Position = UDim2.new(1, 0, 0.5, 0),
					Size = UDim2.new(0, 7, 1, 5),
				}, {
					Create("UICorner", { CornerRadius = UDim.new(0, 2) }),
				})

				local SliderObj = { CurrentValue = current }

				function SliderObj:Set(newVal, silent)
					local stepped = RoundStep(tonumber(newVal) or current)
					current = stepped
					SliderObj.CurrentValue = stepped
					if flag then
						AsphaltLib.Flags[flag] = stepped
					end

					local ratio = (maxVal > minVal) and ((stepped - minVal) / (maxVal - minVal)) or 0
					SliderBar.Size = UDim2.new(ratio, 0, 1, 0)
					InputBox.Text = tostring(stepped) .. suffix

					if not silent then
						task.spawn(callback, stepped)
					end
				end

				local dragging = false
				local function UpdateFromMouse(pos)
					local rel = math.clamp((pos.X - Track.AbsolutePosition.X) / math.max(Track.AbsoluteSize.X, 1), 0, 1)
					local raw = minVal + (maxVal - minVal) * rel
					SliderObj:Set(raw, false)
				end

				Connect(Track.InputBegan, function(input)
					if input.UserInputType == Enum.UserInputType.MouseButton1 then
						dragging = true
						UpdateFromMouse(input.Position)
					end
				end)
				Connect(UserInputService.InputChanged, function(input)
					if dragging and input.UserInputType == Enum.UserInputType.MouseMovement then
						UpdateFromMouse(input.Position)
					end
				end)
				Connect(UserInputService.InputEnded, function(input)
					if input.UserInputType == Enum.UserInputType.MouseButton1 then
						dragging = false
					end
				end)

				Connect(InputBox.FocusLost, function()
					local num = tonumber(InputBox.Text:match("[%-%d%.]+"))
					if num then
						SliderObj:Set(num, false)
					else
						InputBox.Text = tostring(current) .. suffix
					end
				end)

				if flag then
					AsphaltLib.Flags[flag] = current
					AsphaltLib._flagSetters[flag] = function(v)
						SliderObj:Set(v, false)
					end
					AsphaltLib._flagGetters[flag] = function()
						return current
					end
				end

				return SliderObj
			end

			--// 4. Dropdown
			function Section:CreateDropdown(opts)
				opts = opts or {}
				local name = opts.Name or "Dropdown"
				local options = opts.Options or {}
				local multi = opts.MultipleOptions == true
				local flag = opts.Flag
				local callback = opts.Callback or function() end

				local selected = {}
				if type(opts.CurrentOption) == "table" then
					for _, v in ipairs(opts.CurrentOption) do
						table.insert(selected, v)
					end
				elseif type(opts.CurrentOption) == "string" then
					table.insert(selected, opts.CurrentOption)
				end

				local Row = Create("Frame", {
					Name = "Dropdown",
					Parent = ElementsContainer,
					BackgroundTransparency = 1,
					Size = UDim2.new(1, 0, 0, 30),
				})
				table.insert(Section._items, { Name = name, Frame = Row })

				Create("TextLabel", {
					Name = "Title",
					Parent = Row,
					BackgroundTransparency = 1,
					Size = UDim2.new(0.42, -5, 1, 0),
					Font = Enum.Font.GothamMedium,
					Text = name,
					TextColor3 = Color3.fromRGB(255, 255, 255),
					TextSize = 13,
					TextTransparency = 0.45,
					TextWrapped = true,
					TextXAlignment = Enum.TextXAlignment.Left,
				})

				local DropBox = Create("TextButton", {
					Name = "Dropdown",
					Parent = Row,
					AnchorPoint = Vector2.new(1, 0),
					BackgroundColor3 = Color3.fromRGB(255, 255, 255),
					BackgroundTransparency = 0.96,
					AutoButtonColor = false,
					Text = "",
					Position = UDim2.new(1, 0, 0, 0),
					Size = UDim2.new(0.58, 0, 1, 0),
				}, {
					Create("UICorner", { CornerRadius = UDim.new(0, 2) }),
					Create("UIStroke", {
						Color = Color3.fromRGB(255, 255, 255),
						Transparency = 0.94,
						ApplyStrokeMode = Enum.ApplyStrokeMode.Border,
					}),
				})

				local ChoosedLabel = Create("TextLabel", {
					Name = "Choosed",
					Parent = DropBox,
					BackgroundTransparency = 1,
					Position = UDim2.new(0, 7, 0, 0),
					Size = UDim2.new(1, -24, 1, 0),
					Font = Enum.Font.GothamMedium,
					Text = "Choose",
					TextColor3 = Color3.fromRGB(255, 255, 255),
					TextSize = 12,
					TextTransparency = 0.40,
					TextTruncate = Enum.TextTruncate.AtEnd,
					TextXAlignment = Enum.TextXAlignment.Left,
				})

				local CloseIcon = Create("ImageLabel", {
					Name = "CloseIcon",
					Parent = DropBox,
					AnchorPoint = Vector2.new(1, 0.5),
					BackgroundTransparency = 1,
					Position = UDim2.new(1, -6, 0.5, 0),
					Size = UDim2.new(0, 13, 0, 13),
					Image = "rbxassetid://120673198521684",
				})

				local DropdownObj = {
					CurrentOption = selected,
					_arrow = CloseIcon,
				}

				local function IsSelected(opt)
					return table.find(selected, opt) ~= nil
				end

				local function UpdateChoosedText()
					if #selected == 0 then
						ChoosedLabel.Text = "Choose"
						ChoosedLabel.TextTransparency = 0.50
					else
						ChoosedLabel.Text = table.concat(selected, ", ")
						ChoosedLabel.TextTransparency = 0.15
					end
					DropdownObj.CurrentOption = selected
					if flag then
						AsphaltLib.Flags[flag] = selected
					end
				end

				local function RebuildPopupList()
					for _, ch in ipairs(DropdownOptionsContainer:GetChildren()) do
						if ch:IsA("TextButton") then
							ch:Destroy()
						end
					end

					for _, opt in ipairs(options) do
						local active = IsSelected(opt)
						local optBtn = Create("TextButton", {
							Name = tostring(opt),
							Parent = DropdownOptionsContainer,
							BackgroundTransparency = 1,
							Size = UDim2.new(1, 0, 0, 24),
							Text = "",
							ZIndex = 1202,
						}, {
							Create("UIPadding", { PaddingLeft = UDim.new(0, 7), PaddingRight = UDim.new(0, 7) }),
						})

						if active then
							Create("Frame", {
								Name = "Circle",
								Parent = optBtn,
								AnchorPoint = Vector2.new(0, 0.5),
								BackgroundColor3 = Color3.fromRGB(255, 255, 255),
								BorderSizePixel = 0,
								Position = UDim2.new(0, 0, 0.5, 0),
								Size = UDim2.new(0, 5, 0, 5),
								ZIndex = 1203,
							}, {
								Create("UICorner", { CornerRadius = UDim.new(1, 0) }),
							})
						end

						Create("TextLabel", {
							Name = "Title",
							Parent = optBtn,
							BackgroundTransparency = 1,
							Position = UDim2.new(0, active and 12 or 0, 0, 0),
							Size = UDim2.new(1, active and -12 or 0, 1, 0),
							Font = Enum.Font.GothamMedium,
							Text = tostring(opt),
							TextColor3 = Color3.fromRGB(255, 255, 255),
							TextSize = 13,
							TextTransparency = active and 0.10 or 0.50,
							TextXAlignment = Enum.TextXAlignment.Left,
							ZIndex = 1203,
						})

						Connect(optBtn.MouseButton1Click, function()
							if multi then
								local idx = table.find(selected, opt)
								if idx then
									table.remove(selected, idx)
								else
									table.insert(selected, opt)
								end
								UpdateChoosedText()
								RebuildPopupList()
								task.spawn(callback, selected)
							else
								selected = { opt }
								UpdateChoosedText()
								CloseDropdownPopup()
								task.spawn(callback, selected)
							end
						end)
					end
				end

				function DropdownObj:Set(newOpt, silent)
					selected = {}
					if type(newOpt) == "table" then
						for _, v in ipairs(newOpt) do
							table.insert(selected, v)
						end
					elseif newOpt ~= nil then
						table.insert(selected, newOpt)
					end
					UpdateChoosedText()
					if activeDropdownOwner == DropdownObj and DropdownPopup.Visible then
						RebuildPopupList()
					end
					if not silent then
						task.spawn(callback, selected)
					end
				end

				function DropdownObj:Refresh(newOptions)
					options = newOptions or {}
					if activeDropdownOwner == DropdownObj and DropdownPopup.Visible then
						RebuildPopupList()
					end
				end

				Connect(DropBox.MouseButton1Click, function()
					if activeDropdownOwner == DropdownObj and DropdownPopup.Visible then
						CloseDropdownPopup()
						return
					end
					ColorPopup.Visible = false
					if activeDropdownOwner and activeDropdownOwner._arrow then
						Tween(activeDropdownOwner._arrow, TWEEN_FAST, { Rotation = 0 })
					end
					activeDropdownOwner = DropdownObj
					RebuildPopupList()

					local pos = DropBox.AbsolutePosition - Overhead.AbsolutePosition
					local height = math.clamp(#options * 24 + 6, 30, 145)
					DropdownPopup.Size = UDim2.fromOffset(DropBox.AbsoluteSize.X, height)
					DropdownPopup.Position = UDim2.fromOffset(pos.X, pos.Y + DropBox.AbsoluteSize.Y + 4)
					DropdownPopup.Visible = true
					Tween(CloseIcon, TWEEN_FAST, { Rotation = 180 })
				end)

				UpdateChoosedText()

				if flag then
					AsphaltLib.Flags[flag] = selected
					AsphaltLib._flagSetters[flag] = function(v)
						DropdownObj:Set(v, false)
					end
					AsphaltLib._flagGetters[flag] = function()
						return selected
					end
				end

				return DropdownObj
			end

			--// 5. ColorPicker
			function Section:CreateColorPicker(opts)
				opts = opts or {}
				local name = opts.Name or "Color Picker"
				local color = opts.Color or Color3.fromRGB(255, 0, 0)
				local alpha = opts.Alpha or 1
				local flag = opts.Flag
				local info = opts.Info or opts.Description
				local callback = opts.Callback or function() end

				local Row = Create("Frame", {
					Name = "ColorPicker",
					Parent = ElementsContainer,
					BackgroundTransparency = 1,
					Size = UDim2.new(1, 0, 0, 32),
				})
				table.insert(Section._items, { Name = name, Frame = Row })

				Create("TextLabel", {
					Name = "Title",
					Parent = Row,
					BackgroundTransparency = 1,
					Size = UDim2.new(1, -65, 1, 0),
					Font = Enum.Font.GothamMedium,
					Text = name,
					TextColor3 = Color3.fromRGB(255, 255, 255),
					TextSize = 13,
					TextTransparency = 0.45,
					TextXAlignment = Enum.TextXAlignment.Left,
				})

				local RightContainer = Create("Frame", {
					Name = "RightSiteContainer",
					Parent = Row,
					AnchorPoint = Vector2.new(1, 0),
					BackgroundTransparency = 1,
					Position = UDim2.new(1, 0, 0, 0),
					Size = UDim2.new(0, 70, 1, 0),
				}, {
					Create("UIListLayout", {
						FillDirection = Enum.FillDirection.Horizontal,
						HorizontalAlignment = Enum.HorizontalAlignment.Right,
						VerticalAlignment = Enum.VerticalAlignment.Center,
						Padding = UDim.new(0, 5),
					}),
				})

				local Desc = Create("TextLabel", {
					Name = "Description",
					Parent = RightContainer,
					BackgroundTransparency = 1,
					Size = UDim2.new(0, 18, 0, 18),
					Font = Enum.Font.GothamMedium,
					Text = "(?)",
					TextColor3 = Color3.fromRGB(150, 150, 150),
					TextSize = 13,
					Visible = false,
				})
				BindTooltip(Desc, info)

				local PickerBtn = Create("TextButton", {
					Name = "ColorPicker",
					Parent = RightContainer,
					BackgroundTransparency = 1,
					AutoButtonColor = false,
					Text = "",
					Size = UDim2.new(0, 30, 0, 17),
				}, {
					Create("UICorner", { CornerRadius = UDim.new(0, 2) }),
					Create("UIStroke", {
						Color = Color3.fromRGB(255, 255, 255),
						Transparency = 0.88,
						ApplyStrokeMode = Enum.ApplyStrokeMode.Border,
					}),
					Create("ImageLabel", {
						Name = "EmptyTexture",
						BackgroundTransparency = 1,
						Size = UDim2.new(1, 0, 1, 0),
						Image = "rbxassetid://75936605349812",
						ZIndex = 2,
					}),
				})

				local ShowColor = Create("Frame", {
					Name = "ShowColor",
					Parent = PickerBtn,
					BackgroundColor3 = color,
					BackgroundTransparency = 1 - alpha,
					BorderSizePixel = 0,
					Size = UDim2.new(1, 0, 1, 0),
					ZIndex = 3,
				}, {
					Create("UICorner", { CornerRadius = UDim.new(0, 2) }),
				})

				local PickerObj = {
					Color = color,
					Alpha = alpha,
				}

				function PickerObj:_apply(newCol, newAlpha, fireCallback)
					color = newCol
					alpha = newAlpha or alpha
					PickerObj.Color = color
					PickerObj.Alpha = alpha
					ShowColor.BackgroundColor3 = color
					ShowColor.BackgroundTransparency = 1 - alpha

					if flag then
						AsphaltLib.Flags[flag] = color
					end
					if fireCallback then
						task.spawn(callback, color, alpha)
					end
				end

				function PickerObj:Set(newCol, newAlpha)
					self:_apply(newCol, newAlpha or alpha, true)
					if activeColorPicker == self and ColorPopup.Visible then
						cpHue, cpSat, cpVal = Color3.toHSV(color)
						cpAlpha = alpha
						SyncColorPopupVisuals(false)
					end
				end

				Connect(PickerBtn.MouseButton1Click, function()
					OpenColorPopup(PickerObj, PickerBtn)
				end)

				if flag then
					AsphaltLib.Flags[flag] = color
					AsphaltLib._flagSetters[flag] = function(v)
						PickerObj:Set(v)
					end
					AsphaltLib._flagGetters[flag] = function()
						return color
					end
				end

				return PickerObj
			end

			--// 6. Keybind
			function Section:CreateKeybind(opts)
				opts = opts or {}
				local name = opts.Name or "Keybind"
				local currentKey = opts.CurrentKeybind or "None"
				local holdMode = opts.HoldToInteract == true
				local flag = opts.Flag
				local info = opts.Info or opts.Description
				local callback = opts.Callback or function() end

				if typeof(currentKey) == "EnumItem" then
					currentKey = currentKey.Name
				end

				local Row = Create("Frame", {
					Name = "Bind",
					Parent = ElementsContainer,
					BackgroundTransparency = 1,
					Size = UDim2.new(1, 0, 0, 32),
				})
				table.insert(Section._items, { Name = name, Frame = Row })

				Create("TextLabel", {
					Name = "Title",
					Parent = Row,
					BackgroundTransparency = 1,
					Size = UDim2.new(1, -75, 1, 0),
					Font = Enum.Font.GothamMedium,
					Text = name,
					TextColor3 = Color3.fromRGB(255, 255, 255),
					TextSize = 13,
					TextTransparency = 0.45,
					TextXAlignment = Enum.TextXAlignment.Left,
				})

				local RightContainer = Create("Frame", {
					Name = "RightSiteContainer",
					Parent = Row,
					AnchorPoint = Vector2.new(1, 0),
					BackgroundTransparency = 1,
					Position = UDim2.new(1, 0, 0, 0),
					Size = UDim2.new(0, 80, 1, 0),
				}, {
					Create("UIListLayout", {
						FillDirection = Enum.FillDirection.Horizontal,
						HorizontalAlignment = Enum.HorizontalAlignment.Right,
						VerticalAlignment = Enum.VerticalAlignment.Center,
						Padding = UDim.new(0, 5),
					}),
				})

				local Desc = Create("TextLabel", {
					Name = "Description",
					Parent = RightContainer,
					BackgroundTransparency = 1,
					Size = UDim2.new(0, 18, 0, 18),
					Font = Enum.Font.GothamMedium,
					Text = "(?)",
					TextColor3 = Color3.fromRGB(150, 150, 150),
					TextSize = 13,
					Visible = false,
				})
				BindTooltip(Desc, info)

				local BindBtn = Create("TextButton", {
					Name = "Bind",
					Parent = RightContainer,
					BackgroundColor3 = Color3.fromRGB(255, 255, 255),
					BackgroundTransparency = 0.96,
					AutoButtonColor = false,
					Text = "",
					Size = UDim2.new(0, 46, 0, 18),
				}, {
					Create("UICorner", { CornerRadius = UDim.new(0, 2) }),
					Create("UIStroke", {
						Color = Color3.fromRGB(255, 255, 255),
						Transparency = 0.91,
						ApplyStrokeMode = Enum.ApplyStrokeMode.Border,
					}),
				})

				local BindText = Create("TextLabel", {
					Name = "BindText",
					Parent = BindBtn,
					BackgroundTransparency = 1,
					Size = UDim2.new(1, 0, 1, 0),
					Font = Enum.Font.GothamMedium,
					Text = tostring(currentKey),
					TextColor3 = Color3.fromRGB(180, 180, 180),
					TextSize = 11,
				})

				local listening = false
				local KeybindObj = { CurrentKeybind = currentKey }

				function KeybindObj:Set(newKey)
					if typeof(newKey) == "EnumItem" then
						newKey = newKey.Name
					end
					currentKey = tostring(newKey)
					KeybindObj.CurrentKeybind = currentKey
					BindText.Text = currentKey
					if flag then
						AsphaltLib.Flags[flag] = currentKey
					end
				end

				Connect(BindBtn.MouseButton1Click, function()
					listening = true
					BindText.Text = "..."
				end)

				Connect(UserInputService.InputBegan, function(input, gpe)
					if listening then
						if input.UserInputType == Enum.UserInputType.Keyboard then
							listening = false
							if input.KeyCode == Enum.KeyCode.Escape or input.KeyCode == Enum.KeyCode.Backspace then
								KeybindObj:Set("None")
							else
								KeybindObj:Set(input.KeyCode.Name)
							end
						end
						return
					end

					if not gpe and currentKey ~= "None" and input.KeyCode.Name == currentKey then
						if holdMode then
							task.spawn(callback, true)
						else
							task.spawn(callback, currentKey)
						end
					end
				end)

				Connect(UserInputService.InputEnded, function(input)
					if holdMode and currentKey ~= "None" and input.KeyCode.Name == currentKey then
						task.spawn(callback, false)
					end
				end)

				if flag then
					AsphaltLib.Flags[flag] = currentKey
					AsphaltLib._flagSetters[flag] = function(v)
						KeybindObj:Set(v)
					end
					AsphaltLib._flagGetters[flag] = function()
						return currentKey
					end
				end

				return KeybindObj
			end

			--// 7. Input (Rayfield: CreateInput)
			function Section:CreateInput(opts)
				opts = opts or {}
				local name = opts.Name or "Input"
				local placeholder = opts.PlaceholderText or "Enter text..."
				local currentText = opts.CurrentValue or ""
				local removeAfterFocus = opts.RemoveTextAfterFocusLost == true
				local flag = opts.Flag
				local callback = opts.Callback or function() end

				local Row = Create("Frame", {
					Name = "Input",
					Parent = ElementsContainer,
					BackgroundTransparency = 1,
					Size = UDim2.new(1, 0, 0, 30),
				})
				table.insert(Section._items, { Name = name, Frame = Row })

				Create("TextLabel", {
					Name = "Title",
					Parent = Row,
					BackgroundTransparency = 1,
					Size = UDim2.new(0.45, -5, 1, 0),
					Font = Enum.Font.GothamMedium,
					Text = name,
					TextColor3 = Color3.fromRGB(255, 255, 255),
					TextSize = 13,
					TextTransparency = 0.45,
					TextXAlignment = Enum.TextXAlignment.Left,
				})

				local BoxHolder = Create("Frame", {
					Parent = Row,
					AnchorPoint = Vector2.new(1, 0),
					BackgroundColor3 = Color3.fromRGB(255, 255, 255),
					BackgroundTransparency = 0.96,
					Position = UDim2.new(1, 0, 0, 0),
					Size = UDim2.new(0.55, 0, 1, 0),
				}, {
					Create("UICorner", { CornerRadius = UDim.new(0, 2) }),
					Create("UIStroke", {
						Color = Color3.fromRGB(255, 255, 255),
						Transparency = 0.92,
						ApplyStrokeMode = Enum.ApplyStrokeMode.Border,
					}),
					Create("UIPadding", { PaddingLeft = UDim.new(0, 6), PaddingRight = UDim.new(0, 6) }),
				})

				local Box = Create("TextBox", {
					Parent = BoxHolder,
					BackgroundTransparency = 1,
					Size = UDim2.new(1, 0, 1, 0),
					ClearTextOnFocus = false,
					Font = Enum.Font.GothamMedium,
					PlaceholderColor3 = Color3.fromRGB(140, 140, 140),
					PlaceholderText = placeholder,
					Text = currentText,
					TextColor3 = Color3.fromRGB(240, 240, 240),
					TextSize = 12,
					TextXAlignment = Enum.TextXAlignment.Left,
				})

				local InputObj = { CurrentValue = currentText }

				function InputObj:Set(newText, silent)
					currentText = tostring(newText or "")
					InputObj.CurrentValue = currentText
					Box.Text = currentText
					if flag then
						AsphaltLib.Flags[flag] = currentText
					end
					if not silent then
						task.spawn(callback, currentText)
					end
				end

				Connect(Box.FocusLost, function()
					local txt = Box.Text
					InputObj.CurrentValue = txt
					if flag then
						AsphaltLib.Flags[flag] = txt
					end
					task.spawn(callback, txt)
					if removeAfterFocus then
						Box.Text = ""
					end
				end)

				if flag then
					AsphaltLib.Flags[flag] = currentText
					AsphaltLib._flagSetters[flag] = function(v)
						InputObj:Set(v, false)
					end
					AsphaltLib._flagGetters[flag] = function()
						return currentText
					end
				end

				return InputObj
			end

			--// 8. Label & Paragraph (Rayfield: CreateLabel / CreateParagraph)
			function Section:CreateLabel(text)
				local Row = Create("Frame", {
					Name = "Label",
					Parent = ElementsContainer,
					BackgroundTransparency = 1,
					Size = UDim2.new(1, 0, 0, 22),
				})
				table.insert(Section._items, { Name = tostring(text), Frame = Row })

				local Lbl = Create("TextLabel", {
					Parent = Row,
					BackgroundTransparency = 1,
					Size = UDim2.new(1, 0, 1, 0),
					Font = Enum.Font.GothamMedium,
					Text = tostring(text),
					TextColor3 = Color3.fromRGB(200, 200, 200),
					TextSize = 12,
					TextTransparency = 0.30,
					TextXAlignment = Enum.TextXAlignment.Left,
				})

				local LabelObj = {}
				function LabelObj:Set(newText)
					Lbl.Text = tostring(newText)
				end
				return LabelObj
			end

			function Section:CreateParagraph(opts)
				opts = opts or {}
				local pTitle = opts.Title or "Info"
				local pContent = opts.Content or ""

				local Row = Create("Frame", {
					Name = "Paragraph",
					Parent = ElementsContainer,
					BackgroundColor3 = Color3.fromRGB(255, 255, 255),
					BackgroundTransparency = 0.97,
					Size = UDim2.new(1, 0, 0, 0),
					AutomaticSize = Enum.AutomaticSize.Y,
				}, {
					Create("UICorner", { CornerRadius = UDim.new(0, 2) }),
					Create("UIStroke", {
						Color = Color3.fromRGB(255, 255, 255),
						Transparency = 0.94,
						ApplyStrokeMode = Enum.ApplyStrokeMode.Border,
					}),
					Create("UIPadding", {
						PaddingTop = UDim.new(0, 6),
						PaddingBottom = UDim.new(0, 6),
						PaddingLeft = UDim.new(0, 8),
						PaddingRight = UDim.new(0, 8),
					}),
					Create("UIListLayout", { SortOrder = Enum.SortOrder.LayoutOrder, Padding = UDim.new(0, 2) }),
				})
				table.insert(Section._items, { Name = pTitle .. " " .. pContent, Frame = Row })

				local TitleLbl = Create("TextLabel", {
					Parent = Row,
					BackgroundTransparency = 1,
					Size = UDim2.new(1, 0, 0, 16),
					Font = Enum.Font.GothamBold,
					Text = pTitle,
					TextColor3 = Color3.fromRGB(240, 240, 240),
					TextSize = 13,
					TextXAlignment = Enum.TextXAlignment.Left,
				})

				local ContentLbl = Create("TextLabel", {
					Parent = Row,
					BackgroundTransparency = 1,
					Size = UDim2.new(1, 0, 0, 0),
					AutomaticSize = Enum.AutomaticSize.Y,
					Font = Enum.Font.GothamMedium,
					Text = pContent,
					TextColor3 = Color3.fromRGB(170, 170, 170),
					TextSize = 12,
					TextWrapped = true,
					TextXAlignment = Enum.TextXAlignment.Left,
				})

				local ParaObj = {}
				function ParaObj:Set(newOpts)
					newOpts = newOpts or {}
					if newOpts.Title then
						TitleLbl.Text = newOpts.Title
					end
					if newOpts.Content then
						ContentLbl.Text = newOpts.Content
					end
				end
				return ParaObj
			end

			return Section
		end

		-- Allow Rayfield-style direct calls on Tab (e.g. Tab:CreateToggle) without calling CreateSection first
		local function GetDefaultSection()
			if not Tab._defaultSection then
				Tab._defaultSection = Tab:CreateSection("General", 1)
			end
			return Tab._defaultSection
		end

		for _, method in ipairs({
			"CreateToggle",
			"CreateButton",
			"CreateSlider",
			"CreateDropdown",
			"CreateColorPicker",
			"CreateKeybind",
			"CreateInput",
			"CreateLabel",
			"CreateParagraph",
		}) do
			Tab[method] = function(self, ...)
				local sec = GetDefaultSection()
				return sec[method](sec, ...)
			end
		end

		table.insert(Window._tabs, Tab)
		if #Window._tabs == 1 then
			SelectTab(Tab)
		end

		return Tab
	end

	return Window
end

return AsphaltLib
