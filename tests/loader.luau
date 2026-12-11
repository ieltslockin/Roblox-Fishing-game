-- Nạp các ModuleScript trong src/shared bằng Lune (không cần Roblox Studio):
-- giả lập `script.Parent.X` và `require(...)` theo đường dẫn file.

local fs = require("@lune/fs")
local luau = require("@lune/luau")
local roblox = require("@lune/roblox")

local Loader = {}

local SHARED = "src/shared/"
local cache = {}

local fakeEnvGlobals = {
	Color3 = roblox.Color3,
	Vector3 = roblox.Vector3,
	CFrame = roblox.CFrame,
	Enum = roblox.Enum,
	UDim2 = roblox.UDim2,
}

-- Proxy cho một đường dẫn trong src/shared: proxy.Lang.Common -> "Lang/Common"
local function pathProxy(path)
	return setmetatable({ __module = path }, {
		__index = function(_, key)
			return pathProxy(if path == "" then key else path .. "/" .. key)
		end,
	})
end

local function makeScript(name)
	local folder = string.match(name, "^(.*)/[^/]+$") or ""
	return { Name = string.match(name, "([^/]+)$"), Parent = pathProxy(folder) }
end

function Loader.shared(name)
	if cache[name] then
		return cache[name]
	end
	local path = SHARED .. name .. ".luau"
	local source = fs.readFile(path)
	local env = {
		script = makeScript(name),
		require = function(target)
			if type(target) == "table" and target.__module then
				return Loader.shared(target.__module)
			end
			error("Loader: không hỗ trợ require " .. tostring(target))
		end,
	}
	for key, value in fakeEnvGlobals do
		env[key] = value
	end
	local bytecode = luau.compile(source, { debugName = path })
	local chunk = luau.load(bytecode, { debugName = path, environment = env })
	local result = chunk()
	cache[name] = result
	return result
end

return Loader
