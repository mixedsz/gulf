function DB_GetMembership(identifier, cb)
    MySQL.Async.fetchAll(
        "SELECT expires_at FROM golf_memberships WHERE identifier = @identifier AND expires_at > NOW() LIMIT 1",
        { ["@identifier"] = identifier },
        function(result)
            cb(result and #result > 0)
        end
    )
end

function DB_CreateMembership(identifier, durationSeconds)
    MySQL.Async.execute(
        [[INSERT INTO golf_memberships (identifier, expires_at)
          VALUES (@identifier, DATE_ADD(NOW(), INTERVAL @duration SECOND))
          ON DUPLICATE KEY UPDATE expires_at = DATE_ADD(NOW(), INTERVAL @duration SECOND)]],
        { ["@identifier"] = identifier, ["@duration"] = durationSeconds }
    )
end
