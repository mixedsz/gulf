-- Server-side validation for ball positions and shots.

---@param source Source
---@param locationName string
---@param holeIndex integer
---@param coords vector3
---@return boolean
function ValidateBallPosition(source, locationName, holeIndex, coords)
    if not coords then return false end

    local locationConfig = LocationsConfig[locationName]
    if not locationConfig then return false end

    -- Allow during initial tee shot (holeIndex == 0 uses main bounds)
    local inBounds = IsCoordsInBounds(holeIndex, coords, locationConfig)
    if not inBounds then
        print(string.format("[Golf] Player %s ball position failed validation at hole %s (%s, %s, %s)",
            source, holeIndex, coords.x, coords.y, coords.z))
    end
    return inBounds
end

---@param source Source
---@param locationData LocationSpecificData
---@return boolean
function ValidateIsInLobby(source, locationData)
    return GetLobbySrcPlayerIsIn(source, locationData) ~= nil
end

---@param source Source
---@param lobbyData GameData
---@return boolean
function ValidateIsActivePlayer(source, lobbyData)
    if lobbyData.activePlayerIndex == 0 then return false end
    local activeSrc = lobbyData.startPlayerOrders[lobbyData.activePlayerIndex]
    return activeSrc == source
end
