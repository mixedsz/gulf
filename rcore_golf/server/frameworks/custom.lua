-- Custom / standalone framework bridge
-- Implement these functions to integrate with your own framework.

function GetCharacterName(source)
    return GetPlayerName(source)
end

function GetPlayerMoney(source)
    return 999999
end

function RemovePlayerMoney(source, amount)
    -- Deduct money using your framework here
end

function AddPlayerMoney(source, amount)
    -- Add money using your framework here
end

function ShowNotification(source, message)
    TriggerClientEvent("rcore_golf:displayNotification", source, message)
end

function HasGolfClub(source)
    return true
end

function RemoveGolfClub(source)
    -- Remove golf club item using your framework here
end

function AddToSociety(amount)
    -- Add to society account using your framework here
end

function RemoveFromSociety(amount)
    -- Remove from society account using your framework here
end
