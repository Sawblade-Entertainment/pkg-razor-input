local RazorInput = use "razorinput"
local RunService = use "RunService"

-- Mocking InputObject since it cannot be instantiated in Luau/Roblox
type MockInputObject = {
	KeyCode: Enum.KeyCode,
	UserInputType: Enum.UserInputType,
	UserInputState: Enum.UserInputState,
	Position: Vector3,
}

local function createMockInput(keyCode: Enum.KeyCode, state: Enum.UserInputState): MockInputObject
	return {
		KeyCode = keyCode,
		UserInputType = Enum.UserInputType.Keyboard,
		UserInputState = state,
		Position = Vector3.new(0, 0, 0),
	}
end

-- A touch keeps the same InputObject from Begin to End, so tests reuse one
-- mock per finger and mutate it.
local function mockTouch(position: Vector2): MockInputObject
	return {
		KeyCode = Enum.KeyCode.None,
		UserInputType = Enum.UserInputType.Touch,
		UserInputState = Enum.UserInputState.Begin,
		Position = Vector3.new(position.X, position.Y, 0),
	}
end

local function touchBegin(position: Vector2, gameProcessed: boolean?): MockInputObject
	local touch = mockTouch(position)
	RazorInput:input(touch :: any, gameProcessed)

	return touch
end

local function touchMove(touch: MockInputObject, position: Vector2)
	touch.UserInputState = Enum.UserInputState.Change
	touch.Position = Vector3.new(position.X, position.Y, 0)
	RazorInput:input(touch :: any)
end

local function touchEnd(touch: MockInputObject, position: Vector2?)
	touch.UserInputState = Enum.UserInputState.End
	if position then
		touch.Position = Vector3.new(position.X, position.Y, 0)
	end
	RazorInput:input(touch :: any)
end

-- Begin a touch through Touch.process and report whether a control claimed it.
local function claims(position: Vector2): boolean
	local touch = mockTouch(position)
	local claimed = RazorInput.Touch.process(touch :: any)
	touchEnd(touch)

	return claimed
end

local function center(object: GuiObject): Vector2
	return object.AbsolutePosition + object.AbsoluteSize / 2
end

local function near(a: Vector2 | Vector3 | number, b: Vector2 | Vector3 | number): boolean
	if type(a) == "number" then
		return math.abs(a - (b :: number)) < 1e-3
	end

	return ((a :: any) - (b :: any)).Magnitude < 1e-3
end

local function runKeyboardTests()
	-- Test 1: createAxis
	local axis = RazorInput.createAxis("W", "S", "A", "D")
	assert(#axis == 4, "createAxis should return 4 elements")
	assert(
		axis[1] == "W" and axis[2] == "S" and axis[3] == "A" and axis[4] == "D",
		"createAxis returned incorrect strings"
	)
	print("✅ createAxis passed")

	-- Test 2: bindAction
	local actionCalled = false
	local actionValue = false

	RazorInput:bindAction(function(pressed: boolean)
		actionCalled = true
		actionValue = pressed
	end, "Space")

	-- Simulate Press
	RazorInput:input(createMockInput(Enum.KeyCode.Space, Enum.UserInputState.Begin) :: any)
	assert(actionCalled == true, "Action should be called on input")
	assert(actionValue == true, "Action should receive 'true' for pressed")

	-- Simulate Release
	RazorInput:input(createMockInput(Enum.KeyCode.Space, Enum.UserInputState.End) :: any)
	assert(not actionValue, "Action should receive 'false' for released")
	print("✅ bindAction passed")

	-- Test 3: bindAxis (Single Key)
	local keyCalled = false
	RazorInput:bindAxis(function()
		keyCalled = true
	end, "E")

	RazorInput:input(createMockInput(Enum.KeyCode.E, Enum.UserInputState.Begin) :: any)
	assert(keyCalled == true, "Single key axis bind should trigger")
	print("✅ bindAxis (Single Key) passed")

	-- Test 4: bindAxis (Axis Table/Directional)
	local axisVector = Vector3.new(0, 0, 0)
	local axisPressed = false

	-- Bind W, S, A, D
	RazorInput:bindAxis(function(pressed: boolean, vec: Vector3)
		axisPressed = pressed
		axisVector = vec
	end, axis)

	-- Test Up (W)
	RazorInput:input(createMockInput(Enum.KeyCode.W, Enum.UserInputState.Begin) :: any)
	assert(axisVector == Vector3.new(0, 1, 0), "Pressing W should result in Vector3(0, 1, 0)")
	assert(axisPressed == true, "Axis should be pressed")

	-- Test Right (D) while still holding Up
	RazorInput:input(createMockInput(Enum.KeyCode.D, Enum.UserInputState.Begin) :: any)
	assert(axisVector == Vector3.new(1, 1, 0), "Holding W and D should result in Vector3(1, 1, 0)")

	-- Test Release Up (W) while still holding Right (D)
	RazorInput:input(createMockInput(Enum.KeyCode.W, Enum.UserInputState.End) :: any)
	assert(axisVector == Vector3.new(1, 0, 0), "Releasing W while holding D should result in Vector3(1, 0, 0)")

	-- Test Down (S) while holding Right (D)
	RazorInput:input(createMockInput(Enum.KeyCode.S, Enum.UserInputState.Begin) :: any)
	assert(axisVector == Vector3.new(1, -1, 0), "Holding D and S should result in Vector3(1, -1, 0)")

	print("✅ bindAxis (Directional) passed")

	-- Test 5: Invalid Key Handling (should not crash)
	print("Testing invalid keys (expects warnings in output)...")
	RazorInput:bindAction(function() end, "InvalidKeyName123")
	RazorInput:bindAxis(function() end, { "InvalidKey", "W", "A", "D" })

	-- An invalid key no longer stops the remaining keys from binding.
	local fallbackCalled = false
	RazorInput:bindAction(function()
		fallbackCalled = true
	end, "NotAKey", "Q")
	RazorInput:input(createMockInput(Enum.KeyCode.Q, Enum.UserInputState.Begin) :: any)
	assert(fallbackCalled, "Keys after an invalid key name should still bind")
	print("✅ Invalid Key handling passed (no crash)")
end

local function runTouchTests()
	local Touch = RazorInput.Touch

	Touch.setVisibility("always")
	assert(Touch.isVisible(), "setVisibility('always') should show the controls")

	local stick = Touch.thumbstick({ position = UDim2.fromOffset(200, 300), size = 100, deadzone = 0 })
	local button = Touch.button({ position = UDim2.fromOffset(500, 300), size = 80, text = "A" })
	local toggle = Touch.toggle({ position = UDim2.fromOffset(650, 300), size = 80, text = "Run" })
	local pad = Touch.touchpad({ position = UDim2.fromOffset(3000, 3000), size = UDim2.fromOffset(200, 200) })
	local gestures = Touch.gestures({ longPressTime = 0.2 })

	-- Let the GUI lay out so AbsolutePosition/AbsoluteSize are real.
	RunService.RenderStepped:Wait()
	RunService.RenderStepped:Wait()

	-- Thumbstick
	local stickActive, stickVector = false, Vector3.zero
	RazorInput:bindAxis(function(active: boolean, value: Vector3)
		stickActive = active
		stickVector = value
	end, stick)

	local origin = center(stick.base)
	local finger = touchBegin(origin)
	assert(stick.active and stickActive, "Touching the stick should activate it")
	assert(near(stick.value, Vector2.zero), "Touching dead center should read zero")

	touchMove(finger, origin + Vector2.new(50, 0))
	assert(near(stick.value, Vector2.new(1, 0)), "Full right should read (1, 0), got " .. tostring(stick.value))
	assert(near(stickVector, Vector3.new(1, 0, 0)), "bindAxis should receive the stick direction")

	touchMove(finger, origin + Vector2.new(0, -500))
	assert(near(stick.value, Vector2.new(0, 1)), "Dragging up past the edge should clamp to (0, 1)")

	touchMove(finger, origin + Vector2.new(0, 25))
	assert(near(stick.value, Vector2.new(0, -0.5)), "Half down should read (0, -0.5)")

	touchEnd(finger)
	assert(not stick.active and not stickActive, "Releasing should deactivate the stick")
	assert(near(stickVector, Vector3.zero), "Releasing should reset the direction")
	print("✅ Thumbstick passed")

	-- Deadzone
	local deadStick = Touch.thumbstick({ position = UDim2.fromOffset(200, 600), size = 100, deadzone = 0.2 })
	RunService.RenderStepped:Wait()
	local deadOrigin = center(deadStick.base)
	finger = touchBegin(deadOrigin)
	touchMove(finger, deadOrigin + Vector2.new(5, 0))
	assert(near(deadStick.value, Vector2.zero), "Movement inside the deadzone should read zero")
	touchMove(finger, deadOrigin + Vector2.new(30, 0))
	assert(near(deadStick.value, Vector2.new(0.5, 0)), "Deadzone should rescale: 0.6 travel -> 0.5")
	touchEnd(finger)
	deadStick:destroy()
	print("✅ Thumbstick deadzone passed")

	-- Press button
	local pressedLog = {}
	RazorInput:bindAction(function(pressed: boolean)
		table.insert(pressedLog, pressed)
	end, "F", button)

	local buttonFinger = touchBegin(center(button.root))
	assert(button.held and button.on, "Touching the button should press it")

	-- A second finger on the same button keeps it held without re-firing.
	local secondFinger = touchBegin(center(button.root))
	touchEnd(buttonFinger)
	assert(button.on, "Button stays pressed while another finger is on it")
	touchEnd(secondFinger)
	assert(not button.on and not button.held, "Releasing every finger should release the button")
	assert(
		#pressedLog == 2 and pressedLog[1] == true and pressedLog[2] == false,
		"bindAction should see one press and one release"
	)
	print("✅ Button passed")

	-- Toggle
	local toggleLog = {}
	toggle.changed:connect(function(on: boolean)
		table.insert(toggleLog, on)
	end)

	local tap = touchBegin(center(toggle.root))
	touchEnd(tap)
	assert(toggle.on, "First tap should turn the toggle on")
	tap = touchBegin(center(toggle.root))
	touchEnd(tap)
	assert(not toggle.on, "Second tap should turn the toggle off")
	toggle:set(true)
	assert(toggle.on, "set(true) should turn the toggle on")
	toggle:set(false, true)
	assert(
		#toggleLog == 3 and toggleLog[1] == true and toggleLog[2] == false and toggleLog[3] == true,
		"Toggle should fire for taps and set(), but not silent set()"
	)
	print("✅ Toggle passed")

	-- Touchpad
	local padDelta = Vector3.zero
	RazorInput:bindAxis(function(_active: boolean, delta: Vector3)
		padDelta = delta
	end, pad)

	local padCenter = center(pad.root)
	local padFinger = touchBegin(padCenter)
	assert(pad.active, "Touching the pad should activate it")
	touchMove(padFinger, padCenter + Vector2.new(10, 5))
	assert(near(padDelta, Vector3.new(10, -5, 0)), "Touchpad delta should be (10, -5), got " .. tostring(padDelta))
	touchEnd(padFinger)
	assert(not pad.active, "Releasing should deactivate the pad")
	print("✅ Touchpad passed")

	-- Gestures (well away from every control)
	local events = {}
	gestures.tap:connect(function()
		table.insert(events, "tap")
	end)
	gestures.doubleTap:connect(function()
		table.insert(events, "doubleTap")
	end)
	gestures.longPress:connect(function()
		table.insert(events, "longPress")
	end)

	local swipeDirection = nil
	gestures.swipe:connect(function(direction: string)
		swipeDirection = direction
	end)

	local panStates = {}
	gestures.pan:connect(function(_delta: Vector2, _position: Vector2, state: string)
		table.insert(panStates, state)
	end)

	local pinchScale, rotateAngle = 1, 0
	gestures.pinch:connect(function(scale: number)
		pinchScale = scale
	end)
	gestures.rotate:connect(function(angle: number)
		rotateAngle = angle
	end)

	local free = Vector2.new(5000, 5000)

	assert(not claims(free), "A touch off every control should not be claimed")
	task.wait(0.35) -- let that tap's double-tap window close
	table.clear(events)

	tap = touchBegin(free)
	touchEnd(tap)
	tap = touchBegin(free)
	touchEnd(tap)
	assert(table.concat(events, ",") == "tap,tap,doubleTap", "Two taps should fire tap, tap, doubleTap")
	print("✅ Tap / double tap passed")

	table.clear(events)
	local hold = touchBegin(free + Vector2.new(400, 0))
	task.wait(0.35)
	touchEnd(hold)
	assert(table.concat(events, ",") == "longPress", "Holding still should fire only longPress")
	print("✅ Long press passed")

	local swipe = touchBegin(free)
	touchMove(swipe, free + Vector2.new(40, 2))
	touchMove(swipe, free + Vector2.new(120, 4))
	touchEnd(swipe)
	assert(swipeDirection == "Right", "A fast drag right should swipe Right")
	assert(table.concat(panStates, ",") == "began,changed,ended", "Dragging should pan began/changed/ended")
	print("✅ Swipe / pan passed")

	local a = touchBegin(free)
	local b = touchBegin(free + Vector2.new(100, 0))
	touchMove(b, free + Vector2.new(200, 0))
	assert(near(pinchScale, 2), "Doubling finger distance should pinch to 2, got " .. pinchScale)
	touchMove(b, free + Vector2.new(0, 200))
	assert(near(rotateAngle, math.pi / 2), "Quarter turn clockwise should rotate pi/2, got " .. rotateAngle)
	table.clear(events)
	touchEnd(b)
	touchEnd(a)
	assert(#events == 0, "Fingers from a pinch should not fire taps")
	print("✅ Pinch / rotate passed")

	-- Touches that land on other game UI are ignored by gestures.
	table.clear(events)
	tap = touchBegin(free, true)
	touchEnd(tap)
	assert(#events == 0, "gameProcessed touches should not reach gestures")
	print("✅ gameProcessed passthrough passed")

	-- Disabled and hidden controls don't claim touches.
	button:setEnabled(false)
	assert(not claims(center(button.root)), "A disabled button should not claim touches")
	button:setEnabled(true)
	assert(claims(center(button.root)), "A re-enabled button should claim touches")

	Touch.setVisibility("never")
	assert(not Touch.isVisible(), "setVisibility('never') should hide the controls")
	assert(not claims(center(stick.root)), "Hidden controls should not claim touches")
	print("✅ Visibility passed")

	-- Custom images
	Touch.setVisibility("always")

	local artA = "rbxasset://textures/face.png"
	local artB = "rbxasset://textures/ui/GuiImagePlaceholder.png"
	local artC = "rbxasset://textures/loading/robloxTilt.png"

	local imageStick = Touch.thumbstick({ position = UDim2.fromOffset(200, 900), baseImage = artA, knobImage = artB })
	local imageButton = Touch.button({
		position = UDim2.fromOffset(500, 900),
		backgroundImage = artA,
		pressedImage = artB,
		image = artC,
	})
	local tintToggle = Touch.toggle({ position = UDim2.fromOffset(650, 900), backgroundImage = artA })
	local swapToggle = Touch.toggle({ position = UDim2.fromOffset(800, 900), backgroundImage = artA, onImage = artC })
	local tintedIcon =
		Touch.button({ position = UDim2.fromOffset(950, 900), image = artC, iconColor = Color3.new(1, 0, 0) })
	RunService.RenderStepped:Wait()

	local imageBase, imageKnob = imageStick.base :: any, imageStick.knob :: any
	assert(imageBase:IsA("ImageLabel") and imageBase.Image == artA, "baseImage should draw the base as that image")
	assert(imageKnob:IsA("ImageLabel") and imageKnob.Image == artB, "knobImage should draw the knob as that image")
	assert(not imageBase:FindFirstChildOfClass("UIStroke"), "Image bases should not get the default outline")
	local imageOrigin = center(imageStick.base)
	finger = touchBegin(imageOrigin)
	touchMove(finger, imageOrigin + Vector2.new(70, 0))
	assert(near(imageStick.value.Unit, Vector2.new(1, 0)), "An image stick should still steer")
	touchEnd(finger)
	print("✅ Thumbstick images passed")

	local buttonVisual = imageButton.visual :: any
	assert(buttonVisual:IsA("ImageLabel") and buttonVisual.Image == artA, "backgroundImage should draw the button")
	finger = touchBegin(center(imageButton.root))
	assert(buttonVisual.Image == artB, "pressedImage should show while held")
	touchEnd(finger)
	assert(buttonVisual.Image == artA, "Releasing should restore backgroundImage")
	local icon = imageButton.icon :: ImageLabel
	assert(icon.Image == artC and icon.ImageColor3 == Color3.new(1, 1, 1), "Icons are untinted by default")
	imageButton:setIcon(artB)
	assert(icon.Image == artB, "setIcon should swap the icon")
	assert((tintedIcon.icon :: ImageLabel).ImageColor3 == Color3.new(1, 0, 0), "iconColor should tint the icon")
	print("✅ Button images passed")

	local tintVisual = tintToggle.visual :: any
	tap = touchBegin(center(tintToggle.root))
	assert(tintVisual.Image == artA, "Without onImage, a toggle keeps its background image")
	assert(tintVisual.ImageColor3 ~= Color3.new(1, 1, 1), "A held toggle should be shaded")
	touchEnd(tap)
	assert(tintVisual.ImageColor3 == Touch.theme.accent, "Without onImage, an on toggle is tinted with the accent")
	tintToggle:set(false)
	assert(tintVisual.ImageColor3 == Color3.new(1, 1, 1), "An off toggle is untinted")

	local swapVisual = swapToggle.visual :: any
	tap = touchBegin(center(swapToggle.root))
	touchEnd(tap)
	assert(swapVisual.Image == artC and swapVisual.ImageColor3 == Color3.new(1, 1, 1), "onImage should show while on")
	swapToggle:setImages(artB, nil, artA)
	assert(swapVisual.Image == artA, "setImages should swap the on image")
	swapToggle:set(false)
	assert(swapVisual.Image == artB, "setImages should swap the background image")
	print("✅ Toggle images passed")

	for _, control in { imageStick, imageButton, tintToggle, swapToggle, tintedIcon } :: { any } do
		control:destroy()
	end

	for _, control in { stick, button, toggle, pad, gestures } :: { any } do
		control:destroy()
	end
	Touch.setVisibility("auto")
end

local function press(key: Enum.KeyCode)
	RazorInput:input(createMockInput(key, Enum.UserInputState.Begin) :: any)
end

local function release(key: Enum.KeyCode)
	RazorInput:input(createMockInput(key, Enum.UserInputState.End) :: any)
end

-- table.concat only takes strings and numbers.
local function joined(list: { any }): string
	local parts = {}
	for index, value in list do
		parts[index] = tostring(value)
	end

	return table.concat(parts, ",")
end

local function runLayoutTests()
	local Touch = RazorInput.Touch
	Touch.setVisibility("always")

	assert(RazorInput:currentLayout() == "Default", "The starting layout should be Default")

	-- Named binds: keys given here are the Default layout.
	local jumpLog = {}
	local crouchLog = {}
	local moveVector = Vector3.zero

	local jumpButton = Touch.button({ name = "LayoutJump", position = UDim2.fromOffset(500, 1200), size = 80 })
	local moveStick = Touch.thumbstick({ name = "LayoutMove", position = UDim2.fromOffset(200, 1200), size = 100 })
	local lookPad = Touch.touchpad({
		name = "LayoutLook",
		position = UDim2.fromOffset(3000, 3000),
		size = UDim2.fromOffset(200, 200),
	})

	RazorInput:bindAction("Jump", function(pressed: boolean)
		table.insert(jumpLog, pressed)
	end, "J", jumpButton)
	RazorInput:bindAction("Crouch", function(pressed: boolean)
		table.insert(crouchLog, pressed)
	end, "K")
	RazorInput:bindAxis("Move", function(_pressed: boolean, value: Vector3)
		moveVector = value
	end, RazorInput.createAxis("I", "N", "U", "O"), moveStick)

	press(Enum.KeyCode.J)
	release(Enum.KeyCode.J)
	assert(joined(jumpLog) == "true,false", "A named bind should fire from its keys")
	print("✅ Named binds passed")

	local changes = {}
	RazorInput.layoutChanged:connect(function(name: string)
		table.insert(changes, name)
	end)

	RazorInput:createLayout("Lefty", {
		keys = {
			Jump = { "H" },
			Move = { RazorInput.createAxis("Up", "Down", "Left", "Right") },
		},
		touch = {
			LayoutJump = { position = UDim2.fromOffset(100, 1300), size = 50 },
			LayoutMove = { position = UDim2.fromOffset(700, 1300), size = 160 },
			LayoutLook = { visible = false },
		},
	})
	assert(RazorInput:currentLayout() == "Default", "createLayout should not switch layouts")

	local names = RazorInput:getLayouts()
	assert(names[1] == "Default" and table.find(names, "Lefty"), "getLayouts should list Default and Lefty")

	RazorInput:setLayout("Lefty")
	assert(RazorInput:currentLayout() == "Lefty", "setLayout should switch the active layout")
	assert(table.concat(changes, ",") == "Lefty", "layoutChanged should fire with the new layout name")

	-- Keys
	table.clear(jumpLog)
	press(Enum.KeyCode.J)
	release(Enum.KeyCode.J)
	assert(#jumpLog == 0, "The Default key should stop firing under Lefty")
	press(Enum.KeyCode.H)
	release(Enum.KeyCode.H)
	assert(joined(jumpLog) == "true,false", "Lefty's key should fire Jump")

	press(Enum.KeyCode.Right)
	assert(moveVector == Vector3.new(1, 0, 0), "Lefty's axis should drive Move")
	release(Enum.KeyCode.Right)

	table.clear(crouchLog)
	press(Enum.KeyCode.K)
	release(Enum.KeyCode.K)
	assert(#crouchLog == 2, "Binds a layout leaves out keep their Default keys")
	print("✅ Layout keys passed")

	-- Touch placement
	RunService.RenderStepped:Wait()
	assert(jumpButton.root.Position == UDim2.fromOffset(100, 1300), "Layout should move the button")
	assert(jumpButton.visual.AbsoluteSize.X == 50, "Layout should resize the button")
	assert(moveStick.base.Position == UDim2.fromOffset(700, 1300), "Layout should move the stick")
	assert(moveStick.base.AbsoluteSize.X == 160, "Layout should resize the stick")
	assert(not lookPad.root.Visible, "visible = false should hide the touchpad")
	assert(not claims(center(lookPad.root)), "A control hidden by the layout should not claim touches")

	-- A stick moved by a layout still reads correctly at its new size.
	local stickVector = Vector3.zero
	moveStick.changed:connect(function(value: Vector2)
		stickVector = Vector3.new(value.X, value.Y, 0)
	end)
	local origin = center(moveStick.base)
	local finger = touchBegin(origin)
	touchMove(finger, origin + Vector2.new(80, 0))
	task.wait()
	assert(near(stickVector.Unit, Vector3.new(1, 0, 0)), "A placed stick should steer")
	assert(near(moveStick.value, Vector2.new(1, 0)), "A placed stick should read full right at its new size")
	touchEnd(finger)

	table.clear(jumpLog)
	finger = touchBegin(center(jumpButton.root))
	touchEnd(finger)
	assert(joined(jumpLog) == "true,false", "A placed button should still fire its bind")

	-- setEnabled(true) does not undo a layout's visible = false.
	lookPad:setEnabled(false)
	lookPad:setEnabled(true)
	assert(not lookPad.root.Visible, "setEnabled should respect the layout's visibility")

	-- Controls created later pick up the active layout.
	local lateButton = Touch.button({ name = "LayoutLate", position = UDim2.fromOffset(900, 1200) })
	RazorInput:createLayout(
		"Lefty",
		(function()
			local layout = RazorInput:getLayout("Lefty") :: any
			layout.touch.LayoutLate = { position = UDim2.fromOffset(950, 1250), size = 40 }
			return layout
		end)()
	)
	assert(lateButton.root.Position == UDim2.fromOffset(950, 1250), "Replacing the active layout should re-apply it")
	local laterButton = Touch.button({ name = "LayoutLate", position = UDim2.fromOffset(900, 1200) })
	assert(laterButton.root.Position == UDim2.fromOffset(950, 1250), "New controls should use the active layout")
	print("✅ Layout touch placement passed")

	-- getLayout fills in Default values.
	local default = RazorInput:getLayout("Default") :: any
	assert(default.keys.Jump[1] == "J", "getLayout('Default') should list Default keys")
	assert(default.touch.LayoutJump.size == 80, "getLayout('Default') should list control configs")
	local resolved = RazorInput:getLayout() :: any
	assert(resolved.keys.Jump[1] == "H" and resolved.keys.Crouch[1] == "K", "getLayout should merge over Default")
	assert(resolved.touch.LayoutLook.visible == false, "getLayout should keep layout placements")
	assert(resolved.touch.LayoutLook.size == UDim2.fromOffset(200, 200), "getLayout should fill in Default sizes")
	print("✅ getLayout passed")

	-- Layouts can swap keys between binds.
	RazorInput:createLayout("Swap", { keys = { Jump = { "K" }, Crouch = { "J" } } })
	RazorInput:setLayout("Swap")
	table.clear(jumpLog)
	table.clear(crouchLog)
	press(Enum.KeyCode.K)
	release(Enum.KeyCode.K)
	press(Enum.KeyCode.J)
	release(Enum.KeyCode.J)
	assert(#jumpLog == 2 and #crouchLog == 2, "Swapped keys should fire the other binds")
	assert(jumpButton.root.Position == UDim2.fromOffset(500, 1200), "Switching back restores Default placement")
	assert(lookPad.root.Visible, "Switching layouts restores Default visibility")
	print("✅ Key swap passed")

	-- Switching while a key is held releases it.
	table.clear(jumpLog)
	press(Enum.KeyCode.K)
	RazorInput:setLayout("Lefty")
	assert(joined(jumpLog) == "true,false", "Switching layouts should release held keys")
	release(Enum.KeyCode.K)

	-- Binding after a layout is active uses that layout's keys.
	RazorInput:createLayout("Late", { keys = { Use = { "Y" } } })
	RazorInput:setLayout("Late")
	local used = false
	RazorInput:bindAction("Use", function()
		used = true
	end, "T")
	press(Enum.KeyCode.Y)
	release(Enum.KeyCode.Y)
	assert(used, "A bind made under a layout should use its keys")

	-- unbind
	RazorInput:unbind("Use")
	used = false
	press(Enum.KeyCode.Y)
	assert(not used, "unbind should stop the keys firing")
	release(Enum.KeyCode.Y)

	-- Removing the active layout returns to Default.
	RazorInput:removeLayout("Late")
	assert(RazorInput:currentLayout() == "Default", "Removing the active layout should switch to Default")
	assert(not table.find(RazorInput:getLayouts(), "Late"), "Removed layouts should not be listed")
	print("✅ Layout switching passed")

	RazorInput:unbind("Jump")
	RazorInput:unbind("Crouch")
	RazorInput:unbind("Move")
	table.clear(jumpLog)
	finger = touchBegin(center(jumpButton.root))
	touchEnd(finger)
	assert(#jumpLog == 0, "unbind should detach touch controls")

	for _, control in { jumpButton, moveStick, lookPad, lateButton, laterButton } :: { any } do
		control:destroy()
	end
	RazorInput:removeLayout("Lefty")
	RazorInput:removeLayout("Swap")
	Touch.setVisibility("auto")
end

local function mockMouse(inputType: Enum.UserInputType, state: Enum.UserInputState, delta: Vector2?): any
	return {
		KeyCode = Enum.KeyCode.None,
		UserInputType = inputType,
		UserInputState = state,
		Position = Vector3.new(400, 300, 0),
		Delta = if delta then Vector3.new(delta.X, delta.Y, 0) else Vector3.zero,
	}
end

local function mouseMove(delta: Vector2)
	RazorInput:input(mockMouse(Enum.UserInputType.MouseMovement, Enum.UserInputState.Change, delta))
end

local function runMouseTests()
	-- Free look: every movement is reported, with the touchpad's shape.
	local look = RazorInput.mouseLook({ sensitivity = 0.5 })
	local moves: { { any } } = {}
	look.moved:connect(function(delta: Vector2, position: Vector2, active: boolean)
		table.insert(moves, { delta, position, active } :: { any })
	end)

	local bound: Vector3? = nil
	RazorInput:bindAxis("MouseLookTest", function(_active: boolean, value: Vector3)
		bound = value
	end, look)

	mouseMove(Vector2.new(10, 4))
	assert(#moves == 1, "Mouse movement should fire moved")
	assert(near(moves[1][1], Vector2.new(5, 2)), "Delta should be scaled by sensitivity")
	assert(near(moves[1][2], Vector2.new(400, 300)), "moved should pass the cursor position")
	assert(moves[1][3] == true, "Free look is always active")
	assert(bound and near(bound, Vector3.new(5, -2, 0)), "bindAxis should get the delta with y up, like a touchpad")

	mouseMove(Vector2.zero)
	assert(#moves == 1, "A zero delta should not fire")

	look:setEnabled(false)
	assert(
		#moves == 2 and moves[2][3] == false and near(moves[2][1], Vector2.zero),
		"Disabling should fire a final stop"
	)
	mouseMove(Vector2.new(3, 3))
	assert(#moves == 2, "A disabled look should not report movement")
	look:setEnabled(true)
	mouseMove(Vector2.new(2, 0))
	assert(#moves == 3 and moves[3][3] == true, "Re-enabling should resume reporting")

	RazorInput:unbind("MouseLookTest")
	bound = nil
	mouseMove(Vector2.new(2, 0))
	assert(not bound, "unbind should detach the mouse look")
	look:destroy()
	print("✅ Mouse look passed")

	-- Hold-to-look: only while the button is held.
	local drag = RazorInput.mouseLook({ button = "MouseButton2" })
	local dragMoves: { { any } } = {}
	drag.moved:connect(function(delta: Vector2, _position: Vector2, active: boolean)
		table.insert(dragMoves, { delta, active } :: { any })
	end)

	mouseMove(Vector2.new(4, 0))
	assert(#dragMoves == 0, "Movement without the button should not fire")

	RazorInput:input(mockMouse(Enum.UserInputType.MouseButton2, Enum.UserInputState.Begin), true)
	mouseMove(Vector2.new(4, 0))
	assert(#dragMoves == 0, "A press on other UI should not start looking")
	RazorInput:input(mockMouse(Enum.UserInputType.MouseButton2, Enum.UserInputState.End))

	RazorInput:input(mockMouse(Enum.UserInputType.MouseButton2, Enum.UserInputState.Begin))
	assert(drag.active, "Holding the button should make the look active")
	mouseMove(Vector2.new(4, -2))
	assert(#dragMoves == 1 and near(dragMoves[1][1], Vector2.new(4, -2)), "Movement while held should fire")
	RazorInput:input(mockMouse(Enum.UserInputType.MouseButton2, Enum.UserInputState.End))
	assert(#dragMoves == 2 and dragMoves[2][2] == false, "Releasing should fire a final zero delta")
	mouseMove(Vector2.new(4, 0))
	assert(#dragMoves == 2, "Movement after release should not fire")

	drag:destroy()
	print("✅ Mouse look (hold button) passed")
end

local function wheel(scroll: number, gameProcessed: boolean?)
	local input = mockMouse(Enum.UserInputType.MouseWheel, Enum.UserInputState.Change)
	input.Position = Vector3.new(400, 300, scroll)
	RazorInput:input(input, gameProcessed)
end

local function runMouseInputTests()
	local function click(inputType: Enum.UserInputType, state: Enum.UserInputState, gameProcessed: boolean?)
		RazorInput:input(mockMouse(inputType, state), gameProcessed)
	end

	-- Mouse buttons bind by name, like keys.
	local fireLog: { boolean } = {}
	RazorInput:bindAction("MouseFire", function(pressed: boolean, position: Vector3)
		table.insert(fireLog, pressed)
		assert(near(position, Vector3.new(400, 300, 0)), "Mouse buttons should pass the cursor position")
	end, "MouseButton1")

	click(Enum.UserInputType.MouseButton1, Enum.UserInputState.Begin)
	click(Enum.UserInputType.MouseButton1, Enum.UserInputState.End)
	assert(joined(fireLog) == "true,false", "MouseButton1 should press and release")

	-- A click on other UI is ignored, release included.
	table.clear(fireLog)
	click(Enum.UserInputType.MouseButton1, Enum.UserInputState.Begin, true)
	click(Enum.UserInputType.MouseButton1, Enum.UserInputState.End)
	assert(#fireLog == 0, "A gameProcessed click should not reach the bind")

	-- Roblox's KeyCode names for the buttons work too, and buttons fit in axes.
	local aimLog: { boolean } = {}
	RazorInput:bindAction("MouseAim", function(pressed: boolean)
		table.insert(aimLog, pressed)
	end, "MouseRightButton")
	click(Enum.UserInputType.MouseButton2, Enum.UserInputState.Begin)
	click(Enum.UserInputType.MouseButton2, Enum.UserInputState.End)
	assert(joined(aimLog) == "true,false", "MouseRightButton should bind MouseButton2")

	-- Layouts can move a bind onto a mouse button.
	RazorInput:createLayout("MouseLayout", { keys = { MouseFire = { "MouseButton3" } } })
	RazorInput:setLayout("MouseLayout")
	table.clear(fireLog)
	click(Enum.UserInputType.MouseButton1, Enum.UserInputState.Begin)
	click(Enum.UserInputType.MouseButton1, Enum.UserInputState.End)
	assert(#fireLog == 0, "The layout should take MouseButton1 away")
	click(Enum.UserInputType.MouseButton3, Enum.UserInputState.Begin)
	click(Enum.UserInputType.MouseButton3, Enum.UserInputState.End)
	assert(joined(fireLog) == "true,false", "The layout should bind MouseButton3")
	RazorInput:setLayout("Default")
	RazorInput:removeLayout("MouseLayout")
	print("✅ Mouse buttons passed")

	-- The wheel: MouseWheel reports the scroll, Up/Down are taps.
	local zoom: { number } = {}
	RazorInput:bindAxis("MouseZoom", function(pressed: boolean, value: Vector3)
		if pressed then
			table.insert(zoom, value.Y)
		end
	end, "MouseWheel")

	local upLog: { boolean } = {}
	RazorInput:bindAction("MouseNext", function(pressed: boolean)
		table.insert(upLog, pressed)
	end, "MouseWheelUp")

	wheel(1)
	wheel(-1)
	wheel(0)
	wheel(1, true)
	assert(joined(zoom) == "1,-1", "MouseWheel should report each scroll step")
	assert(joined(upLog) == "true,false", "MouseWheelUp should tap once, only on scroll up")

	-- Inside an axis (this takes MouseWheelUp over from MouseNext).
	local axisLog: { number } = {}
	RazorInput:bindAxis("MouseWheelAxis", function(pressed: boolean, value: Vector3)
		if pressed then
			table.insert(axisLog, value.Y)
		end
	end, RazorInput.createAxis("MouseWheelUp", "MouseWheelDown", "Z", "X"))
	wheel(1)
	wheel(-1)
	assert(joined(axisLog) == "1,-1", "Wheel names should work inside axes")
	print("✅ Mouse wheel passed")

	for _, name in { "MouseFire", "MouseAim", "MouseZoom", "MouseNext", "MouseWheelAxis" } do
		RazorInput:unbind(name)
	end

	table.clear(fireLog)
	click(Enum.UserInputType.MouseButton1, Enum.UserInputState.Begin)
	click(Enum.UserInputType.MouseButton1, Enum.UserInputState.End)
	assert(#fireLog == 0, "unbind should detach mouse buttons")
end

local function runDeviceTests()
	-- Keep a real headset out of the flat-device checks.
	RazorInput.VR._setEnabled(false)

	local start = RazorInput:device()
	assert(
		start == "KeyboardMouse" or start == "Touch" or start == "Gamepad",
		"device() should be one of the three flat devices outside VR"
	)

	local changes: { string } = {}
	local connection = RazorInput.deviceChanged:connect(function(newDevice: string)
		table.insert(changes, newDevice)
	end)

	RazorInput._updateDevice(Enum.UserInputType.Touch)
	RazorInput._updateDevice(Enum.UserInputType.Touch)
	RazorInput._updateDevice(Enum.UserInputType.Gamepad2)
	RazorInput._updateDevice(Enum.UserInputType.Focus)
	RazorInput._updateDevice(Enum.UserInputType.MouseMovement)
	RazorInput._updateDevice(Enum.UserInputType.Keyboard)

	local expected = if start == "Touch" then "Gamepad,KeyboardMouse" else "Touch,Gamepad,KeyboardMouse"
	assert(
		table.concat(changes, ",") == expected,
		"deviceChanged should fire only on a change: " .. table.concat(changes, ",")
	)
	assert(RazorInput:device() == "KeyboardMouse", "device() should follow the last input")

	connection:disconnect()
	print("✅ Device detection passed")
end

local function mockGamepad(keyCode: Enum.KeyCode, state: Enum.UserInputState, position: Vector3?): MockInputObject
	return {
		KeyCode = keyCode,
		UserInputType = Enum.UserInputType.Gamepad1,
		UserInputState = state,
		Position = position or Vector3.zero,
	}
end

local function runVRTests()
	local VR = RazorInput.VR
	local Touch = RazorInput.Touch

	VR._setEnabled(false)
	RazorInput._updateDevice(Enum.UserInputType.Keyboard)
	assert(not VR.enabled(), "_setEnabled(false) should turn VR off")

	-- Device: VR wins while the headset is on, then the last flat device returns.
	local changes: { string } = {}
	local deviceConnection = RazorInput.deviceChanged:connect(function(newDevice: string)
		table.insert(changes, newDevice)
	end)
	local enabledLog: { boolean } = {}
	local enabledConnection = VR.enabledChanged:connect(function(enabled: boolean)
		table.insert(enabledLog, enabled)
	end)

	VR._setEnabled(true)
	assert(VR.enabled(), "_setEnabled(true) should turn VR on")
	assert(RazorInput:device() == "VR", "Putting on a headset should switch the device to VR")

	RazorInput._updateDevice(Enum.UserInputType.Gamepad1)
	RazorInput._updateDevice(Enum.UserInputType.Keyboard)
	RazorInput._updateDevice(Enum.UserInputType.Gamepad1)
	assert(RazorInput:device() == "VR", "Other inputs should not leave VR")

	-- Touch controls hide in VR unless forced on.
	Touch.setVisibility("auto")
	assert(not Touch.isVisible(), "Touch controls should hide in VR")
	Touch.setVisibility("always")
	assert(Touch.isVisible(), "'always' should show touch controls even in VR")
	Touch.setVisibility("auto")

	VR._setEnabled(false)
	assert(RazorInput:device() == "Gamepad", "Leaving VR should return to the last device used")
	assert(joined(changes) == "VR,Gamepad", "deviceChanged should fire on entering and leaving VR: " .. joined(changes))
	assert(joined(enabledLog) == "true,false", "enabledChanged should fire on each change: " .. joined(enabledLog))

	deviceConnection:disconnect()
	enabledConnection:disconnect()
	print("✅ VR device detection passed")

	-- Controller names bind like keys.
	VR._setEnabled(true)

	local fireLog: { { any } } = {}
	RazorInput:bindAction("VRFire", function(pressed: boolean, value: Vector3)
		table.insert(fireLog, { pressed, value } :: { any })
	end, "VRRightTrigger")

	RazorInput:input(mockGamepad(Enum.KeyCode.ButtonR2, Enum.UserInputState.Begin, Vector3.new(0, 0, 0.8)) :: any)
	RazorInput:input(mockGamepad(Enum.KeyCode.ButtonR2, Enum.UserInputState.End) :: any)
	assert(#fireLog == 2, "VRRightTrigger should press and release")
	assert(fireLog[1][1] == true and near(fireLog[1][2].Z, 0.8), "The trigger should pass its analog value in Z")
	assert(fireLog[2][1] == false, "Releasing the trigger should release the bind")

	local moveLog: { Vector3 } = {}
	RazorInput:bindAxis("VRMove", function(_active: boolean, value: Vector3)
		table.insert(moveLog, value)
	end, "VRLeftStick")
	RazorInput:input(
		mockGamepad(Enum.KeyCode.Thumbstick1, Enum.UserInputState.Change, Vector3.new(0.5, -0.25, 0)) :: any
	)
	assert(
		#moveLog == 1 and near(moveLog[1], Vector3.new(0.5, -0.25, 0)),
		"VRLeftStick should pass the stick direction"
	)

	-- Layouts can move a bind to another controller.
	RazorInput:createLayout("LeftHanded", { keys = { VRFire = { "VRLeftTrigger" } } })
	RazorInput:setLayout("LeftHanded")
	table.clear(fireLog)
	RazorInput:input(mockGamepad(Enum.KeyCode.ButtonR2, Enum.UserInputState.Begin, Vector3.new(0, 0, 1)) :: any)
	RazorInput:input(mockGamepad(Enum.KeyCode.ButtonR2, Enum.UserInputState.End) :: any)
	assert(#fireLog == 0, "The right trigger should stop firing after the layout moves the bind")
	RazorInput:input(mockGamepad(Enum.KeyCode.ButtonL2, Enum.UserInputState.Begin, Vector3.new(0, 0, 1)) :: any)
	RazorInput:input(mockGamepad(Enum.KeyCode.ButtonL2, Enum.UserInputState.End) :: any)
	assert(#fireLog == 2, "The left trigger should fire under the left-handed layout")
	RazorInput:removeLayout("LeftHanded")

	RazorInput:unbind("VRFire")
	RazorInput:unbind("VRMove")
	print("✅ VR controller keys passed")

	-- Poses: relative to the camera, position scaled by HeadScale.
	local camera = workspace.CurrentCamera
	local savedCFrame, savedScale = camera.CFrame, camera.HeadScale
	camera.CFrame = CFrame.new(10, 5, 0)
	camera.HeadScale = 2

	local hand = VR.hand("Right")
	assert(RazorInput.Touch.isControl(hand), "A VR hand should be bindable like a control")

	local moves: { { any } } = {}
	hand.moved:connect(function(world: CFrame, localCFrame: CFrame, tracked: boolean)
		table.insert(moves, { world, localCFrame, tracked } :: { any })
	end)

	VR._setPose("RightHand", CFrame.new(1, 0, -2))
	VR._step()
	assert(#moves == 1 and moves[1][3] == true, "A tracked hand should report")
	assert(near(moves[1][1].Position, Vector3.new(12, 5, -4)), "World pose should apply HeadScale and the camera")
	assert(near(moves[1][2].Position, Vector3.new(1, 0, -2)), "Local pose should be what VRService reports")
	assert(hand.tracked and near(hand.cframe.Position, Vector3.new(12, 5, -4)), "The hand should keep its latest pose")

	local world, tracked = VR.pose("RightHand")
	assert(tracked and near(world.Position, Vector3.new(12, 5, -4)), "VR.pose should match the hand source")

	VR._step()
	assert(#moves == 1, "An unchanged pose should not fire again")

	-- The pointer follows where the controller faces.
	VR._setPose("RightHand", CFrame.new(1, 0, -2) * CFrame.Angles(0, math.rad(90), 0))
	VR._step()
	local ray = VR.pointer("Right", 10)
	assert(ray, "A tracked hand should give a pointer")
	assert(near(ray.Origin, Vector3.new(12, 5, -4)), "The pointer should start at the hand")
	assert(near(ray.Direction, Vector3.new(-10, 0, 0)), "The pointer should follow the hand's facing and length")

	-- Bound to an axis: action(tracked, worldPosition).
	local bound: { { any } } = {}
	RazorInput:bindAxis("VRAim", function(active: boolean, value: Vector3)
		table.insert(bound, { active, value } :: { any })
	end, hand)
	VR._setPose("RightHand", CFrame.new(0, 1, 0))
	VR._step()
	assert(#bound == 1 and bound[1][1] == true, "A bound hand should call the action while tracked")
	assert(near(bound[1][2], Vector3.new(10, 7, 0)), "A bound hand should pass its world position")

	-- Losing tracking fires once with tracked = false.
	VR._setPose("RightHand", nil)
	VR._step()
	local last = moves[#moves]
	assert(last[3] == false and not hand.tracked, "Losing tracking should report tracked = false")
	assert(bound[#bound][1] == false, "Losing tracking should deactivate the bind")
	assert(VR.pointer("Right") == nil, "An untracked hand should have no pointer")

	-- Leaving VR does too.
	VR._setPose("RightHand", CFrame.new(0, 1, 0))
	VR._step()
	assert(hand.tracked, "The hand should be tracked again")
	VR._setEnabled(false)
	VR._step()
	assert(not hand.tracked and moves[#moves][3] == false, "Leaving VR should report tracked = false")
	VR._setEnabled(true)

	-- Disabled sources stop reporting.
	VR._step()
	hand:setEnabled(false)
	assert(not hand.tracked, "Disabling should report tracked = false")
	local count = #moves
	VR._setPose("RightHand", CFrame.new(0, 2, 0))
	VR._step()
	assert(#moves == count, "A disabled hand should not report")
	hand:setEnabled(true)
	VR._step()
	assert(#moves == count + 1 and hand.tracked, "Re-enabling should resume reporting")

	RazorInput:unbind("VRAim")
	local boundCount = #bound
	VR._setPose("RightHand", CFrame.new(0, 3, 0))
	VR._step()
	assert(#bound == boundCount, "unbind should detach the hand")

	-- The head.
	local head = VR.head()
	VR._setPose("Head", CFrame.new(0, 1.5, 0))
	VR._step()
	assert(head.tracked and near(head.cframe.Position, Vector3.new(10, 8, 0)), "The head should report its world pose")

	hand:destroy()
	head:destroy()
	assert(hand.destroyed and head.destroyed, "destroy should mark the sources destroyed")
	print("✅ VR poses passed")

	-- Haptics: safe to call without a headset, and hands are checked.
	VR.pulse("Right", 0.5, 0.05)
	VR.pulse("Left")
	VR.stopHaptics("Left")
	VR.stopHaptics()
	assert(not pcall(VR.pulse, "Middle" :: any), "pulse should reject an unknown hand")
	assert(not pcall(VR.hand, "Middle" :: any), "hand should reject an unknown hand")
	print("✅ VR haptics passed")

	camera.CFrame = savedCFrame
	camera.HeadScale = savedScale
	VR._setPose("RightHand", nil)
	VR._setPose("Head", nil)
	VR._setEnabled(nil)
end

local function runHapticsTests()
	local Haptics = RazorInput.Haptics
	Haptics.setEnabled(true)
	assert(Haptics.isEnabled(), "Haptics should start enabled")

	-- Pulses play a flat custom waveform on the whole device by default.
	Haptics.pulse(0.5, 0.2)
	local folder = workspace:FindFirstChild("RazorHaptics")
	assert(folder, "Haptic effects should live in a RazorHaptics folder")

	local both = folder:FindFirstChild("PulseBoth") :: HapticEffect
	assert(both and both.Type == Enum.HapticEffectType.Custom, "pulse should play a custom effect")
	assert(near(both.Position, Vector3.zero) and near(both.Radius, 3), "Both should cover the whole device")

	local keys = both:GetWaveformKeys()
	assert(near(keys[1].Value, 0.5) and near(keys[2].Value, 0.5), "pulse should hold its strength")
	assert(near(keys[2].Time, 200), "pulse duration should be in milliseconds")
	assert(near(keys[#keys].Value, 0), "pulse should end at zero")

	-- Strength is clamped, and a newer pulse reuses the same effect.
	local count = #folder:GetChildren()
	Haptics.pulse(5)
	keys = both:GetWaveformKeys()
	assert(near(keys[1].Value, 1), "pulse strength should clamp to 1")
	assert(near(keys[2].Time, 100), "pulse should default to 0.1 seconds")
	assert(
		folder:FindFirstChild("PulseBoth") == both and #folder:GetChildren() == count,
		"pulse should reuse its effect"
	)

	-- Sides aim at one side of the device.
	Haptics.pulse(1, 0.1, "Left")
	Haptics.pulse(1, 0.1, "Right")
	local left = folder:FindFirstChild("PulseLeft") :: HapticEffect
	local right = folder:FindFirstChild("PulseRight") :: HapticEffect
	assert(left and left.Position.X < 0 and left.Radius < 3, "Left should aim at the left side")
	assert(right and right.Position.X > 0 and right.Radius < 3, "Right should aim at the right side")
	assert(not pcall(Haptics.pulse, 1, 0.1, "Middle" :: any), "pulse should reject an unknown side")

	-- Waveforms replace the pulse on their side, with values clamped.
	Haptics.waveform({
		FloatCurveKey.new(0, 0.2, Enum.KeyInterpolationMode.Linear),
		FloatCurveKey.new(300, 1.5, Enum.KeyInterpolationMode.Linear),
	}, "Right")
	keys = right:GetWaveformKeys()
	assert(#keys == 2 and near(keys[1].Value, 0.2) and near(keys[2].Value, 1), "waveform should play its keys, clamped")
	assert(near(keys[2].Time, 300), "waveform times should be kept")
	assert(not pcall(Haptics.waveform, {}), "waveform should reject an empty curve")

	-- Presets get one effect each per side.
	Haptics.play("UIClick")
	local click = folder:FindFirstChild("UIClickBoth") :: HapticEffect
	assert(click and click.Type == Enum.HapticEffectType.UIClick, "play should use the preset's effect type")
	Haptics.play("GameplayExplosion", "Left")
	local explosion = folder:FindFirstChild("GameplayExplosionLeft") :: HapticEffect
	assert(explosion and explosion.Position.X < 0, "Presets should aim at their side")
	count = #folder:GetChildren()
	Haptics.play("UIClick")
	assert(#folder:GetChildren() == count, "Replaying a preset should reuse its effect")
	assert(not pcall(Haptics.play, "Rumble" :: any), "play should reject an unknown preset")

	-- VR.pulse is a shortcut aimed at one hand.
	RazorInput.VR.pulse("Left", 0.4, 0.05)
	keys = left:GetWaveformKeys()
	assert(near(keys[1].Value, 0.4) and near(keys[2].Time, 50), "VR.pulse should pulse that hand's side")
	assert(not pcall(RazorInput.VR.pulse, "Both" :: any), "VR.pulse should only take a hand")

	-- Turned off, calls do nothing.
	Haptics.pulse(0.3)
	Haptics.setEnabled(false)
	assert(not Haptics.isEnabled(), "setEnabled(false) should turn haptics off")
	Haptics.pulse(0.7)
	Haptics.play("UINotification")
	keys = both:GetWaveformKeys()
	assert(near(keys[1].Value, 0.3), "A pulse while off should not play")
	assert(folder:FindFirstChild("UINotificationBoth") == nil, "A preset while off should not play")
	Haptics.setEnabled(true)

	Haptics.stop("Left")
	Haptics.stop()
	assert(not pcall(Haptics.stop, "Middle" :: any), "stop should reject an unknown side")
	print("✅ Haptics passed")
end

function mod:start()
	print("Starting RazorInput tests...")

	local success, err = pcall(function()
		runKeyboardTests()
		runTouchTests()
		runLayoutTests()
		runMouseTests()
		runMouseInputTests()
		runDeviceTests()
		runVRTests()
		runHapticsTests()
	end)

	if not success then
		warn("❌ Tests failed: " .. tostring(err))
		return
	end

	print("---------------------------------")
	print("All tests passed successfully!")
end
