--[[
	Combat physics shared by every ball. All balls have the same size, speed and
	bounce, so only Config.Balls differs between them.
	Units: studs and seconds. The playfield is centred on (0, 0) in arena-local X/Y.
]]

return table.freeze({
	BallRadius = 2,
	BallSpeed = 24, -- studs per second, constant (balls never slow down)

	FieldWidth = 70,
	FieldHeight = 50,

	-- Where each side's ball starts (arena-local X/Y). Left = side 1, right = side 2.
	StartPositions = table.freeze({
		table.freeze({ x = -22, y = 0 }),
		table.freeze({ x = 22, y = 0 }),
	}),

	FixedStep = 1 / 60, -- simulation step (seconds)
	MaxStepsPerFrame = 6, -- catch-up limit if the server lags
	MaxMovePerSubstep = 0.5, -- studs; moves are split so nothing can tunnel

	-- Impact damage rules
	HitCooldown = 0.3, -- seconds before the same pair can deal impact damage again
	SeparationGap = 0.05, -- studs apart the balls must get before a new hit can count

	-- Replication
	SnapshotRate = 20, -- snapshots per second to the two players in the match
	LobbySnapshotRate = 6, -- simplified snapshots per second to everyone else
	InterpolationDelay = 0.1, -- seconds the client renders behind the server
})
