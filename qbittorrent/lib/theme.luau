--!nonstrict
-- Theme-aware category colours shared by the bar widget and the panel.
--
-- Downloading is shown in the theme's greenest accent role and seeding in its
-- bluest, picked from the palette at render time so the colours follow theme
-- changes without hard-coded hex values. Completed keeps the default foreground.

local M = {}

local ACCENT_ROLES = { "primary", "secondary", "tertiary" }
local GREEN_TARGET = 110
local BLUE_TARGET = 210
local FALLBACK_GREEN_ROLE = "tertiary"
local FALLBACK_BLUE_ROLE = "primary"

local function hueOf(hex)
    local rs, gs, bs = tostring(hex or ""):match("^#(%x%x)(%x%x)(%x%x)$")
    if not rs then
        return nil
    end
    local r, g, b = tonumber(rs, 16) / 255, tonumber(gs, 16) / 255, tonumber(bs, 16) / 255
    local mx, mn = math.max(r, g, b), math.min(r, g, b)
    local d = mx - mn
    if d == 0 then
        return nil -- grey has no hue
    end
    local h
    if mx == r then
        h = ((g - b) / d) % 6
    elseif mx == g then
        h = (b - r) / d + 2
    else
        h = (r - g) / d + 4
    end
    return h * 60
end

local function hueDistance(h, target)
    local d = math.abs(h - target) % 360
    return d > 180 and 360 - d or d
end

-- Returns the greenest accent role and the bluest different accent role.
function M.pick()
    local host = noctalia
    local getColor = type(host) == "table" and host.getColor or nil
    if type(getColor) ~= "function" then
        return FALLBACK_GREEN_ROLE, FALLBACK_BLUE_ROLE
    end
    local hues = {}
    for _, role in ipairs(ACCENT_ROLES) do
        local ok, hex = pcall(getColor, role)
        if ok then
            hues[role] = hueOf(hex)
        end
    end
    local function best(target, taken)
        local pick, pickDistance
        for _, role in ipairs(ACCENT_ROLES) do
            local h = hues[role]
            if h ~= nil and role ~= taken then
                local distance = hueDistance(h, target)
                if pick == nil or distance < pickDistance then
                    pick, pickDistance = role, distance
                end
            end
        end
        return pick
    end
    local green = best(GREEN_TARGET, nil) or FALLBACK_GREEN_ROLE
    local blue = best(BLUE_TARGET, green)
    if blue == nil then
        blue = green == FALLBACK_BLUE_ROLE and FALLBACK_GREEN_ROLE or FALLBACK_BLUE_ROLE
    end
    return green, blue
end

-- Category -> palette role. Completed has no accent role of its own.
function M.roles()
    local green, blue = M.pick()
    return { downloading = green, seeding = blue, completed = nil }
end

-- Palette role at reduced alpha: colour-relevant (keeps the hue) but receded.
function M.fade(role, alpha)
    if role == nil then
        return nil
    end
    return role .. "/" .. tostring(alpha or 0.5)
end

return M
