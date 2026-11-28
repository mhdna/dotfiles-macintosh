-- opt+key and opt+shift+key hotkeys through an event tap.
--
-- Recent macOS accepts a Carbon hotkey (what hs.hotkey uses) whose only
-- modifier is Option, or Option+Shift, but never delivers it: the key just
-- types its character (opt+t gives †). So hs.hotkey.bind is wrapped here:
-- bindings with those modifiers are caught by one keyDown event tap instead,
-- everything else still goes to hs.hotkey. Loaded before keys_help so the help
-- window keeps recording every binding.

local M = {}

local originalBind = hs.hotkey.bind
local handlers = {} -- "alt:13" / "alt+shift:13" -> function
local tap

local function modsKey(mods)
	local set = {}
	for _, m in ipairs(mods or {}) do
		m = m:lower()
		if m == "option" or m == "⌥" then m = "alt" end
		if m == "⇧" then m = "shift" end
		set[m] = true
	end
	if set.cmd or set.command or set.ctrl or set.control or set.fn or not set.alt then
		return nil
	end
	return set.shift and "alt+shift" or "alt"
end

local function keycodeOf(key)
	if type(key) == "number" then
		return key
	end
	return hs.keycodes.map[key:lower()]
end

local function stub(id, fn)
	local obj = {}
	function obj:enable() handlers[id] = fn; return self end
	function obj:disable() if handlers[id] == fn then handlers[id] = nil end; return self end
	function obj:delete() self:disable() end
	return obj
end

hs.hotkey.bind = function(mods, key, a, b, ...)
	local prefix = modsKey(mods)
	local code = prefix and keycodeOf(key)
	if not code then
		return originalBind(mods, key, a, b, ...)
	end
	local fn = type(a) == "function" and a or b
	local id = prefix .. ":" .. code
	handlers[id] = fn
	return stub(id, fn)
end

local types = hs.eventtap.event.types
local autorepeat = hs.eventtap.event.properties.keyboardEventAutorepeat

tap = hs.eventtap.new({ types.keyDown }, function(e)
	local f = e:getFlags()
	if not f.alt or f.cmd or f.ctrl then
		return false
	end
	local fn = handlers[(f.shift and "alt+shift" or "alt") .. ":" .. e:getKeyCode()]
	if not fn then
		return false
	end
	if e:getProperty(autorepeat) == 0 then
		-- run outside the tap so a slow handler can't make macOS disable it
		hs.timer.doAfter(0, fn)
	end
	return true
end)
tap:start()
M.tap = tap

-- macOS turns a tap off if it ever stalls; switch it back on
M.watchdog = hs.timer.doEvery(5, function()
	if not tap:isEnabled() then
		tap:start()
	end
end)

return M
