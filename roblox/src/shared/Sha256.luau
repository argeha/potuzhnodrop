--!strict
-- SHA-256 and HMAC-SHA256 so Case Battle seeds can be committed and rolls
-- verified exactly like the web version (src/case-battle.mjs).

local band, bxor, bnot = bit32.band, bit32.bxor, bit32.bnot
local rrotate, rshift = bit32.rrotate, bit32.rshift

local K = {
	0x428a2f98, 0x71374491, 0xb5c0fbcf, 0xe9b5dba5, 0x3956c25b, 0x59f111f1, 0x923f82a4, 0xab1c5ed5,
	0xd807aa98, 0x12835b01, 0x243185be, 0x550c7dc3, 0x72be5d74, 0x80deb1fe, 0x9bdc06a7, 0xc19bf174,
	0xe49b69c1, 0xefbe4786, 0x0fc19dc6, 0x240ca1cc, 0x2de92c6f, 0x4a7484aa, 0x5cb0a9dc, 0x76f988da,
	0x983e5152, 0xa831c66d, 0xb00327c8, 0xbf597fc7, 0xc6e00bf3, 0xd5a79147, 0x06ca6351, 0x14292967,
	0x27b70a85, 0x2e1b2138, 0x4d2c6dfc, 0x53380d13, 0x650a7354, 0x766a0abb, 0x81c2c92e, 0x92722c85,
	0xa2bfe8a1, 0xa81a664b, 0xc24b8b70, 0xc76c51a3, 0xd192e819, 0xd6990624, 0xf40e3585, 0x106aa070,
	0x19a4c116, 0x1e376c08, 0x2748774c, 0x34b0bcb5, 0x391c0cb3, 0x4ed8aa4a, 0x5b9cca4f, 0x682e6ff3,
	0x748f82ee, 0x78a5636f, 0x84c87814, 0x8cc70208, 0x90befffa, 0xa4506ceb, 0xbef9a3f7, 0xc67178f2,
}

local function digest(message: string): string
	local length = #message
	local padded = message .. "\128" .. string.rep("\0", (55 - length) % 64)
	local bits = length * 8
	-- 64-bit big-endian length; messages here are far below 2^32 bits.
	padded ..= string.pack(">I4I4", math.floor(bits / 4294967296), bits % 4294967296)

	local h0, h1, h2, h3 = 0x6a09e667, 0xbb67ae85, 0x3c6ef372, 0xa54ff53a
	local h4, h5, h6, h7 = 0x510e527f, 0x9b05688c, 0x1f83d9ab, 0x5be0cd19
	local w = table.create(64, 0)
	for chunk = 1, #padded, 64 do
		for i = 0, 15 do
			w[i + 1] = string.unpack(">I4", padded, chunk + i * 4)
		end
		for i = 17, 64 do
			local a, b = w[i - 15], w[i - 2]
			local s0 = bxor(rrotate(a, 7), rrotate(a, 18), rshift(a, 3))
			local s1 = bxor(rrotate(b, 17), rrotate(b, 19), rshift(b, 10))
			w[i] = (w[i - 16] + s0 + w[i - 7] + s1) % 4294967296
		end
		local a, b, c, d, e, f, g, h = h0, h1, h2, h3, h4, h5, h6, h7
		for i = 1, 64 do
			local s1 = bxor(rrotate(e, 6), rrotate(e, 11), rrotate(e, 25))
			local ch = bxor(band(e, f), band(bnot(e), g))
			local t1 = (h + s1 + ch + K[i] + w[i]) % 4294967296
			local s0 = bxor(rrotate(a, 2), rrotate(a, 13), rrotate(a, 22))
			local maj = bxor(band(a, b), band(a, c), band(b, c))
			local t2 = (s0 + maj) % 4294967296
			h, g, f, e, d, c, b, a = g, f, e, (d + t1) % 4294967296, c, b, a, (t1 + t2) % 4294967296
		end
		h0, h1, h2, h3 = (h0 + a) % 4294967296, (h1 + b) % 4294967296, (h2 + c) % 4294967296, (h3 + d) % 4294967296
		h4, h5, h6, h7 = (h4 + e) % 4294967296, (h5 + f) % 4294967296, (h6 + g) % 4294967296, (h7 + h) % 4294967296
	end
	return string.pack(">I4I4I4I4I4I4I4I4", h0, h1, h2, h3, h4, h5, h6, h7)
end

local function toHex(bytes: string): string
	return (string.gsub(bytes, ".", function(char)
		return string.format("%02x", string.byte(char))
	end))
end

local Sha256 = {}

function Sha256.hex(message: string): string
	return toHex(digest(message))
end

function Sha256.hmac(key: string, message: string): string
	if #key > 64 then
		key = digest(key)
	end
	key ..= string.rep("\0", 64 - #key)
	local inner = string.gsub(key, ".", function(char)
		return string.char(bxor(string.byte(char), 0x36))
	end)
	local outer = string.gsub(key, ".", function(char)
		return string.char(bxor(string.byte(char), 0x5c))
	end)
	return digest(outer .. digest(inner .. message))
end

-- caseBattleRoll(): first 4 bytes of HMAC-SHA256(seed, label) / 2^32.
function Sha256.roll(seed: string, label: string): number
	return (string.unpack(">I4", Sha256.hmac(seed, label))) / 4294967296
end

Sha256.toHex = toHex

return Sha256
