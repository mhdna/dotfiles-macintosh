-- opt+r: one kitty window running lfrun; opt+t: the normal kitty terminal.
--
-- The lfrun window is a kitty process of its own, known by its process id, so
-- it is found on any space and whatever its title says. Both share kitty's
-- bundle id, which is why neither key can use focus_app's focus-by-bundle-id.

local KITTY = "net.kovidgoyal.kitty"
local PID_KEY = "lfrunWindow.pid" -- kept across Hammerspoon reloads

local function isKitty(app)
	return app ~= nil and app:bundleID() == KITTY
end

local function lfrunApp()
	local pid = hs.settings.get(PID_KEY)
	local app = pid and hs.application.applicationForPID(pid)
	return isKitty(app) and app or nil
end

local function terminalApp()
	local lf = lfrunApp()
	for _, app in ipairs(hs.application.applicationsForBundleID(KITTY)) do
		if not lf or app:pid() ~= lf:pid() then
			return app
		end
	end
end

-- AXFrontmost picks out one process, where win:focus() and app:activate() are
-- often ignored between two kitty processes.
local function focus(app)
	local win = app:mainWindow() or app:focusedWindow() or app:allWindows()[1]
	if win then
		if win:isMinimized() then
			win:unminimize()
		end
		win:raise()
	end
	hs.axuielement.applicationElement(app):setAttributeValue("AXFrontmost", true)
end

local waiting -- held here so the timer is not garbage collected

local function launchLfrun()
	-- "cd ~;", not "&&": that would background a subshell which holds the output
	-- pipe open, and hs.execute would hang until the window closed
	local out = hs.execute(
		"cd ~; nohup /Applications/kitty.app/Contents/MacOS/kitty --title lfrun"
			.. " /bin/zsh -lic 'exec ~/bin/lfrun' >/dev/null 2>&1 & echo $!"
	)
	hs.settings.set(PID_KEY, tonumber(out:match("%d+")))
	-- bring it forward once its window is up (5 s at most)
	local tries = 0
	waiting = hs.timer.doUntil(function()
		local app = lfrunApp()
		if app and app:mainWindow() then
			focus(app)
			return true
		end
		tries = tries + 1
		return tries > 50
	end, function() end, 0.1)
end

local function launchTerminal()
	-- -n: a plain open would only focus the lfrun window's kitty
	hs.task.new("/usr/bin/open", nil, { "-n", "-b", KITTY }):start()
end

-- Focus the app, or launch it; pressed again while in front, go back.
local function toggler(find, launch)
	local previous
	return function()
		local app = find()
		local front = hs.application.frontmostApplication()
		if app and front and front:pid() == app:pid() then
			if previous and previous:isRunning() then
				focus(previous)
			end
			return
		end
		previous = front
		if app then
			focus(app)
		else
			launch()
		end
	end
end

local M = {
	toggleLfrun = toggler(lfrunApp, launchLfrun),
	toggleTerminal = toggler(terminalApp, launchTerminal),
}

hs.hotkey.bind({ "alt" }, "r", M.toggleLfrun)
hs.hotkey.bind({ "alt" }, "t", M.toggleTerminal)

return M
