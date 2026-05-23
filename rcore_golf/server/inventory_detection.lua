function PlayerHasGolfClub(source)
    if not Config.RequireGolfClub then return true end

    if Config.EnableOxInventorySupport then
        local count = exports.ox_inventory:Search(source, "count", Config.GolfClubItem)
        return count and count > 0
    end

    if Config.EnableQSInventorySupport then
        local count = exports["qs-inventory"]:GetItemCount(source, Config.GolfClubItem)
        return count and count > 0
    end

    return HasGolfClub(source)
end

function RemoveGolfClubFromPlayer(source)
    if Config.EnableOxInventorySupport then
        exports.ox_inventory:RemoveItem(source, Config.GolfClubItem, 1)
    elseif Config.EnableQSInventorySupport then
        exports["qs-inventory"]:RemoveItem(source, Config.GolfClubItem, 1)
    else
        RemoveGolfClub(source)
    end
end
