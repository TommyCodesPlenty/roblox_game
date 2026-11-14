--[[
	Social
	(Named "Social", not "SocialService", so it is not confused with the Roblox service of that name.)
	Friend boost, invite button rewards (15 min luck potion), and Legendary/Mythic/Secret announcements incl. cross-server via MessagingService.

	Design doc sections: Retention (Social features); Secrets; Announcements
	Design doc: https://claude.ai/artifact/7Tz5FH7x5PrTWbt6YkFV96

	STUB: not implemented yet. Keep Init/Start: the server bootstrap calls
	Init() on every module first, then Start().
]]

local Social = {}

-- Set up state here. Do not talk to other modules yet.
function Social.Init() end

-- Connect events and start loops here. Other modules are initialised by now.
function Social.Start() end

return Social
