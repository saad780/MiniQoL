-- Adapted from Terminal 1.13.0 by pjeli under the MIT license.
-- See LICENSE-Terminal.txt in this directory.
local _, ns = ...
local Codex = ns.WorldCodex
local Lower = strlower or string.lower

local MIN = -math.huge
local LEAD, TRAIL, INNER = -0.005, -0.005, -0.01
local CONSEC, SLASH, WORD, CAPITAL, DOT = 1.0, 0.9, 0.8, 0.7, 0.6
local MAXLEN = 256
local EXACT = 100

local byte, find, ssub = string.byte, string.find, string.sub
local max = math.max

local function bonusFor(last, cur)
	if last == 47 then return SLASH end
	if last == 45 or last == 95 or last == 32 or last == 58 or last == 40 or last == 91 then
		return WORD
	end
	if last == 46 then return DOT end
	if last >= 97 and last <= 122 and cur >= 65 and cur <= 90 then return CAPITAL end
	return 0
end

local function substringScore(needle, hay, lhay, n, m)
	local best, at
	local p = find(lhay, needle, 1, true)
	while p do
		local last = p > 1 and byte(hay, p - 1) or 47
		local s = (p - 1) * LEAD + bonusFor(last, byte(hay, p)) + (n - 1) * CONSEC + (m - (p + n - 1)) * TRAIL
		if not best or s > best then best, at = s, p end
		p = find(lhay, needle, p + 1, true)
	end
	return best, at
end

local wholeChars, wholeCount = {}, 0
local function CharsInOrder(needle, lhay)
	local cs = wholeChars[needle]
	if cs == nil then
		cs = false
		if find(needle, "[\224-\244]") then
			cs = {}
			for ch in needle:gmatch("[%z\1-\127\194-\244][\128-\191]*") do cs[#cs + 1] = ch end
		end
		if wholeCount >= 256 then wholeChars, wholeCount = {}, 0 end
		wholeChars[needle], wholeCount = cs, wholeCount + 1
	end
	if not cs then return true end
	local pos = 0
	for i = 1, #cs do
		local _, e = find(lhay, cs[i], pos + 1, true)
		if not e then return false end
		pos = e
	end
	return true
end
local rowM, rowD, rowM2, rowD2 = {}, {}, {}, {}
local rowB, rowL, rowLo = {}, {}, {}

local needleParts, needleCount = {}, 0
local function Parts(needle, n)
	local c = needleParts[needle]
	if c then return c end
	if needleCount >= 256 then needleParts, needleCount = {}, 0 end
	c = {}
	for i = 1, n do c[i], c[n + i] = ssub(needle, i, i), byte(needle, i) end

	c.cjk = find(needle, "[\224-\244]") ~= nil
	needleParts[needle], needleCount = c, needleCount + 1
	return c
end

function Codex.FuzzyScore(needle, hay, lhay)
	local n, m = #needle, #hay
	if n == 0 then return 0 end
	if n > m or m > MAXLEN then return nil end
	lhay = lhay or Lower(hay)
	if n == m then
		if lhay == needle then return EXACT, true end
		return nil
	end
	local sub = substringScore(needle, hay, lhay, n, m)
	if sub then return sub, true end
	local Lo, L = rowLo, Parts(needle, n)
	if L.cjk and not CharsInOrder(needle, lhay) then return nil end

	local pos = find(lhay, L[1], 1, true)
	if not pos then return nil end
	local first = pos
	Lo[1] = pos
	for i = 2, n do
		pos = find(lhay, L[i], pos + 1, true)
		if not pos then return nil end
		Lo[i] = pos
	end

	local B, Lb = rowB, rowL
	local last = first > 1 and byte(hay, first - 1) or 47
	for j = first, m do
		local c = byte(hay, j)
		B[j] = bonusFor(last, c)
		Lb[j] = byte(lhay, j)
		last = c
	end
	local Mp, Dp, Mc, Dc = rowM, rowD, rowM2, rowD2
	for i = 1, n do
		local nc = L[n + i]
		local prev = MIN
		local gap = (i == n) and TRAIL or INNER
		local lo = Lo[i]

		local hi = (i == n) and m or (m - n + i)
		Mc[lo - 1], Dc[lo - 1] = MIN, MIN
		for j = lo, hi do
			if Lb[j] == nc then
				local s
				if i == 1 then
					s = (j - 1) * LEAD + B[j]
				else
					local a, b = Mp[j - 1] + B[j], Dp[j - 1] + CONSEC
					s = a > b and a or b
				end
				Dc[j] = s
				prev = (s > prev + gap) and s or (prev + gap)
			else
				Dc[j] = MIN
				prev = prev + gap
			end
			Mc[j] = prev
		end
		Mp, Mc = Mc, Mp
		Dp, Dc = Dc, Dp
	end
	local r = Mp[m]
	if r == MIN then return nil end
	return r
end
