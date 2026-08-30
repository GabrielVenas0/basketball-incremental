local Players = game:GetService("Players")
local LocalPlayer = Players.LocalPlayer
local StarterPlayerScripts = LocalPlayer:WaitForChild("PlayerScripts")
local ControllersFolder = StarterPlayerScripts:WaitForChild("Controllers")

if not game:IsLoaded() then
    game.Loaded:Wait()
end

local LoadedControllers = {}

for _, moduleScript in ipairs(ControllersFolder:GetChildren()) do
    if moduleScript:IsA("ModuleScript") then
        local success, controller = pcall(require, moduleScript)
        if success then
            LoadedControllers[moduleScript.Name] = controller
        else
            warn("Falha ao carregar Controller: " .. moduleScript.Name .. " | Erro: " .. tostring(controller))
        end
    end
end

for name, controller in pairs(LoadedControllers) do
    if type(controller) == "table" and type(controller.Init) == "function" then
        local success, err = pcall(function()
            controller:Init()
        end)
        if not success then warn("Erro no Init do Controller " .. name .. ": " .. tostring(err)) end
    end
end

for name, controller in pairs(LoadedControllers) do
    if type(controller) == "table" and type(controller.Start) == "function" then
        task.spawn(function()
            local success, err = pcall(function()
                controller:Start()
            end)
            if not success then warn("Erro no Start do Controller " .. name .. ": " .. tostring(err)) end
        end)
    end
end
