--!strict
-- "Ракетка" rules from src/rocket.mjs, shared so the client draws the same
-- flight curve the server pays by. Multipliers are in hundredths (100 = 1.00×).

local Rocket = {}

Rocket.RATE = 0.14
Rocket.ACCELERATION = 0.004
Rocket.CAP = 5000
Rocket.OPEN_SECONDS = 10
Rocket.RESULT_SECONDS = 4.5
Rocket.MAX_PLAYERS = 64
Rocket.HISTORY = 8

-- Multiplier after `seconds` of flight, never reaching the crash point.
function Rocket.multiplier(seconds: number, crash: number?): number
	local value = math.floor(100 * math.exp(Rocket.RATE * seconds + Rocket.ACCELERATION * seconds * seconds))
	if crash then
		value = math.min(crash - 1, value)
	end
	return math.max(100, value)
end

-- Seconds of flight until the given crash multiplier (crashAfter on the web).
function Rocket.flightSeconds(crash: number): number
	local log = math.log(crash / 100)
	return 2 * log / (Rocket.RATE + math.sqrt(Rocket.RATE ^ 2 + 4 * Rocket.ACCELERATION * log))
end

-- Crash point: floor(97 / (1 - u)) hundredths, between 1.00× and 50×.
function Rocket.crashPoint(roll: number): number
	return math.max(100, math.min(Rocket.CAP, math.floor(97 / (1 - roll))))
end

function Rocket.format(multiplier: number): string
	return string.format("%.2f×", multiplier / 100)
end

return Rocket
