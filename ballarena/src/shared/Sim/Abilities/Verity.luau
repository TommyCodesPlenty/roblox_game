local V = {}
function V.Init(_, _, def)
	return { def = def, phase = 1 }
end
function V.Step() end
function V.Damaged(sim, ball, state)
	if state.phase < 3 and sim.rng:NextNumber() < state.def.chance then
		state.phase += 1
		table.insert(sim.events, { kind = "phase", side = ball.side, x = ball.x, y = ball.y })
	end
end
function V.Snapshot(_, _, s)
	return s.phase
end
return V
