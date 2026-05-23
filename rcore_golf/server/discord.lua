local DiscordWebhook = "" -- Set your Discord webhook URL here

local function SendWebhook(title, description, color)
    if not DiscordWebhook or DiscordWebhook == "" then return end

    local embed = {
        {
            title       = title,
            description = description,
            color       = color or 3447003,
            footer      = { text = os.date("%Y-%m-%d %H:%M:%S") },
        }
    }

    PerformHttpRequest(DiscordWebhook, function() end, "POST",
        json.encode({ username = "RCore Golf", embeds = embed }),
        { ["Content-Type"] = "application/json" }
    )
end

function DiscordLogGameStart(locationName, playerNames)
    SendWebhook(
        "Golf Game Started",
        string.format("**Location:** %s\n**Players:** %s", locationName, table.concat(playerNames, ", ")),
        3066993
    )
end

function DiscordLogGameEnd(locationName, winnerNames)
    SendWebhook(
        "Golf Game Ended",
        string.format("**Location:** %s\n**Winners:** %s", locationName, table.concat(winnerNames, ", ")),
        15844367
    )
end

function DiscordLogMembership(playerName)
    SendWebhook(
        "Membership Purchased",
        string.format("**Player:** %s purchased a golf club membership.", playerName),
        3447003
    )
end
