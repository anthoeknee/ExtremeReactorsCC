-- i18n/init.lua
-- Loads a language dictionary and returns a translate function t().

local I18n = {}

function I18n.load(lang)
	local path = "i18n/" .. (lang or "en") .. ".lua"
	if not fs.exists(path) then
		path = "i18n/en.lua"
	end

	local ok, dict = pcall(dofile, path)
	if not ok or type(dict) ~= "table" then
		dict = {}
	end

	-- t(key, ...) returns formatted string or the key itself as fallback
	return function(key, ...)
		local str = dict[key] or key
		local args = { ... }
		if #args > 0 then
			return str:format(table.unpack(args))
		end
		return str
	end
end

return I18n
