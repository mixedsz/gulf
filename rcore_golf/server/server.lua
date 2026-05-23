---@class LocationSpecificData
---@field name string
---@field gameData table<number, GameData>
---@field uiSubscribedPlayers table<number, boolean>
---@field courseSubscribedPlayers table<number, boolean>
---@field ballsData table<number, table>

---@class GameData
---@field leaderSrc number
---@field hasStarted boolean
---@field locationName string
---@field players table<number, any>
---@field activeHoleIndex integer
---@field holeOrder integer[]
---@field startPlayerOrders number[]
---@field activePlayerIndex integer
---@field wagerValue number
---@field windSpeed number
---@field holesToPlay integer
---@field bucketId integer?
---@field selectedMinigame string?
---@field minigameHoleIndex integer?
---@field minigameRadiusIndex integer?
---@field networkEndTime integer?
---@field isAdvancingHole boolean?

---@type table<string, LocationSpecificData>
local allLocationData = {}

for locationName, _ in pairs(LocationsConfig) do
    allLocationData[locationName] = {
        name = locationName,
        gameData = {},
        uiSubscribedPlayers = {},
        courseSubscribedPlayers = {},
        ballsData = {},
    }
end

---@param locationName string
---@return LocationSpecificData?
local function GetLocationData(locationName)
    return allLocationData[locationName]
end

-- ─────────────────────────────────────────────────────────────────────────────
-- Bucket helpers
-- ─────────────────────────────────────────────────────────────────────────────

local nextBucketId = 10

local function AllocateBucket()
    local id = nextBucketId
    nextBucketId = nextBucketId + 1
    return id
end

local function AssignLobbyBucket(lobbyData)
    if not Config.UseBuckets then return end
    local bucket = AllocateBucket()
    lobbyData.bucketId = bucket
    for playerSrc in pairs(lobbyData.players) do
        SetPlayerRoutingBucket(playerSrc, bucket)
    end
end

local function ReleaseLobbyBucket(lobbyData)
    if not Config.UseBuckets or not lobbyData.bucketId then return end
    for playerSrc in pairs(lobbyData.players) do
        SetPlayerRoutingBucket(playerSrc, 0)
    end
    lobbyData.bucketId = nil
end

-- ─────────────────────────────────────────────────────────────────────────────
-- Internal helpers
-- ─────────────────────────────────────────────────────────────────────────────

---@param locationData LocationSpecificData
---@param source number
local function RemovePlayerBallData(locationData, source)
    locationData.ballsData[source] = nil
    SendEventToCourseSubscribers("rcore_golf:removeBallForPlayer", nil, locationData, source)
end

---@param lobbyData GameData
---@param locationData LocationSpecificData
local function DisbandLobby(lobbyData, locationData)
    ReleaseLobbyBucket(lobbyData)
    SendEventToLobby(lobbyData, "rcore_golf:sendLobbyData", nil)
    for playerSrc in pairs(lobbyData.players) do
        RemovePlayerBallData(locationData, playerSrc)
    end
    locationData.gameData[lobbyData.leaderSrc] = nil
    SendGameDataToSubscribed(locationData)
end

---@param source number
---@param lobbyData GameData
---@param locationData LocationSpecificData
local function RemovePlayerFromLobby(source, lobbyData, locationData)
    RemovePlayerBallData(locationData, source)
    lobbyData.players[source] = nil

    -- Remove from ordered list
    for i = #lobbyData.startPlayerOrders, 1, -1 do
        if lobbyData.startPlayerOrders[i] == source then
            table.remove(lobbyData.startPlayerOrders, i)
            break
        end
    end

    TriggerClientEvent("rcore_golf:sendLobbyData", source, nil)

    if table.count(lobbyData.players) == 0 then
        locationData.gameData[lobbyData.leaderSrc] = nil
        SendGameDataToSubscribed(locationData)
        return
    end

    -- Transfer leadership if leader left
    if source == lobbyData.leaderSrc then
        local newLeader = next(lobbyData.players)
        if newLeader then
            locationData.gameData[newLeader] = lobbyData
            locationData.gameData[lobbyData.leaderSrc] = nil
            lobbyData.leaderSrc = newLeader
            SendNotificationToLobby(lobbyData, Texts.playerLeftLobby:format(GetCharacterName(source) or "Unknown"))
        end
    else
        SendNotificationToLobby(lobbyData, Texts.playerLeftLobby:format(GetCharacterName(source) or "Unknown"))
    end

    SendEventToLobby(lobbyData, "rcore_golf:sendLobbyData", lobbyData)
    SendGameDataToSubscribed(locationData)
end

---@param lobbyData GameData
---@param locationData LocationSpecificData
local function BuildHoleOrder(lobbyData, locationData)
    local locationConfig = LocationsConfig[locationData.name]
    local totalHoles = #locationConfig.HolesConfig
    local holesToPlay = math.min(lobbyData.holesToPlay or totalHoles, totalHoles)

    local holeOrder = {}
    for i = 1, totalHoles do holeOrder[i] = i end
    RandomSortTable(holeOrder)
    -- Trim to holesToPlay
    while #holeOrder > holesToPlay do
        table.remove(holeOrder)
    end
    table.sort(holeOrder) -- play in ascending order
    lobbyData.holeOrder = holeOrder
end

---@param lobbyData GameData
---@param locationData LocationSpecificData
local function InitialisePlayerHoles(lobbyData)
    for _, holeIndex in pairs(lobbyData.holeOrder) do
        for _, playerData in pairs(lobbyData.players) do
            if not playerData.holes then playerData.holes = {} end
            playerData.holes[holeIndex] = { numShots = 0, hasFinished = false }
        end
    end
end

---@param lobbyData GameData
---@param locationData LocationSpecificData
local function AdvanceToNextHole(lobbyData, locationData)
    -- Find index of current hole in holeOrder
    local currentOrderIdx = nil
    for i, h in ipairs(lobbyData.holeOrder) do
        if h == lobbyData.activeHoleIndex then
            currentOrderIdx = i
            break
        end
    end

    if not currentOrderIdx or currentOrderIdx >= #lobbyData.holeOrder then
        -- ── Game over ─────────────────────────────────────────────────────
        local winners = GetGameWinner(lobbyData)
        local winnerNames = {}
        for _, src in ipairs(winners) do
            table.insert(winnerNames, GetCharacterName(src) or "Unknown")
        end
        local winnerString = FormulateWinnerString(winners)
        local winAmount = (Config.WagersEnabled and lobbyData.wagerValue) or 0

        if winAmount > 0 then
            local totalPot = winAmount * table.count(lobbyData.players)
            local perWinner = math.floor(totalPot / #winners)
            for _, src in ipairs(winners) do
                AddPlayerMoney(src, perWinner)
            end
        end

        if Config.SocietyEnabled then
            AddToSociety(Config.RentalPrice * table.count(lobbyData.players))
        end

        DiscordLogGameEnd(locationData.name, winnerNames)
        SendEventToLobby(lobbyData, "rcore_golf:returnToClubhouse", winners, winnerString, winAmount, locationData.name)

        ReleaseLobbyBucket(lobbyData)
        for playerSrc in pairs(lobbyData.players) do
            TriggerClientEvent("rcore_golf:sendLobbyData", playerSrc, nil)
            RemovePlayerBallData(locationData, playerSrc)
        end
        locationData.gameData[lobbyData.leaderSrc] = nil
        SendGameDataToSubscribed(locationData)
        return
    end

    local nextHoleIndex = lobbyData.holeOrder[currentOrderIdx + 1]

    -- Check if another active lobby is already on that hole
    local holeOccupied = false
    for _, otherLobby in pairs(locationData.gameData) do
        if otherLobby ~= lobbyData and otherLobby.activeHoleIndex == nextHoleIndex then
            holeOccupied = true
            break
        end
    end

    local function DoSetupNextHole()
        lobbyData.activeHoleIndex = nextHoleIndex
        lobbyData.windSpeed = math.random(0, 15) + math.random()

        -- Reset player hole data and remove balls
        for playerSrc, playerData in pairs(lobbyData.players) do
            playerData.holes[nextHoleIndex] = { numShots = 0, hasFinished = false }
            RemovePlayerBallData(locationData, playerSrc)
        end

        -- New random player order for next hole
        RandomSortTable(lobbyData.startPlayerOrders)
        lobbyData.activePlayerIndex = 1

        SendEventToLobby(lobbyData, "rcore_golf:sendLobbyData", lobbyData)
        SendEventToLobby(lobbyData, "rcore_golf:holeHasChanged", locationData.name)
    end

    if holeOccupied then
        SendEventToLobby(lobbyData, "rcore_golf:waitForHole")
        Citizen.CreateThread(function()
            while true do
                Citizen.Wait(5000)
                local stillOccupied = false
                for _, otherLobby in pairs(locationData.gameData) do
                    if otherLobby ~= lobbyData and otherLobby.activeHoleIndex == nextHoleIndex then
                        stillOccupied = true
                        break
                    end
                end
                if not stillOccupied then break end
            end
            DoSetupNextHole()
        end)
    else
        DoSetupNextHole()
    end
end

---@param lobbyData GameData
---@param locationData LocationSpecificData
local function CheckHoleComplete(lobbyData, locationData)
    for _, playerData in pairs(lobbyData.players) do
        local holeInfo = playerData.holes[lobbyData.activeHoleIndex]
        if holeInfo and not holeInfo.hasFinished then
            return false
        end
    end
    return true
end

-- ─────────────────────────────────────────────────────────────────────────────
-- Minigame helpers
-- ─────────────────────────────────────────────────────────────────────────────

---@param lobbyData GameData
local function CheckMinigameComplete(lobbyData)
    for _, playerData in pairs(lobbyData.players) do
        if not playerData.minigame.finished then
            return false
        end
    end
    return true
end

local function EndMinigame(lobbyData, locationData)
    local winners = {}
    if lobbyData.selectedMinigame == "score" then
        local highScore = -1
        for playerSrc, playerData in pairs(lobbyData.players) do
            local _, score = GetPlayerMinigameScoreCount(playerData)
            if score > highScore then
                highScore = score
                winners = { playerSrc }
            elseif score == highScore then
                table.insert(winners, playerSrc)
            end
        end
    elseif lobbyData.selectedMinigame == "pressure" then
        local highSegments = -1
        for playerSrc, playerData in pairs(lobbyData.players) do
            local _, segs = GetPlayerMinigamePressureResult(playerData, lobbyData)
            if segs > highSegments then
                highSegments = segs
                winners = { playerSrc }
            elseif segs == highSegments then
                table.insert(winners, playerSrc)
            end
        end
    else
        for playerSrc in pairs(lobbyData.players) do
            table.insert(winners, playerSrc)
        end
    end

    local winAmount = (Config.MinigameWagersEnabled and lobbyData.wagerValue) or 0
    if winAmount > 0 then
        local totalPot = winAmount * table.count(lobbyData.players)
        local perWinner = math.floor(totalPot / #winners)
        for _, src in ipairs(winners) do
            AddPlayerMoney(src, perWinner)
        end
    end

    local winnerString = FormulateWinnerString(winners)

    SendEventToLobby(lobbyData, "rcore_golf:returnToClubhouse", winners, winnerString, winAmount, locationData.name)
    ReleaseLobbyBucket(lobbyData)
    for playerSrc in pairs(lobbyData.players) do
        TriggerClientEvent("rcore_golf:sendLobbyData", playerSrc, nil)
        RemovePlayerBallData(locationData, playerSrc)
    end
    locationData.gameData[lobbyData.leaderSrc] = nil
    SendGameDataToSubscribed(locationData)
end

-- ─────────────────────────────────────────────────────────────────────────────
-- Player drop handler
-- ─────────────────────────────────────────────────────────────────────────────

AddEventHandler("playerDropped", function()
    local source = source
    for _, locationData in pairs(allLocationData) do
        locationData.uiSubscribedPlayers[source] = nil
        locationData.courseSubscribedPlayers[source] = nil

        local lobbySrc = GetLobbySrcPlayerIsIn(source, locationData)
        if lobbySrc then
            local lobbyData = locationData.gameData[lobbySrc]
            if lobbyData then
                if source == lobbySrc and table.count(lobbyData.players) == 1 then
                    DisbandLobby(lobbyData, locationData)
                else
                    RemovePlayerFromLobby(source, lobbyData, locationData)
                end
            end
        end
    end
end)

-- ─────────────────────────────────────────────────────────────────────────────
-- Course / UI subscription
-- ─────────────────────────────────────────────────────────────────────────────

RegisterNetEvent("rcore_golf:setSubscribedToCourse", function(locationName, subscribed)
    local source = source
    local locationData = GetLocationData(locationName)
    if not locationData then return end

    if subscribed then
        locationData.courseSubscribedPlayers[source] = true
        if next(locationData.ballsData) then
            TriggerClientEvent("rcore_golf:sendFullBalls", source, locationData.ballsData)
        end
    else
        locationData.courseSubscribedPlayers[source] = nil
    end
end)

RegisterNetEvent("rcore_golf:setSubscribedToUI", function(locationName, subscribed)
    local source = source
    local locationData = GetLocationData(locationName)
    if not locationData then return end

    if subscribed then
        locationData.uiSubscribedPlayers[source] = true
        TriggerClientEvent("rcore_golf:sendPendingLobbyData", source, GetPendingLobbyData(locationData))
    else
        locationData.uiSubscribedPlayers[source] = nil
    end
end)

-- ─────────────────────────────────────────────────────────────────────────────
-- Lobby management
-- ─────────────────────────────────────────────────────────────────────────────

RegisterNetEvent("rcore_golf:joinLobby", function(locationName, hasCaddy, wagerValue, rentingClub, holesToPlay, selectedMinigame)
    local source = source
    local locationData = GetLocationData(locationName)
    if not locationData then return end

    -- Ensure player is not already in any lobby
    for _, locData in pairs(allLocationData) do
        if GetLobbySrcPlayerIsIn(source, locData) then
            ShowNotification(source, Texts.alreadyInLobby)
            return
        end
    end

    -- Membership check
    if Config.MembershipEnabled and not selectedMinigame then
        HasMembership(source, function(hasMembership)
            if not hasMembership then
                ShowNotification(source, Texts.noMembership)
                return
            end
            ContinueJoinLobby(source, locationData, locationName, hasCaddy, wagerValue, rentingClub, holesToPlay, selectedMinigame)
        end)
        return
    end

    ContinueJoinLobby(source, locationData, locationName, hasCaddy, wagerValue, rentingClub, holesToPlay, selectedMinigame)
end)

function ContinueJoinLobby(source, locationData, locationName, hasCaddy, wagerValue, rentingClub, holesToPlay, selectedMinigame)
    -- Golf club check
    if Config.RequireGolfClub and not rentingClub then
        if not PlayerHasGolfClub(source) then
            ShowNotification(source, Texts.noGolfClub)
            return
        end
    end

    local wager = (Config.WagersEnabled and tonumber(wagerValue)) or 0

    -- Wager affordability check
    if wager > 0 and GetPlayerMoney(source) < wager then
        ShowNotification(source, Texts.notEnoughMoneyForWager)
        return
    end

    -- Caddy rental cost
    local caddyCost = (hasCaddy and Config.RentalPrice) or 0
    if caddyCost > 0 and GetPlayerMoney(source) < caddyCost then
        ShowNotification(source, Texts.notEnoughMoneyFor:format(Texts.rentingCaddy))
        return
    end

    -- Club rental cost
    local clubCost = (rentingClub and Config.ClubRentalPrice) or 0
    if clubCost > 0 and GetPlayerMoney(source) < clubCost then
        ShowNotification(source, Texts.notEnoughMoneyFor:format(Texts.rentingClub))
        return
    end

    local pendingLobby = GetPendingLobbyData(locationData)

    if pendingLobby then
        -- Join existing lobby
        if pendingLobby.players[source] then
            ShowNotification(source, Texts.alreadyInThisLobby)
            return
        end

        local playerCount = table.count(pendingLobby.players)
        local playerNum = playerCount + 1

        pendingLobby.players[source] = {
            name = GetCharacterName(source) or GetPlayerName(source),
            number = playerNum,
            joinOrder = playerNum,
            hasCaddy = hasCaddy,
            holes = {},
            minigame = { shotResults = {} },
        }
        table.insert(pendingLobby.startPlayerOrders, source)

        SendNotificationToLobby(pendingLobby, Texts.playerJoinedLobby:format(GetCharacterName(source) or "Unknown"))
        TriggerClientEvent("rcore_golf:sendLobbyData", source, pendingLobby)
        SendEventToLobby(pendingLobby, "rcore_golf:sendLobbyData", pendingLobby)
        SendGameDataToSubscribed(locationData)
    else
        -- Create new lobby
        ---@type GameData
        local lobbyData = {
            leaderSrc          = source,
            hasStarted         = false,
            locationName       = locationName,
            players            = {},
            activeHoleIndex    = 0,
            holeOrder          = {},
            startPlayerOrders  = { source },
            activePlayerIndex  = 0,
            wagerValue         = wager,
            windSpeed          = 0,
            holesToPlay        = holesToPlay or #LocationsConfig[locationName].HolesConfig,
            selectedMinigame   = selectedMinigame or nil,
            bucketId           = nil,
        }

        lobbyData.players[source] = {
            name      = GetCharacterName(source) or GetPlayerName(source),
            number    = 1,
            joinOrder = 1,
            hasCaddy  = hasCaddy,
            holes     = {},
            minigame  = { shotResults = {} },
        }

        locationData.gameData[source] = lobbyData

        ShowNotification(source, Texts.lobbyCreated)
        TriggerClientEvent("rcore_golf:sendLobbyData", source, lobbyData)
        SendGameDataToSubscribed(locationData)
    end
end

RegisterNetEvent("rcore_golf:leaveLobby", function(locationName)
    local source = source
    local locationData = GetLocationData(locationName)
    if not locationData then return end

    local lobbySrc = GetLobbySrcPlayerIsIn(source, locationData)
    if not lobbySrc then
        ShowNotification(source, Texts.notInLobby)
        return
    end

    local lobbyData = locationData.gameData[lobbySrc]
    if not lobbyData then return end

    if lobbyData.hasStarted and table.count(lobbyData.players) > 1 then
        RemovePlayerFromLobby(source, lobbyData, locationData)
    elseif table.count(lobbyData.players) <= 1 then
        DisbandLobby(lobbyData, locationData)
    else
        RemovePlayerFromLobby(source, lobbyData, locationData)
    end
end)

RegisterNetEvent("rcore_golf:disbandLobby", function(locationName)
    local source = source
    local locationData = GetLocationData(locationName)
    if not locationData then return end

    local lobbyData = locationData.gameData[source]
    if not lobbyData then
        ShowNotification(source, Texts.disbandLobbyNotLeader)
        return
    end

    SendNotificationToLobby(lobbyData, Texts.lobbyDisbanded)
    DisbandLobby(lobbyData, locationData)
end)

RegisterNetEvent("rcore_golf:kickPlayer", function(locationName, targetSrc)
    local source = source
    local locationData = GetLocationData(locationName)
    if not locationData then return end

    local lobbyData = locationData.gameData[source]
    if not lobbyData then
        ShowNotification(source, Texts.kickPlayerNotLeader)
        return
    end

    if targetSrc == source then
        ShowNotification(source, Texts.kickPlayerSelf)
        return
    end

    if not lobbyData.players[targetSrc] then return end

    ShowNotification(targetSrc, Texts.youAreKicked)
    SendNotificationToLobby(lobbyData, Texts.playerKicked:format(GetCharacterName(targetSrc) or "Unknown"))

    RemovePlayerFromLobby(targetSrc, lobbyData, locationData)
end)

RegisterNetEvent("rcore_golf:startGame", function(locationName)
    local source = source
    local locationData = GetLocationData(locationName)
    if not locationData then return end

    local lobbyData = locationData.gameData[source]
    if not lobbyData then
        ShowNotification(source, Texts.startLobbyNotLeader)
        return
    end

    if lobbyData.hasStarted then return end

    -- Check wager affordability for all players
    local wager = lobbyData.wagerValue or 0
    if wager > 0 and Config.WagersEnabled then
        local playersWhoCantAfford = {}
        for playerSrc in pairs(lobbyData.players) do
            if GetPlayerMoney(playerSrc) < wager then
                table.insert(playersWhoCantAfford, playerSrc)
            end
        end
        if #playersWhoCantAfford > 0 then
            local errMsg = FormulateCannotAffordString(playersWhoCantAfford)
            SendNotificationToLobby(lobbyData, errMsg)
            return
        end
        -- Collect wagers
        for playerSrc in pairs(lobbyData.players) do
            RemovePlayerMoney(playerSrc, wager)
        end
    end

    lobbyData.hasStarted = true
    lobbyData.windSpeed = math.random(0, 15) + math.random()

    -- Build hole order
    BuildHoleOrder(lobbyData, locationData)

    -- Randomise player order
    RandomSortTable(lobbyData.startPlayerOrders)
    lobbyData.activePlayerIndex = 1
    lobbyData.activeHoleIndex = lobbyData.holeOrder[1]

    -- Initialise hole data
    InitialisePlayerHoles(lobbyData)

    -- Minigame setup
    if lobbyData.selectedMinigame and lobbyData.selectedMinigame ~= "training" then
        local locationConfig = LocationsConfig[locationName]
        if locationConfig.MinigamesHoles then
            local numHoles = #locationConfig.MinigamesHoles
            lobbyData.minigameHoleIndex = math.random(1, numHoles)
            local holeData = locationConfig.MinigamesHoles[lobbyData.minigameHoleIndex]
            lobbyData.minigameRadiusIndex = math.random(1, #holeData.segments)

            -- Time limit
            if lobbyData.selectedMinigame == "score" then
                lobbyData.networkEndTime = GetNetworkTime() + Config.MinigameScore.maxTimeLimitMsec
            elseif lobbyData.selectedMinigame == "pressure" then
                lobbyData.networkEndTime = GetNetworkTime() + Config.MinigamePresure.maxTimeLimitMsec
            end

            -- End game when time runs out
            if lobbyData.networkEndTime then
                local capturedLobby = lobbyData
                local capturedLocationData = locationData
                SetTimeout(Config.MinigameScore.maxTimeLimitMsec, function()
                    if locationData.gameData[source] == capturedLobby then
                        SendNotificationToLobby(capturedLobby, Texts.lobbyDisbandedTimeElapsed)
                        EndMinigame(capturedLobby, capturedLocationData)
                    end
                end)
            end
        end
    end

    -- Assign routing bucket
    AssignLobbyBucket(lobbyData)

    -- Deduct caddy/club rental costs and spawn caddies
    local playerNums = {}
    for playerSrc, playerData in pairs(lobbyData.players) do
        playerNums[playerSrc] = playerData.number
    end

    local caddySpawnLocations = SplitCaddySpawnLocations(lobbyData, locationData)

    for playerSrc, playerData in pairs(lobbyData.players) do
        if playerData.hasCaddy then
            RemovePlayerMoney(playerSrc, Config.RentalPrice)
            local spawnLocs = caddySpawnLocations[playerSrc] or {}
            TriggerClientEvent("rcore_golf:spawnCaddy", playerSrc, playerData.number, spawnLocs)
        end
    end

    SendNotificationToLobby(lobbyData, Texts.lobbyStarted)
    SendEventToLobby(lobbyData, "rcore_golf:sendLobbyData", lobbyData)
    SendGameDataToSubscribed(locationData)

    local playerNamesList = {}
    for _, pd in pairs(lobbyData.players) do table.insert(playerNamesList, pd.name) end
    DiscordLogGameStart(locationName, playerNamesList)
end)

-- ─────────────────────────────────────────────────────────────────────────────
-- Membership
-- ─────────────────────────────────────────────────────────────────────────────

RegisterNetEvent("rcore_golf:purchaseMembership", function()
    local source = source
    HasMembership(source, function(hasMembership)
        if hasMembership then
            ShowNotification(source, Texts.membershipOngoing)
            return
        end

        if GetPlayerMoney(source) < Config.MembershipPrice then
            ShowNotification(source, Texts.notEnoughMoneyForMembership)
            return
        end

        RemovePlayerMoney(source, Config.MembershipPrice)
        PurchaseMembership(source)
        ShowNotification(source, Texts.membershipPurchased)
        DiscordLogMembership(GetCharacterName(source) or GetPlayerName(source))
    end)
end)

-- ─────────────────────────────────────────────────────────────────────────────
-- Gameplay — ball and shot tracking
-- ─────────────────────────────────────────────────────────────────────────────

RegisterNetEvent("rcore_golf:ballLanded", function(locationName, holeIndex, ballCoords)
    local source = source
    local locationData = GetLocationData(locationName)
    if not locationData then return end

    local lobbySrc = GetLobbySrcPlayerIsIn(source, locationData)
    if not lobbySrc then return end

    local lobbyData = locationData.gameData[lobbySrc]
    if not lobbyData or not lobbyData.hasStarted then return end

    local playerData = lobbyData.players[source]
    if not playerData then return end

    local holeInfo = playerData.holes[lobbyData.activeHoleIndex]
    if not holeInfo or holeInfo.hasFinished then return end

    -- Increment shots
    holeInfo.numShots = holeInfo.numShots + 1

    -- Store ball position
    local ballData = { playerData.number, ballCoords }
    locationData.ballsData[source] = ballData

    -- Notify course subscribers of the ball position
    SendEventToCourseSubscribers("rcore_golf:sendSingleBall", lobbyData.bucketId, locationData, source, ballData)

    -- Shot limit handling
    if holeInfo.numShots >= Config.ShotLimit then
        holeInfo.hasFinished = true
    end

    -- Determine next active player
    if not holeInfo.hasFinished then
        local nextIdx = GetNextSuitablePlayerIndex(lobbyData, locationData)
        lobbyData.activePlayerIndex = (nextIdx ~= -1) and nextIdx or lobbyData.activePlayerIndex
    else
        -- Check if all done
        if CheckHoleComplete(lobbyData, locationData) then
            if lobbyData.isAdvancingHole then return end
            lobbyData.isAdvancingHole = true
            SendEventToLobby(lobbyData, "rcore_golf:sendLobbyData", lobbyData)
            Citizen.CreateThread(function()
                Citizen.Wait(2000)
                lobbyData.isAdvancingHole = false
                AdvanceToNextHole(lobbyData, locationData)
            end)
            return
        end
        local nextIdx = GetNextSuitablePlayerIndex(lobbyData, locationData)
        lobbyData.activePlayerIndex = (nextIdx ~= -1) and nextIdx or lobbyData.activePlayerIndex
    end

    SendEventToLobby(lobbyData, "rcore_golf:sendLobbyData", lobbyData)
end)

RegisterNetEvent("rcore_golf:ballInHole", function(locationName)
    local source = source
    local locationData = GetLocationData(locationName)
    if not locationData then return end

    local lobbySrc = GetLobbySrcPlayerIsIn(source, locationData)
    if not lobbySrc then return end

    local lobbyData = locationData.gameData[lobbySrc]
    if not lobbyData or not lobbyData.hasStarted then return end

    local playerData = lobbyData.players[source]
    if not playerData then return end

    local holeInfo = playerData.holes[lobbyData.activeHoleIndex]
    if not holeInfo or holeInfo.hasFinished then return end

    holeInfo.numShots = holeInfo.numShots + 1
    holeInfo.hasFinished = true

    -- Remove ball from tracking
    RemovePlayerBallData(locationData, source)

    SendEventToLobby(lobbyData, "rcore_golf:sendLobbyData", lobbyData)

    if CheckHoleComplete(lobbyData, locationData) then
        if lobbyData.isAdvancingHole then return end
        lobbyData.isAdvancingHole = true
        Citizen.CreateThread(function()
            Citizen.Wait(3000)
            lobbyData.isAdvancingHole = false
            AdvanceToNextHole(lobbyData, locationData)
        end)
        return
    end

    local nextIdx = GetNextSuitablePlayerIndex(lobbyData, locationData)
    lobbyData.activePlayerIndex = (nextIdx ~= -1) and nextIdx or lobbyData.activePlayerIndex
    SendEventToLobby(lobbyData, "rcore_golf:sendLobbyData", lobbyData)
end)

RegisterNetEvent("rcore_golf:ballOutOfBounds", function(locationName, revertCoords)
    local source = source
    local locationData = GetLocationData(locationName)
    if not locationData then return end

    local lobbySrc = GetLobbySrcPlayerIsIn(source, locationData)
    if not lobbySrc then return end

    local lobbyData = locationData.gameData[lobbySrc]
    if not lobbyData or not lobbyData.hasStarted then return end

    local playerData = lobbyData.players[source]
    if not playerData then return end

    -- Update ball to revert position so others see it
    if revertCoords then
        local ballData = { playerData.number, revertCoords }
        locationData.ballsData[source] = ballData
        SendEventToCourseSubscribers("rcore_golf:sendSingleBall", lobbyData.bucketId, locationData, source, ballData)
    end

    SendEventToLobby(lobbyData, "rcore_golf:sendLobbyData", lobbyData)
end)

-- Minigame shot result
RegisterNetEvent("rcore_golf:minigameShotResult", function(locationName, result)
    local source = source
    local locationData = GetLocationData(locationName)
    if not locationData then return end

    local lobbySrc = GetLobbySrcPlayerIsIn(source, locationData)
    if not lobbySrc then return end

    local lobbyData = locationData.gameData[lobbySrc]
    if not lobbyData or not lobbyData.hasStarted then return end

    local playerData = lobbyData.players[source]
    if not playerData then return end

    table.insert(playerData.minigame.shotResults, result)

    if result.score then
        ShowNotification(source, Texts.minigameScoreIncreased:format(result.score))
    end

    -- Check if this player is done (handled client-side, but mark server-side too)
    local isFinished = false
    if lobbyData.selectedMinigame == "score" then
        local _, score = GetPlayerMinigameScoreCount(playerData)
        local numShots = #playerData.minigame.shotResults
        if score >= Config.MinigameScore.scoreToReach or numShots >= Config.MinigameScore.maxNumShots then
            isFinished = true
        end
    elseif lobbyData.selectedMinigame == "pressure" then
        local numShots, segs = GetPlayerMinigamePressureResult(playerData, lobbyData)
        local locationConfig = LocationsConfig[locationData.name]
        local holeData = locationConfig.MinigamesHoles[lobbyData.minigameHoleIndex]
        local totalSegs = holeData.segments[lobbyData.minigameRadiusIndex].numSegments
        if segs >= totalSegs or numShots >= Config.MinigamePresure.maxNumShots then
            isFinished = true
        end
    end

    if isFinished then
        playerData.minigame.finished = true
    end

    SendEventToLobby(lobbyData, "rcore_golf:sendLobbyData", lobbyData)

    if CheckMinigameComplete(lobbyData) then
        EndMinigame(lobbyData, locationData)
    end
end)

-- Relay replay packets to other players in the lobby
RegisterNetEvent("rcore_golf:relayReplayData", function(locationName, packets)
    local source = source
    local locationData = GetLocationData(locationName)
    if not locationData then return end

    local lobbySrc = GetLobbySrcPlayerIsIn(source, locationData)
    if not lobbySrc then return end

    local lobbyData = locationData.gameData[lobbySrc]
    if not lobbyData then return end

    for playerSrc in pairs(lobbyData.players) do
        if playerSrc ~= source then
            TriggerClientEvent("rcore_golf:receiveReplayData", playerSrc, source, packets)
        end
    end
end)

-- ─────────────────────────────────────────────────────────────────────────────
-- Golf club item
-- ─────────────────────────────────────────────────────────────────────────────

RegisterNetEvent("rcore_golf:removeClubForPlayer", function(locationName)
    local source = source
    if Config.RequireGolfClub then
        RemoveGolfClubFromPlayer(source)
    end
end)

-- ─────────────────────────────────────────────────────────────────────────────
-- Caddy
-- ─────────────────────────────────────────────────────────────────────────────

RegisterNetEvent("rcore_golf:setCaddyLocks", function(netId)
    local source = source
    local vehicle = NetworkGetEntityFromNetworkId(netId)
    if DoesEntityExist(vehicle) then
        SetVehicleDoorsLocked(vehicle, 2)
        SetEntityAsMissionEntity(vehicle, true, true)
    end
end)

RegisterNetEvent("rcore_golf:deleteCaddy", function(netId)
    local source = source
    local vehicle = NetworkGetEntityFromNetworkId(netId)
    if DoesEntityExist(vehicle) then
        DeleteEntity(vehicle)
    end
end)
