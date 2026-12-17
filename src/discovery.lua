local log = require "log"

local M = {}

--- The device is not discoverable: Tuya's LAN broadcast carries no local key,
--- and the key cannot be derived from anything on the network. So one device
--- is created and the IP address, device id and key are typed into its
--- settings afterwards.
function M.handle_discovery(driver, _, should_continue)
    if #driver:get_devices() > 0 then
        log.info("a feeder already exists; not creating another one")
        return
    end
    if not should_continue() then return end

    driver:try_create_device({
        type = "LAN",
        device_network_id = "tuya-feeder-" .. os.time(),
        label = "Tuya Pet Feeder",
        profile = "tuya-feeder-v4",
        manufacturer = "Tuya",
        model = "PAF-40PCS-WBR3",
        vendor_provided_label = "Tuya Pet Feeder",
    })
end

return M
