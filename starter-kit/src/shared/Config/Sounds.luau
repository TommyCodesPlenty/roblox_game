--[[
	Sound effects. Each entry is a Roblox sound id plus volume and pitch.
	These use sounds that ship inside every Roblox install (rbxasset://), so they are
	free and need no upload. To use your own, replace `id` with "rbxassetid://<number>".
	Set `id = ""` to silence one. Set Enabled = false to turn all sound off.
]]

return {
	Enabled = true,
	Volume = 0.6,
	List = {
		Click = { id = "rbxasset://sounds/clickfast.wav", volume = 0.6, pitch = 1.1 },
		Open = { id = "rbxasset://sounds/switch.wav", volume = 0.5, pitch = 1.3 },
		Tick = { id = "rbxasset://sounds/electronicpingshort.wav", volume = 0.5, pitch = 1 },
		Go = { id = "rbxasset://sounds/electronicpingshort.wav", volume = 0.8, pitch = 1.6 },
		Launch = { id = "rbxasset://sounds/swordslash.wav", volume = 0.5, pitch = 1.3 },
		Hit = { id = "rbxasset://sounds/bass.wav", volume = 0.8, pitch = 1.6 },
		Bump = { id = "rbxasset://sounds/snap.mp3", volume = 0.35, pitch = 1 },
		Shot = { id = "rbxasset://sounds/flashbulb.wav", volume = 0.4, pitch = 1.5 },
		Knockout = { id = "rbxasset://sounds/impact_explosion_03.mp3", volume = 0.6, pitch = 1.3 },
		Win = { id = "rbxasset://sounds/victory.wav", volume = 0.7, pitch = 1 },
		Lose = { id = "rbxasset://sounds/bass.wav", volume = 0.7, pitch = 0.6 },
		Coin = { id = "rbxasset://sounds/electronicpingshort.wav", volume = 0.5, pitch = 2 },
		Reward = { id = "rbxasset://sounds/victory.wav", volume = 0.5, pitch = 1.4 },
	},
}
