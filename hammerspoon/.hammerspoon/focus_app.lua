-- Bring an app to the front, launching it if needed.
--
-- Since macOS 14 an app may ignore an activate request that comes from a
-- background app like Hammerspoon, so hs.application.launchOrFocusByBundleID
-- and app:activate() often did nothing on opt+w, opt+t and friends. Focusing
-- one of the app's windows through Accessibility does work; `open -b` (what a
-- Dock click does, and it also reopens a window for an app that has none) is
-- the fallback when that doesn't take. Both return at once, unlike
-- launchOrFocus, which blocks Hammerspoon while a slow app starts.

local M = {}

local function openBundle(bundleID)
	hs.task.new("/usr/bin/open", nil, { "-b", bundleID }):start()
end

local function pickWindow(app)
	local win = app:mainWindow() or app:focusedWindow()
	if win then
		return win
	end
	for _, w in ipairs(app:allWindows()) do
		if w:isStandard() then
			return w
		end
	end
end

function M.focus(bundleID)
	local app = hs.application.get(bundleID)
	if app then
		local win = pickWindow(app)
		if win then
			if win:isMinimized() then
				win:unminimize()
			end
			win:focus()
		end
	end
	hs.timer.doAfter(app and 0.15 or 0, function()
		local front = hs.application.frontmostApplication()
		if not front or front:bundleID() ~= bundleID then
			openBundle(bundleID)
		end
	end)
end

-- Go back to an app remembered earlier (an hs.application object).
function M.back(app)
	if not app then
		return
	end
	local bundleID = app:bundleID()
	if bundleID then
		M.focus(bundleID)
	else
		app:activate()
	end
end

return M
