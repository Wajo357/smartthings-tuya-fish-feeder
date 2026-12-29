local Driver = require "st.driver"
local capabilities = require "st.capabilities"
local log = require "log"

local discovery = require "discovery"
local tuya = require "tuya"

-- Data points, taken from the device itself (tinytuya name map + live query),
-- not from the generic `cwwsq` template. DP 14 is reported by the device but
-- is absent from Tuya's own name map; see tuya.describe_unknown.
local DP_MANUAL_FEED = 1   -- boolean true to dispense (ygwsq fish tank feeder)
local DP_FEED_STATE = 1    -- boolean true = feeding / false = idle
local FEED_INTERVAL_SECONDS = 8 -- wait for one activation to finish

local rotations_cap = capabilities["yellowdrum27443.feederRotations"]

local function current_rotations(device)
    local stored = device:get_field("rotations")
    if type(stored) == "number" and stored >= 0 then return math.floor(stored) end
    return 0
end

local function emit_rotations(device, count)
    local evt = rotations_cap.rotations({ value = count, unit = "rotations" })
    if device.profile and device.profile.components and device.profile.components.counter then
        device:emit_component_event(device.profile.components.counter, evt)
    else
        device:emit_event(evt)
    end
end

end

local DEFAULT_PORTION = 1
local MIN_PORTION, MAX_PORTION = 1, 40


--- Copy-and-paste picks up stray spaces and newlines, and a local key with
--- one on the end is not 16 bytes any more, which fails as an encryption
--- error rather than as anything that points at the setting.
local function trim(value)
    if type(value) ~= "string" then return value end
    return (value:gsub("^%s+", ""):gsub("%s+$", ""))
end

local function settings(device)
    local p = device.preferences or {}
    return trim(p.ipAddress), trim(p.deviceId), trim(p.localKey)
end

--- The local key arrived nine bytes long once, cut mid-value, because the
--- profile left the text preferences without an explicit maxLength and the
--- platform applied a short default. This reports the shape of what actually
--- arrives -- length and the two end characters, not the key itself -- so a
--- short key is read off the log instead of guessed at again.
local function report_key_shape(_, key)
    if type(key) ~= "string" then
        log.warn("local key setting is empty")
        return
    end
    local shape = #key .. " bytes"
    if #key > 0 then
        shape = shape .. ", starts '" .. key:sub(1, 1) .. "', ends '" .. key:sub(-1) .. "'"
    end
    if #key == 16 then
        log.info("local key looks right: " .. shape)
    else
        log.warn("local key is the wrong length (" .. shape .. "); a Tuya local key is 16 bytes")
    end
end

local function configured(device)
    local ip, id, key = settings(device)
    return ip and ip ~= "" and id and id ~= "" and key and key ~= ""
end

local function current_portion(device)
    local stored = device:get_field("portion")
    if type(stored) == "number" then return stored end
    local pref = (device.preferences or {}).defaultPortion
    if type(pref) == "number" then return pref end
    return DEFAULT_PORTION
end

local function clamp_portion(value)
    value = math.floor(tonumber(value) or DEFAULT_PORTION)
    if value < MIN_PORTION then return MIN_PORTION end
    if value > MAX_PORTION then return MAX_PORTION end
    return value
end

--- Map the device's three states onto the two the capability allows.
--- `done` means the last portion finished, which leaves the feeder idle;
--- there is no separate "finished" state in feederOperatingState.
local function emit_state(device, raw)
    local state = "idle"
    if raw == "feeding" then
        state = "feeding"
    elseif raw == "standby" or raw == "done" then
        state = "idle"
    elseif raw ~= nil then
        log.warn("unexpected feed_state from the device: " .. tostring(raw))
        state = "error"
    end
    device:emit_event(capabilities.feederOperatingState.feederOperatingState(state))
end

local function emit_from_dps(device, dps)
    if not dps then return end
    tuya.describe_unknown(dps)

    local st_val = dps[tostring(DP_FEED_STATE)]
    if type(st_val) == "boolean" then
        device:emit_event(capabilities.feederOperatingState.feederOperatingState(st_val and "feeding" or "idle"))
    elseif st_val ~= nil then
        emit_state(device, st_val)
    end

    device:emit_event(capabilities.feederPortion.feedPortion({ value = current_portion(device), unit = [[servings]] }))
end
local function poll(device)
    if device:get_field("feed_timer") then
        log.debug("skipping poll while feed sequence is running")
        return
    end
    if not configured(device) then
        device:offline()
        return
    end
    local ip, id, key = settings(device)
    report_key_shape(device, key)
    local dps, err = tuya.query(ip, id, key)
    if not dps then
        log.warn("could not read the feeder: " .. tostring(err))
        device:offline()
        return
    end
    device:online()
    emit_from_dps(device, dps)
end

local function stop_polling(device)
    local timer = device:get_field("poll_timer")
    if timer then
        device.thread:cancel_timer(timer)
        device:set_field("poll_timer", nil)
    end
end

local function start_polling(_, device)
    stop_polling(device)
    local interval = (device.preferences or {}).pollingInterval or 60
    local timer = device.thread:call_on_schedule(interval, function()
        poll(device)
    end, "feeder poll")
    device:set_field("poll_timer", timer)
end

--- Cancel a pending multi-feed sequence before its next activation.
local function stop_feeding(device)
    local timer = device:get_field([[feed_timer]])
    if timer then
        device.thread:cancel_timer(timer)
        device:set_field([[feed_timer]], nil)
    end
end


local function device_init(driver, device)
    emit_rotations(device, current_rotations(device))
    if configured(device) then
        poll(device)
        start_polling(driver, device)
    else
        device:offline()
        log.info("waiting for the IP address, device id and local key to be filled in")
    end
end

local function device_removed(_, device)
    stop_feeding(device)
    stop_polling(device)
end

local function info_changed(driver, device, _, _)
    if configured(device) then
        poll(device)
        start_polling(driver, device)
    else
        stop_feeding(device)
        stop_polling(device)
        device:offline()
    end
end

local function feed_once(device, remaining)
    if not configured(device) then
        device:set_field([[feed_timer]], nil)
        device:emit_event(capabilities.feederOperatingState.feederOperatingState([[error]]))
        return
    end
    local ip, id, key = settings(device)
    local ok, err = tuya.set(ip, id, key, DP_MANUAL_FEED, true)
    if not ok then
        log.warn([[the feed command failed: ]] .. tostring(err))
        device:set_field([[feed_timer]], nil)
        device:emit_event(capabilities.feederOperatingState.feederOperatingState([[error]]))
        return
    end

    local next_rot = current_rotations(device) + 1
    device:set_field("rotations", next_rot, { persist = true })
    emit_rotations(device, next_rot)
    device:emit_event(capabilities.feederOperatingState.feederOperatingState([[feeding]]))
    remaining = remaining - 1
    local timer = device.thread:call_with_delay(FEED_INTERVAL_SECONDS, function()
        if remaining > 0 then
            feed_once(device, remaining)
        else
            device:set_field([[feed_timer]], nil)
            poll(device)
        end
    end, [[feed activation]])
    device:set_field([[feed_timer]], timer)
end

--- Activate the feeder once per selected serving.
local function start_feeding_handler(_driver, device)
    if device:get_field([[feed_timer]]) then
        log.warn([[feed sequence is already running]])
        return
    end
    if not configured(device) then
        log.warn([[cannot feed: the IP address, device id or local key is missing]])
        return
    end
    feed_once(device, current_portion(device))
end

--- Set how many activations the next Feed action performs. The amount is sent
--- only through repeated start-feeding commands.
local function set_portion_handler(_driver, device, command)
    local portion = clamp_portion((command.args or {}).portion)
    device:set_field("portion", portion, { persist = true })
    device:emit_event(capabilities.feederPortion.feedPortion({ value = portion, unit = "servings" }))
end

local function reset_rotations_handler(_driver, device)
    device:set_field("rotations", 0, { persist = true })
    emit_rotations(device, 0)
end

local function refresh_handler(_driver, device)
    emit_rotations(device, current_rotations(device))
    poll(device)
end

local driver = Driver("tuya-fish-feeder", {
    discovery = discovery.handle_discovery,
    lifecycle_handlers = {
        init = device_init,
        removed = device_removed,
        infoChanged = info_changed,
    },
    capability_handlers = {
        [capabilities.feederOperatingState.ID] = {
            [capabilities.feederOperatingState.commands.startFeeding.NAME] = start_feeding_handler,
        },
        [capabilities.feederPortion.ID] = {
            [capabilities.feederPortion.commands.setPortion.NAME] = set_portion_handler,
        },
        [capabilities.momentary.ID] = {
            [capabilities.momentary.commands.push.NAME] = reset_rotations_handler,
        },
        [capabilities.refresh.ID] = {
            [capabilities.refresh.commands.refresh.NAME] = refresh_handler,
        },
    },
})

driver:run()
