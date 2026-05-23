if Config.Framework ~= 2 then return end

local QBCore = nil

Citizen.CreateThread(function()
    local sharedObject = GetSharedObjectSafe()
    QBCore = Citizen.Await(sharedObject)
end)

function GetCharacterName(source)
    local Player = QBCore.Functions.GetPlayer(source)
    if Player then
        local info = Player.PlayerData.charinfo
        return info.firstname .. " " .. info.lastname
    end
    return GetPlayerName(source)
end

function GetPlayerMoney(source)
    local Player = QBCore.Functions.GetPlayer(source)
    return Player and Player.PlayerData.money["cash"] or 0
end

function RemovePlayerMoney(source, amount)
    local Player = QBCore.Functions.GetPlayer(source)
    if Player then Player.Functions.RemoveMoney("cash", amount) end
end

function AddPlayerMoney(source, amount)
    local Player = QBCore.Functions.GetPlayer(source)
    if Player then Player.Functions.AddMoney("cash", amount) end
end

function ShowNotification(source, message)
    TriggerClientEvent("QBCore:Notify", source, message, "inform")
end

function HasGolfClub(source)
    local Player = QBCore.Functions.GetPlayer(source)
    if not Player then return false end
    local item = Player.Functions.GetItemByName(Config.GolfClubItem)
    return item ~= nil
end

function RemoveGolfClub(source)
    local Player = QBCore.Functions.GetPlayer(source)
    if Player then Player.Functions.RemoveItem(Config.GolfClubItem, 1) end
end

function AddToSociety(amount)
    if not Config.SocietyEnabled then return end
    if Config.SocietySystem == 4 then
        exports["qb-banking"]:AddMoney(Config.SocietyName, amount)
    end
end

function RemoveFromSociety(amount)
    if not Config.SocietyEnabled then return end
    if Config.SocietySystem == 4 then
        exports["qb-banking"]:RemoveMoney(Config.SocietyName, amount)
    end
end
