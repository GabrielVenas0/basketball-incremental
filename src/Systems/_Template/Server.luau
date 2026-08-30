--!strict
local ServerScriptService = game:GetService("ServerScriptService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local DataStoreManager = require(ServerScriptService.Services.DataStoreManager) 
local RemoteManager = require(ReplicatedStorage:WaitForChild("Remotes"):WaitForChild("RemoteManager"))

local Local = {}
local Public = {}

function Public.Init()

end

return Public