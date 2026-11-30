-- ctrl+cmd+w opens or closes Mwifi (~/Code/mac-utils/mwifi), the Wi-Fi dashboard: the router,
-- every device on the network and the connection's health. Starts it if it isn't running.

hs.hotkey.bind({ "ctrl", "cmd" }, "w", function()
	hs.task.new("/usr/bin/open", nil, { "mwifi://toggle" }):start()
end)
