function HasMembership(source, cb)
    if not Config.MembershipEnabled then
        cb(true)
        return
    end
    local identifier = GetPlayerIdentifier(source, 0)
    if not identifier then cb(false) return end
    DB_GetMembership(identifier, cb)
end

function PurchaseMembership(source)
    local identifier = GetPlayerIdentifier(source, 0)
    if not identifier then return end
    DB_CreateMembership(identifier, Config.MembershipLength)
end
