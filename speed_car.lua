-- Speed Car Brookhaven (5 - 1000) v17 - Compact, Nitro Launch 0-55 when idle, Adhesion, Backflip 200
local Players, RunService, UserInputService, Workspace = game:GetService("Players"), game:GetService("RunService"), game:GetService("UserInputService"), game:GetService("Workspace")
local LP = Players.LocalPlayer
local parentGui = (function()
	local ok, cg = pcall(function() local f = Instance.new("Folder"); f.Parent = game:GetService("CoreGui"); f:Destroy(); return game:GetService("CoreGui") end)
	return (ok and cg) or (LP and LP:WaitForChild("PlayerGui", 10))
end)()
if not parentGui then return end
local old = parentGui:FindFirstChild("SpeedCarBrookhavenGui"); if old then old:Destroy() end

local MIN_SPD, MAX_SPD, REV_MIN, REV_MAX = 5, 1000, 15, 20
local JUMP_POWER, FLIP_DUR, JUMP_CD = 200, 0.7, 0.9
local RAY_DOWN, RAY_FRONT, STICK_FORCE = 6.5, 6.0, 48
local NITRO_MAX_MULT, NITRO_RAMP_UP, NITRO_RAMP_DOWN = 2.0, 1.35, 2.4
local NITRO_DRAIN, NITRO_REGEN, NITRO_UNLOCK = 26, 14, 20
local NITRO_LAUNCH_MAX, NITRO_LAUNCH_ACCEL = 55, 42

local carSpeed, enabled, adhesionOn, dragging = 150, true, false, false
local carBv, adhBv, adhGyro, lastRoot, lastActive, closing = nil, nil, nil, nil, nil, false
local flipping, flipT, jumpCd, savedJump, flipYaw = false, 0, 0, nil, 0
local nitroHold, nitroLock, nitroEnergy, nitroMult, launchSpeed = false, false, 100, 1.0, 0
local curNormal = Vector3.yAxis
local ctrl = { forward = false, backward = false, left = false, right = false }
local hiddenBtns = {}

local function corner(i, r) local c = Instance.new("UICorner"); c.CornerRadius = UDim.new(0, r or 8); c.Parent = i; return c end
local function stroke(i, col, th) local s = Instance.new("UIStroke"); s.Color = col or Color3.fromRGB(85, 85, 98); s.Thickness = th or 1.2; s.ApplyStrokeMode = Enum.ApplyStrokeMode.Border; s.Parent = i; return s end
local function resetCtrl() ctrl.forward, ctrl.backward, ctrl.left, ctrl.right = false, false, false, false end
local function resetNitro() nitroHold, nitroLock, nitroMult, launchSpeed = false, false, 1.0, 0 end
local function clrCar() if carBv then pcall(function() carBv:Destroy() end); carBv = nil end end
local function clrAdh()
	if adhBv then pcall(function() adhBv:Destroy() end); adhBv = nil end
	if adhGyro then pcall(function() adhGyro:Destroy() end); adhGyro = nil end
	curNormal = Vector3.yAxis
end
local function restoreJump()
	local h = LP and LP.Character and LP.Character:FindFirstChildOfClass("Humanoid")
	if h and savedJump then pcall(function() h.JumpPower = savedJump end); savedJump = nil end
end
local function getSeatRoot()
	local ch = LP and LP.Character; local h = ch and ch:FindFirstChildOfClass("Humanoid"); local s = h and h.SeatPart
	if s and s:IsA("VehicleSeat") and s.Occupant == h then return s, s.AssemblyRootPart or s, h end
	return nil, nil, h
end

local function setHiddenHud(hide)
	local pg = LP and LP:FindFirstChild("PlayerGui"); if not pg then return end
	if hide then
		local cam = Workspace.CurrentCamera; local vp = (cam and cam.ViewportSize.X > 0) and cam.ViewportSize or Vector2.new(1280, 720)
		for _, g in ipairs(pg:GetChildren()) do
			if g:IsA("ScreenGui") and g.Name ~= "SpeedCarBrookhavenGui" and not string.find(string.lower(g.Name), "delta", 1, true) then
				for _, o in ipairs(g:GetDescendants()) do
					if (o:IsA("GuiButton") or o:IsA("ImageLabel")) and not hiddenBtns[o] then
						local n = string.lower(o.Name or "")
						local t = (o:IsA("TextButton") or o:IsA("TextLabel")) and string.lower(o.Text or "") or ""
						if not (string.find(t, "rời", 1, true) or string.find(t, "leave", 1, true) or string.find(t, "exit", 1, true) or string.find(n, "jump", 1, true)) then
							local p, sz = o.AbsolutePosition, o.AbsoluteSize
							if sz.X > 0 and sz.Y > 0 then
								local cx, cy = p.X + sz.X * 0.5, p.Y + sz.Y * 0.5
								local kw = string.find(n, "gas", 1, true) or string.find(n, "brake", 1, true) or string.find(n, "throttle", 1, true) or string.find(n, "pedal", 1, true) or string.find(n, "steer", 1, true) or string.find(n, "accel", 1, true) or string.find(n, "reverse", 1, true)
								if ((cy >= vp.Y * 0.52 and (cx <= vp.X * 0.38 or cx >= vp.X * 0.62)) or kw) and o.Visible then
									hiddenBtns[o] = true; pcall(function() o.Visible = false end)
								end
							end
						end
					end
				end
			end
		end
	else
		for o in pairs(hiddenBtns) do if o and o.Parent then pcall(function() o.Visible = true end) end; hiddenBtns[o] = nil end
	end
end

local function detectNormal(seat, root, dirSign)
	local rp = RaycastParams.new(); rp.FilterType = Enum.RaycastFilterType.Exclude; rp.IgnoreWater = true
	local ex = { LP and LP.Character, seat and seat:FindFirstAncestorOfClass("Model") or seat, root }
	rp.FilterDescendantsInstances = ex
	local up, fwd = root.CFrame.UpVector, root.CFrame.LookVector * (dirSign >= 0 and 1 or -1)
	local dHit = Workspace:Raycast(root.Position, -up * RAY_DOWN, rp)
	if dHit and dHit.Normal.Magnitude > 0.1 then return dHit.Normal.Unit, true, false end
	local fHit = Workspace:Raycast(root.Position + up * 0.4, fwd * RAY_FRONT, rp)
	if fHit and fHit.Normal.Magnitude > 0.1 then return fHit.Normal.Unit, true, true end
	return Vector3.yAxis, false, false
end

-- UI
local gui = Instance.new("ScreenGui"); gui.Name = "SpeedCarBrookhavenGui"; gui.ResetOnSpawn = false; gui.IgnoreGuiInset = true; gui.DisplayOrder = 1000000; gui.Parent = parentGui
local panel = Instance.new("Frame"); panel.Size = UDim2.new(0, 246, 0, 224); panel.Position = UDim2.new(0.03, 0, 0.14, 0); panel.BackgroundColor3 = Color3.fromRGB(18, 18, 22); panel.BackgroundTransparency = 0.06; panel.Active = true; panel.Draggable = true; panel.ZIndex = 20; panel.Parent = gui; corner(panel, 10); stroke(panel, Color3.fromRGB(80, 80, 94), 1.3)
local top = Instance.new("Frame"); top.Size = UDim2.new(1, 0, 0, 30); top.BackgroundColor3 = Color3.fromRGB(26, 26, 32); top.ZIndex = 21; top.Parent = panel; corner(top, 10)
local function topBtn(txt, x, col) local b = Instance.new("TextButton"); b.Size = UDim2.new(0, 22, 0, 20); b.Position = UDim2.new(1, x, 0, 5); b.BackgroundColor3 = col; b.Text = txt; b.TextColor3 = Color3.new(1, 1, 1); b.Font = Enum.Font.GothamBold; b.TextSize = 12; b.ZIndex = 22; b.Parent = top; corner(b, 5); return b end
local titleLbl = Instance.new("TextLabel"); titleLbl.Size = UDim2.new(1, -60, 1, 0); titleLbl.Position = UDim2.new(0, 10, 0, 0); titleLbl.BackgroundTransparency = 1; titleLbl.Text = "Speed Car Brookhaven"; titleLbl.TextColor3 = Color3.fromRGB(245, 245, 250); titleLbl.Font = Enum.Font.GothamBold; titleLbl.TextSize = 12; titleLbl.TextXAlignment = Enum.TextXAlignment.Left; titleLbl.ZIndex = 22; titleLbl.Parent = top
local minBtn, closeBtn = topBtn("-", -50, Color3.fromRGB(40, 40, 48)), topBtn("X", -26, Color3.fromRGB(78, 26, 30))

local body = Instance.new("Frame"); body.Size = UDim2.new(1, -16, 1, -38); body.Position = UDim2.new(0, 8, 0, 34); body.BackgroundTransparency = 1; body.ZIndex = 21; body.Parent = panel
local valLbl = Instance.new("TextLabel"); valLbl.Size = UDim2.new(0.62, 0, 0, 22); valLbl.BackgroundTransparency = 1; valLbl.TextColor3 = Color3.fromRGB(240, 240, 248); valLbl.Font = Enum.Font.GothamBold; valLbl.TextSize = 11; valLbl.TextXAlignment = Enum.TextXAlignment.Left; valLbl.ZIndex = 22; valLbl.Parent = body
local valBox = Instance.new("TextBox"); valBox.Size = UDim2.new(0.36, 0, 0, 22); valBox.Position = UDim2.new(0.64, 0, 0, 0); valBox.BackgroundColor3 = Color3.fromRGB(28, 28, 35); valBox.TextColor3 = Color3.new(1, 1, 1); valBox.Font = Enum.Font.GothamBold; valBox.TextSize = 11; valBox.ClearTextOnFocus = false; valBox.ZIndex = 22; valBox.Parent = body; corner(valBox, 6); stroke(valBox)
local track = Instance.new("Frame"); track.Size = UDim2.new(1, 0, 0, 18); track.Position = UDim2.new(0, 0, 0, 28); track.BackgroundColor3 = Color3.fromRGB(30, 30, 38); track.Active = true; track.ZIndex = 22; track.Parent = body; corner(track, 9); stroke(track)
local fill = Instance.new("Frame"); fill.Size = UDim2.new(0.15, 0, 1, 0); fill.BackgroundColor3 = Color3.fromRGB(70, 145, 255); fill.ZIndex = 22; fill.Parent = track; corner(fill, 9)
local knob = Instance.new("Frame"); knob.Size = UDim2.new(0, 18, 0, 22); knob.AnchorPoint = Vector2.new(0.5, 0.5); knob.Position = UDim2.new(0.15, 0, 0.5, 0); knob.BackgroundColor3 = Color3.fromRGB(245, 245, 250); knob.ZIndex = 23; knob.Parent = track; corner(knob, 6)

local function syncSlider()
	local r = math.clamp((carSpeed - MIN_SPD) / (MAX_SPD - MIN_SPD), 0, 1)
	fill.Size, knob.Position = UDim2.new(r, 0, 1, 0), UDim2.new(r, 0, 0.5, 0)
	valLbl.Text = "Speed: " .. carSpeed .. " (5-1000)"
	if not valBox:IsFocused() then valBox.Text = tostring(carSpeed) end
end
local function setSpeed(v) local n = tonumber(v); if n then carSpeed = math.clamp(math.floor(n + 0.5), MIN_SPD, MAX_SPD); syncSlider() end end
local function updSliderX(x) setSpeed(MIN_SPD + math.clamp((x - track.AbsolutePosition.X) / math.max(1, track.AbsoluteSize.X), 0, 1) * (MAX_SPD - MIN_SPD)) end
track.InputBegan:Connect(function(i) if i.UserInputType == Enum.UserInputType.MouseButton1 or i.UserInputType == Enum.UserInputType.Touch then dragging = true; updSliderX(i.Position.X) end end)
UserInputService.InputChanged:Connect(function(i) if dragging and (i.UserInputType == Enum.UserInputType.MouseMovement or i.UserInputType == Enum.UserInputType.Touch) then updSliderX(i.Position.X) end end)
UserInputService.InputEnded:Connect(function(i) if i.UserInputType == Enum.UserInputType.MouseButton1 or i.UserInputType == Enum.UserInputType.Touch then dragging = false end end)
valBox.FocusLost:Connect(function() setSpeed(valBox.Text) end)

local function bodyBtn(txt, y, x, w, h, col)
	local b = Instance.new("TextButton"); b.Size = UDim2.new(w, 0, 0, h); b.Position = UDim2.new(x, 0, 0, y); b.BackgroundColor3 = col; b.Text = txt; b.TextColor3 = Color3.new(1, 1, 1); b.Font = Enum.Font.GothamBold; b.TextSize = 11; b.ZIndex = 22; b.Parent = body; corner(b, 7); stroke(b); return b
end
local toggleBtn = bodyBtn("Car Speed: ON", 52, 0, 1, 26, Color3.fromRGB(45, 95, 62))
local adhBtn = bodyBtn("Adhesion: OFF", 82, 0, 0.49, 26, Color3.fromRGB(36, 36, 46))
local nitroPanelBtn = bodyBtn("NITRO (x2)", 82, 0.51, 0.49, 26, Color3.fromRGB(48, 36, 72))

local nitroLbl = Instance.new("TextLabel"); nitroLbl.Size = UDim2.new(1, 0, 0, 14); nitroLbl.Position = UDim2.new(0, 0, 0, 111); nitroLbl.BackgroundTransparency = 1; nitroLbl.Text = "Nitro Energy: 100%"; nitroLbl.TextColor3 = Color3.fromRGB(185, 215, 255); nitroLbl.Font = Enum.Font.GothamBold; nitroLbl.TextSize = 10; nitroLbl.TextXAlignment = Enum.TextXAlignment.Left; nitroLbl.ZIndex = 22; nitroLbl.Parent = body
local nitroTrack = Instance.new("Frame"); nitroTrack.Size = UDim2.new(1, 0, 0, 10); nitroTrack.Position = UDim2.new(0, 0, 0, 125); nitroTrack.BackgroundColor3 = Color3.fromRGB(28, 28, 36); nitroTrack.ZIndex = 22; nitroTrack.Parent = body; corner(nitroTrack, 5); stroke(nitroTrack)
local nitroFill = Instance.new("Frame"); nitroFill.Size = UDim2.new(1, 0, 1, 0); nitroFill.BackgroundColor3 = Color3.fromRGB(90, 175, 255); nitroFill.ZIndex = 23; nitroFill.Parent = nitroTrack; corner(nitroFill, 5)

for idx, p in ipairs({ 25, 150, 500, 1000 }) do
	local pb = bodyBtn(tostring(p), 141, (idx - 1) * 0.252, 0.235, 20, Color3.fromRGB(28, 28, 36))
	pb.MouseButton1Click:Connect(function() setSpeed(p) end)
end
local statusLbl = Instance.new("TextLabel"); statusLbl.Size = UDim2.new(1, 0, 0, 18); statusLbl.Position = UDim2.new(0, 0, 0, 165); statusLbl.BackgroundTransparency = 1; statusLbl.Text = "Status: Waiting for driver seat..."; statusLbl.TextColor3 = Color3.fromRGB(175, 175, 190); statusLbl.Font = Enum.Font.Gotham; statusLbl.TextSize = 10; statusLbl.TextXAlignment = Enum.TextXAlignment.Left; statusLbl.ZIndex = 22; statusLbl.Parent = body
syncSlider()

local function setNitroHold(st) nitroHold = st and not nitroLock end
local function bindHold(btn, cb)
	btn.InputBegan:Connect(function(i) if i.UserInputType == Enum.UserInputType.MouseButton1 or i.UserInputType == Enum.UserInputType.Touch then cb(true) end end)
	btn.InputEnded:Connect(function(i) if i.UserInputType == Enum.UserInputType.MouseButton1 or i.UserInputType == Enum.UserInputType.Touch then cb(false) end end)
	btn.MouseLeave:Connect(function() cb(false) end)
end
bindHold(nitroPanelBtn, setNitroHold)

toggleBtn.MouseButton1Click:Connect(function()
	enabled = not enabled; toggleBtn.Text = "Car Speed: " .. (enabled and "ON" or "OFF"); toggleBtn.BackgroundColor3 = enabled and Color3.fromRGB(45, 95, 62) or Color3.fromRGB(68, 28, 32)
	if not enabled then clrCar(); clrAdh(); resetCtrl(); resetNitro(); flipping = false; restoreJump() end
end)
adhBtn.MouseButton1Click:Connect(function()
	adhesionOn = not adhesionOn; adhBtn.Text = "Adhesion: " .. (adhesionOn and "ON" or "OFF"); adhBtn.BackgroundColor3 = adhesionOn and Color3.fromRGB(45, 105, 175) or Color3.fromRGB(36, 36, 46)
	if not adhesionOn then clrAdh() end
end)

-- Mobile drive HUD
local steerGroup = Instance.new("Frame"); steerGroup.Size = UDim2.new(0, 134, 0, 62); steerGroup.Position = UDim2.new(0, 16, 1, -78); steerGroup.BackgroundTransparency = 1; steerGroup.Visible = false; steerGroup.ZIndex = 25; steerGroup.Parent = gui
local throttleGroup = Instance.new("Frame"); throttleGroup.Size = UDim2.new(0, 272, 0, 62); throttleGroup.Position = UDim2.new(1, -288, 1, -78); throttleGroup.BackgroundTransparency = 1; throttleGroup.Visible = false; throttleGroup.ZIndex = 25; throttleGroup.Parent = gui
local function hudBtn(par, txt, x, w, key, col)
	local b = Instance.new("TextButton"); b.Size = UDim2.new(0, w, 1, 0); b.Position = UDim2.new(0, x, 0, 0); b.BackgroundColor3 = col or Color3.fromRGB(24, 24, 30); b.BackgroundTransparency = 0.12; b.Text = txt; b.TextColor3 = Color3.new(1, 1, 1); b.Font = Enum.Font.GothamBold; b.TextSize = 11; b.ZIndex = 26; b.Parent = par; corner(b, 8); stroke(b)
	if key then bindHold(b, function(st) ctrl[key] = st; b.BackgroundColor3 = st and Color3.fromRGB(65, 135, 240) or Color3.fromRGB(24, 24, 30) end) end
	return b
end
hudBtn(steerGroup, "◀ LEFT", 0, 64, "left"); hudBtn(steerGroup, "RIGHT ▶", 70, 64, "right")
hudBtn(throttleGroup, "REV", 0, 62, "backward"); hudBtn(throttleGroup, "FWD", 68, 64, "forward")
local nitroHudBtn = hudBtn(throttleGroup, "NITRO", 138, 64, nil, Color3.fromRGB(68, 42, 128))
local jumpHudBtn = hudBtn(throttleGroup, "JUMP", 208, 64, nil, Color3.fromRGB(165, 78, 32))
bindHold(nitroHudBtn, setNitroHold)

jumpHudBtn.MouseButton1Click:Connect(function()
	if not enabled or flipping or jumpCd > 0 then return end
	local s, r, h = getSeatRoot(); if not s or not r then return end
	pcall(function()
		flipping, flipT, jumpCd = true, 0, JUMP_CD
		local _, yaw, _ = r.CFrame:ToOrientation(); flipYaw = yaw
		if h then if not savedJump then savedJump = h.JumpPower end; h.UseJumpPower = true; h.JumpPower = JUMP_POWER end
		r.AssemblyLinearVelocity = Vector3.new(r.AssemblyLinearVelocity.X, JUMP_POWER, r.AssemblyLinearVelocity.Z); r.AssemblyAngularVelocity = Vector3.zero
	end)
end)

local collapsed = false
minBtn.MouseButton1Click:Connect(function() collapsed = not collapsed; body.Visible = not collapsed; minBtn.Text = collapsed and "+" or "-"; panel.Size = UDim2.new(0, 246, 0, collapsed and 30 or 224) end)

local hbConn
closeBtn.MouseButton1Click:Connect(function()
	if closing then return end; closing = true; enabled = false; adhesionOn = false; flipping = false
	resetNitro(); resetCtrl(); clrCar(); clrAdh(); restoreJump(); setHiddenHud(false)
	if hbConn then hbConn:Disconnect() end; gui:Destroy()
end)

hbConn = RunService.Heartbeat:Connect(function(dt)
	if closing then return end; dt = dt or 0.016
	if jumpCd > 0 then jumpCd = math.max(0, jumpCd - dt) end
	local seat, root = getSeatRoot(); local driving = (seat ~= nil and root ~= nil); local active = driving and enabled
	steerGroup.Visible, throttleGroup.Visible = active, active
	if active ~= lastActive then lastActive = active; setHiddenHud(active) end

	local canNitro = active and nitroHold and not nitroLock and nitroEnergy > 0
	if canNitro then
		nitroEnergy = math.max(0, nitroEnergy - NITRO_DRAIN * dt)
		nitroMult = math.min(NITRO_MAX_MULT, nitroMult + NITRO_RAMP_UP * dt)
		if nitroEnergy <= 0 then nitroEnergy, nitroHold, nitroLock = 0, false, true end
	else
		nitroMult = math.max(1.0, nitroMult - NITRO_RAMP_DOWN * dt)
		nitroEnergy = math.min(100, nitroEnergy + (nitroLock and NITRO_REGEN * 1.15 or NITRO_REGEN) * dt)
		if nitroLock and nitroEnergy >= NITRO_UNLOCK then nitroLock = false end
	end

	local ratio = math.clamp(nitroEnergy / 100, 0, 1); nitroFill.Size = UDim2.new(ratio, 0, 1, 0)
	if nitroLock then
		nitroLbl.Text = string.format("Nitro: %d%% (RECHARGING)", math.floor(nitroEnergy + 0.5))
		nitroFill.BackgroundColor3, nitroHudBtn.BackgroundColor3, nitroPanelBtn.BackgroundColor3 = Color3.fromRGB(215, 70, 75), Color3.fromRGB(70, 28, 32), Color3.fromRGB(70, 28, 32)
	elseif canNitro then
		nitroLbl.Text = string.format("Nitro: %d%% (x%.2f)", math.floor(nitroEnergy + 0.5), nitroMult)
		nitroFill.BackgroundColor3, nitroHudBtn.BackgroundColor3, nitroPanelBtn.BackgroundColor3 = Color3.fromRGB(80, 235, 255), Color3.fromRGB(35, 175, 235), Color3.fromRGB(35, 175, 235)
	else
		nitroLbl.Text = string.format("Nitro Energy: %d%%", math.floor(nitroEnergy + 0.5))
		nitroFill.BackgroundColor3, nitroHudBtn.BackgroundColor3, nitroPanelBtn.BackgroundColor3 = Color3.fromRGB(90, 175, 255), Color3.fromRGB(68, 42, 128), Color3.fromRGB(48, 36, 72)
	end

	if not driving then clrCar(); clrAdh(); resetCtrl(); resetNitro(); lastRoot = nil; flipping = false; restoreJump(); statusLbl.Text = "Status: Not in driver seat"; return end
	if root ~= lastRoot then clrCar(); clrAdh(); resetNitro(); lastRoot = root; flipping = false end
	if not enabled then clrCar(); clrAdh(); resetNitro(); flipping = false; statusLbl.Text = "Status: OFF"; return end

	pcall(function()
		local throttle = (ctrl.forward and 1 or 0) - (ctrl.backward and 1 or 0)
		local steer = (ctrl.right and 1 or 0) - (ctrl.left and 1 or 0)
		local moving, steering = math.abs(throttle) > 0.05, math.abs(steer) > 0.05
		local isRev = throttle < 0
		local baseSpd = isRev and math.clamp(carSpeed, REV_MIN, REV_MAX) or carSpeed

		-- Auto-launch 0 -> 55 when Nitro is pressed while stationary
		if not moving and canNitro then
			launchSpeed = math.min(NITRO_LAUNCH_MAX, launchSpeed + NITRO_LAUNCH_ACCEL * dt)
		else
			launchSpeed = math.max(0, launchSpeed - NITRO_LAUNCH_ACCEL * 1.4 * dt)
		end

		local launching = (not moving) and canNitro and (launchSpeed > 0.5)
		local activeSpd = moving and (baseSpd * nitroMult) or (launching and launchSpeed or 0)
		local dirSign = moving and (isRev and -1 or 1) or 1

		seat.MaxSpeed, seat.Torque = math.max(seat.MaxSpeed, activeSpd), math.max(seat.Torque, 1e6)
		seat.ThrottleFloat, seat.SteerFloat, seat.Throttle, seat.Steer = throttle, 0, throttle, 0

		if flipping then
			clrAdh(); flipT = flipT + dt; local a = math.clamp(flipT / FLIP_DUR, 0, 1)
			local yawCF = CFrame.new(root.Position) * CFrame.Angles(0, flipYaw, 0)
			root.CFrame = yawCF * CFrame.Angles(-a * math.pi * 2, 0, 0); root.AssemblyAngularVelocity = Vector3.zero
			if a >= 1 then flipping = false; root.CFrame = yawCF * CFrame.new(0, 1.2, 0) end
			return
		end

		if adhesionOn then
			clrCar()
			local n, hit, wall = detectNormal(seat, root, throttle)
			curNormal = curNormal:Lerp(hit and n or Vector3.yAxis, math.clamp(dt * (hit and 6 or 4), 0, 1)).Unit
			local fwd = root.CFrame.LookVector - curNormal * root.CFrame.LookVector:Dot(curNormal)
			if fwd.Magnitude < 0.05 then fwd = Vector3.new(root.CFrame.LookVector.X, 0, root.CFrame.LookVector.Z) end
			fwd = (fwd.Magnitude < 0.05 and Vector3.zAxis or fwd).Unit
			if steering then fwd = CFrame.fromAxisAngle(curNormal, math.rad(85) * ((throttle >= 0 and -steer or steer)) * dt):VectorToWorldSpace(fwd).Unit end
			local right = fwd:Cross(curNormal); right = (right.Magnitude < 0.05 and Vector3.xAxis or right).Unit; fwd = curNormal:Cross(right).Unit
			if hit then
				if not adhGyro or adhGyro.Parent ~= root then adhGyro = Instance.new("BodyGyro"); adhGyro.MaxTorque = Vector3.new(4e5, 4e5, 4e5); adhGyro.P, adhGyro.D, adhGyro.Parent = 8000, 900, root end
				adhGyro.CFrame = CFrame.fromMatrix(root.Position, right, curNormal, -fwd)
			elseif adhGyro then adhGyro:Destroy(); adhGyro = nil end
			local vel = ((moving or launching) and fwd * (activeSpd * dirSign) or Vector3.zero) + (hit and -curNormal * STICK_FORCE or Vector3.zero)
			if not adhBv or adhBv.Parent ~= root then adhBv = Instance.new("BodyVelocity"); adhBv.MaxForce = Vector3.new(6e5, 6e5, 6e5); adhBv.P, adhBv.Parent = 8000, root end
			adhBv.Velocity, root.AssemblyAngularVelocity = vel, root.AssemblyAngularVelocity * 0.5
			statusLbl.Text = string.format("Status: ADH %s %.0f", wall and "[WALL]" or (hit and "[SLOPE]" or "[FREE]"), activeSpd)
			return
		end

		clrAdh()
		if steering then root.CFrame = root.CFrame * CFrame.Angles(0, math.rad(95) * ((throttle >= 0 and -steer or steer)) * dt, 0) end

		if moving or launching then
			root.AssemblyAngularVelocity = Vector3.zero
			local horiz = Vector3.new(root.CFrame.LookVector.X, 0, root.CFrame.LookVector.Z)
			if horiz.Magnitude > 0.01 then
				local vel = horiz.Unit * (activeSpd * dirSign)
				if not carBv or carBv.Parent ~= root then clrCar(); carBv = Instance.new("BodyVelocity"); carBv.MaxForce = Vector3.new(1e7, 0, 1e7); carBv.P, carBv.Parent = 25000, root end
				carBv.Velocity, root.AssemblyLinearVelocity = Vector3.new(vel.X, 0, vel.Z), Vector3.new(vel.X, root.AssemblyLinearVelocity.Y, vel.Z)
				statusLbl.Text = launching and string.format("Status: LAUNCH %.0f/55", activeSpd) or string.format("Status: %.0f%s%s", activeSpd, isRev and " [REV]" or " [FWD]", canNitro and string.format(" + NITRO x%.2f", nitroMult) or "")
			end
		else
			clrCar(); root.AssemblyAngularVelocity = Vector3.zero; statusLbl.Text = "Status: Idle (" .. carSpeed .. ")"
		end
	end)
end)
