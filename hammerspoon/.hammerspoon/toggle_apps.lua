local focusApp = require("focus_app")

local lastApps = {}

function toggleApp(bundleID)
	local app = hs.application.get(bundleID)

	if app and app:isFrontmost() then
		local lastApp = lastApps[bundleID]
		if lastApp then
			focusApp.back(lastApp)
		end
	else
		lastApps[bundleID] = hs.application.frontmostApplication()
		focusApp.focus(bundleID)
	end
end
