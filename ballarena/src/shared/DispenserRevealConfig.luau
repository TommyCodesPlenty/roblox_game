-- The dispenser prize reveal: colours (the cartoon menu palette), timing and sounds.
return table.freeze({
	Colors = {
		Background = { 62, 150, 255 }, -- the window
		Card = { 38, 108, 226 }, -- ball cards and quiet buttons
		Accent = { 255, 221, 51 }, -- title, marker
		Text = { 255, 255, 255 },
		Muted = { 216, 236, 255 },
		Outline = { 22, 30, 72 },
		Well = { 26, 78, 180 }, -- behind the card strip
		Button = { 88, 214, 80 }, -- Skip / Continue
		Winner = { 120, 190, 255 }, -- the winning card
	},
	OverlayTransparency = 0.35,
	HighlightThickness = 5,
	TickPitch = 3.5,
	ChimePitch = 1.35,
	Duration = 4.6,
	StopPause = 0.22,
	ReducedFade = 0.2,
	EasePower = 4,
	CardCount = 36,
	WinnerIndex = 29,
	StartIndex = 3,
	Gap = 10,
	MinCardWidth = 112,
	MaxCardWidth = 170,
	ParticleCount = 10,
	ParticleDuration = 0.55,
	TickInterval = 0.055,
	TickVolume = 0.075,
	ChimeVolume = 0.18,
	TickSoundId = "rbxasset://sounds/electronicpingshort.wav",
	ChimeSoundId = "rbxasset://sounds/electronicpingshort.wav",
})
