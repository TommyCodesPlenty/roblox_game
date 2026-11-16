-- Every remote the game uses. Add a line here, then use Net.Remotes.<Name>.
return {
	Buy = "RemoteEvent", -- client -> server: (itemId)
	Equip = "RemoteEvent", -- client -> server: (itemId, slot)
	Toast = "RemoteEvent", -- server -> client: (text, kind)
}
