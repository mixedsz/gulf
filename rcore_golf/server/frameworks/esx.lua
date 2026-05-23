if Config.Framework ~= 1 then return end

local ESX = nil

Citizen.CreateThread(function()
    local sharedObject = GetSharedObjectSafe()
    ESX = Citizen.Await(sharedObject)
end)

function GetCharacterName(source)
    local xPlayer = ESX.GetPlayerFromId(source)
    return xPlayer and xPlayer.getName() or GetPlayerName(source)
end

function GetPlayerMoney(source)
    local xPlayer = ESX.GetPlayerFromId(source)
    return xPlayer and xPlayer.getMoney() or 0
end

function RemovePlayerMoney(source, amount)
    local xPlayer = ESX.GetPlayerFromId(source)
    if xPlayer then xPlayer.removeMoney(amount) end
end

function AddPlayerMoney(source, amount)
    local xPlayer = ESX.GetPlayerFromId(source)
    if xPlayer then xPlayer.addMoney(amount) end
end

function ShowNotification(source, message)
    local event = (Config.FrameworkTriggers.notify ~= "") and Config.FrameworkTriggers.notify or "esx:showNotification"
    TriggerClientEvent(event, source, message)
end

function HasGolfClub(source)
    local xPlayer = ESX.GetPlayerFromId(source)
    if not xPlayer then return false end
    local item = xPlayer.getInventoryItem(Config.GolfClubItem)
    return item ~= nil and item.count > 0
end

function RemoveGolfClub(source)
    local xPlayer = ESX.GetPlayerFromId(source)
    if xPlayer then xPlayer.removeInventoryItem(Config.GolfClubItem, 1) end
end

function AddToSociety(amount)
    if not Config.SocietyEnabled then return end
    if Config.SocietySystem == 1 then
        TriggerEvent("esx_addonaccount:getSharedAccount", Config.SocietyName, function(account)
            account.addMoney(amount)
        end)
    end
end

function RemoveFromSociety(amount)
    if not Config.SocietyEnabled then return end
    if Config.SocietySystem == 1 then
        TriggerEvent("esx_addonaccount:getSharedAccount", Config.SocietyName, function(account)
            account.removeMoney(amount)
        end)
    end
end
