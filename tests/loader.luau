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
				-- Nạp một module phía server (src/server/Services/<name>.luau) hoặc Net với `game` giả.
				--   fakes.Services = { ReplicatedStorage = ..., Players = ..., ... } trả về cho game:GetService
				--   fakes.Shared   = { Net = netGiả, ... } thay thế module shared khi require (mặc định dùng Loader.shared)
				--   fakes.Globals  = biến toàn cục thêm (task, warn, ...)
				function Loader.load(path, fakes)
					fakes = fakes or {}
					local sharedOverrides = fakes.Shared or {}
					local function resolveShared(module)
						local override = sharedOverrides[module]
						if override ~= nil then
							return override
						end
						return Loader.shared(module)
					end
					local services = fakes.Services or {}
					local fakeGame = {
						GetService = function(_, serviceName)
							local service = services[serviceName]
							if service then
								return service
							end
							if serviceName == "ReplicatedStorage" then
								return {
									WaitForChild = function(_, child)
										assert(child == "Shared", "ReplicatedStorage giả chỉ có Shared")
										return pathProxy("")
									end,
								}
							end
							return setmetatable({}, {
								__index = function(_, key)
									error(
										string.format(
											"dịch vụ giả %s chưa có %s",
											serviceName,
											tostring(key)
										),
										2
									)
								end,
							})
						end,
					}
					local name = string.match(path, "([^/]+)%.luau$")
					local env = {
						game = fakeGame,
						script = if string.find(path, "^" .. SHARED)
							then makeScript(string.sub(path, #SHARED + 1, -6))
							else {
								Name = name,
								Parent = {},
							},
						require = function(target)
							if type(target) == "table" and target.__module then
								return resolveShared(target.__module)
							end
							error("Loader: không hỗ trợ require " .. tostring(target))
						end,
					}
					for key, value in fakeEnvGlobals do
						env[key] = value
					end
					for key, value in fakes.Globals or {} do
						env[key] = value
					end
					local source = fs.readFile(path)
					local bytecode = luau.compile(source, { debugName = path })
					local chunk = luau.load(bytecode, { debugName = path, environment = env })
					return chunk()
				end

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

-- Nạp một module phía server (src/server/Services/<name>.luau) hoặc Net với `game` giả.
--   fakes.Services = { ReplicatedStorage = ..., Players = ..., ... } trả về cho game:GetService
--   fakes.Shared   = { Net = netGiả, ... } thay thế module shared khi require (mặc định dùng Loader.shared)
--   fakes.Globals  = biến toàn cục thêm (task, warn, ...)
function Loader.load(path, fakes)
	fakes = fakes or {}
	local sharedOverrides = fakes.Shared or {}
	local function resolveShared(module)
		local override = sharedOverrides[module]
		if override ~= nil then
			return override
		end
		return Loader.shared(module)
	end
	local services = fakes.Services or {}
	local fakeGame = {
		GetService = function(_, serviceName)
			local service = services[serviceName]
			if service then
				return service
			end
			if serviceName == "ReplicatedStorage" then
				return {
					WaitForChild = function(_, child)
						assert(child == "Shared", "ReplicatedStorage giả chỉ có Shared")
						return pathProxy("")
					end,
				}
			end
			return setmetatable({}, {
				__index = function(_, key)
					error(string.format("dịch vụ giả %s chưa có %s", serviceName, tostring(key)), 2)
				end,
			})
		end,
	}
	local name = string.match(path, "([^/]+)%.luau$")
	local env = {
		game = fakeGame,
		script = if string.find(path, "^" .. SHARED)
			then makeScript(string.sub(path, #SHARED + 1, -6))
			else {
				Name = name,
				Parent = {},
			},
		require = function(target)
			if type(target) == "table" and target.__module then
				return resolveShared(target.__module)
			end
			error("Loader: không hỗ trợ require " .. tostring(target))
		end,
	}
	for key, value in fakeEnvGlobals do
		env[key] = value
	end
	for key, value in fakes.Globals or {} do
		env[key] = value
	end
	local source = fs.readFile(path)
	local bytecode = luau.compile(source, { debugName = path })
	local chunk = luau.load(bytecode, { debugName = path, environment = env })
	return chunk()
end

return Loader
