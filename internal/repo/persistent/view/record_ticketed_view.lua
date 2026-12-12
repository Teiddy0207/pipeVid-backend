-- Keys: ticket, viewer dedup, anonymous IP counter, pending views, trending.
-- Arguments: video ID, current time (ms), minimum age (ms), dedup TTL,
-- IP limit (0 disables it), IP TTL, trending TTL. All TTLs are in seconds.
-- Results: -2 too early, -1 invalid ticket, 0 valid but skipped, 1 counted.
local ticket = redis.pcall('GET', KEYS[1])
if type(ticket) ~= 'string' then
    return -1
end
local videoID, issuedAt = string.match(ticket, '^([^|]+)|([%+%-]?%d+)$')
if videoID ~= ARGV[1] or not issuedAt then
    return -1
end
if tonumber(ARGV[2]) - tonumber(issuedAt) < tonumber(ARGV[3]) then
    return -2
end

if not redis.call('SET', KEYS[2], '1', 'NX', 'EX', ARGV[4]) then
    redis.call('DEL', KEYS[1])
    return 0
end

local ipLimit = tonumber(ARGV[5])
local ipCount
if ipLimit > 0 then
    ipCount = redis.pcall('INCR', KEYS[3])
    if type(ipCount) == 'table' then
        redis.call('DEL', KEYS[2])
        return ipCount
    end
    if ipCount == 1 then
        redis.call('EXPIRE', KEYS[3], ARGV[6])
    end
    if ipCount > ipLimit then
        redis.call('DEL', KEYS[1])
        return 0
    end
end

local viewCount = redis.pcall('INCR', KEYS[4])
if type(viewCount) == 'table' then
    -- Redis scripts do not roll back writes on error. Undo the reservations
    -- so a valid ticket can be retried after the counter is repaired.
    redis.call('DEL', KEYS[2])
    if ipCount == 1 then
        redis.call('DEL', KEYS[3])
    elseif ipCount then
        redis.call('DECR', KEYS[3])
    end
    return viewCount
end
redis.call('DEL', KEYS[1])

-- Trending is best-effort. A bad ranking key must not fail an accepted view.
redis.pcall('ZINCRBY', KEYS[5], 1, ARGV[1])
redis.call('EXPIRE', KEYS[5], ARGV[7])
return 1
