--- Days of the month and week views, Sunday first.
-- Every timestamp is at noon, so adding days is not affected by daylight saving.
--
-- @module grid
-- @license GPL v2.0 License

local M = {}



--- Noon of a date. The day and the month may be out of range.
local function noon( year, month, day )
	return os.time({ year = year, month = month, day = day, hour = 12 })
end



local function cell( timestamp, kind, today )
	local date = os.date( '*t', timestamp )
	local text = os.date( '%Y-%m-%d', timestamp )

	return {
		timestamp = timestamp,
		date      = text,
		day       = date.day,
		weekday   = date.wday, -- 1 = Sunday
		month     = kind,
		istoday   = text == today
	}
end



--- Noon of today.
function M.today()
	local now = os.date( '*t' )
	return noon( now.year, now.month, now.day )
end



--- The 6 weeks of the month of `anchor`.
--
-- @param (number) anchor - Noon of a day of the month.
-- @return (table) 42 entries `{ timestamp, date, day, weekday, month, istoday }`,
--   where `month` is `prev`, `current` or `next`.
function M.month( anchor )
	local date  = os.date( '*t', anchor )
	local lead  = os.date( '*t', noon( date.year, date.month, 1 )).wday - 1
	local days  = os.date( '*t', noon( date.year, date.month + 1, 0 )).day
	local today = os.date( '%Y-%m-%d' )
	local list  = {}

	for index = 1, 42 do
		local day  = index - lead
		local kind = day < 1 and 'prev' or day > days and 'next' or 'current'

		list[ index ] = cell( noon( date.year, date.month, day ), kind, today )
	end

	return list
end



--- The week of `anchor`. All its days are of kind `current`.
--
-- @param (number) anchor - Noon of a day of the week.
-- @return (table) 7 entries, see `M.month`.
function M.week( anchor )
	local date  = os.date( '*t', anchor )
	local today = os.date( '%Y-%m-%d' )
	local list  = {}

	for index = 1, 7 do
		list[ index ] = cell( noon( date.year, date.month, date.day - date.wday + index ), 'current', today )
	end

	return list
end



--- The anchor after moving a number of months or weeks.
-- A month is anchored on today when it is the current one, else on its first day.
--
-- @param (number) anchor - Noon of the displayed day.
-- @param (string) mode - `month` or `week`.
-- @param (number) delta - Periods to move, negative goes back.
-- @return (number)
function M.shift( anchor, mode, delta )
	local date = os.date( '*t', anchor )

	if mode == 'week' then
		return noon( date.year, date.month, date.day + 7 * delta )
	end

	local target = noon( date.year, date.month + delta, 1 )

	if os.date( '%Y-%m', target ) == os.date( '%Y-%m' ) then
		return M.today()
	end

	return target
end



return M
