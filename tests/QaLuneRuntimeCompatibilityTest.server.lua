--!strict
-- AFTERLIFE QA-only contract tests for the vendored Lune fake runtime.
-- The same script must pass in Lune CI and Roblox Studio Play/Run.

local function expect(actual: any, expected: any, label: string)
	if actual ~= expected then
		error(string.format("%s: expected %s, got %s", label, tostring(expected), tostring(actual)))
	end
end

local event = Instance.new("BindableEvent")
local received: any = nil
local eventConnection = event.Event:Connect(function(value)
	received = value
end)
event:Fire("AFTERLIFE_BINDABLE_EVENT")
expect(received, "AFTERLIFE_BINDABLE_EVENT", "BindableEvent Event/Fire contract")
eventConnection:Disconnect()
event:Destroy()

local stringValue = Instance.new("StringValue")
local changedValue: any = nil
local valueConnection = stringValue.Changed:Connect(function(value)
	changedValue = value
end)
stringValue.Value = "AFTERLIFE_VALUE_BASE"
expect(changedValue, "AFTERLIFE_VALUE_BASE", "StringValue Changed contract")
valueConnection:Disconnect()
stringValue:Destroy()

local humanoid = Instance.new("Humanoid")
expect(humanoid.Health > 0, true, "Humanoid health default")

local part = Instance.new("Part")
local emitter = Instance.new("ParticleEmitter")
emitter.Enabled = false
emitter.Parent = part
emitter:Emit(1)
expect(emitter.Enabled, false, "ParticleEmitter Enabled property")

local sound = Instance.new("Sound")
sound:Play()
sound:Stop()
local light = Instance.new("PointLight")
light.Enabled = false
expect(light.Enabled, false, "PointLight Enabled property")

local spawned = false
task.spawn(function()
	task.wait()
	spawned = true
end)
task.wait()
task.wait()
expect(spawned, true, "managed top-level task.wait/task.spawn scheduling")

part:Destroy()
humanoid:Destroy()
sound:Destroy()
light:Destroy()
print("QaLuneRuntimeCompatibilityTest: fake class and managed scheduler contracts passed")
