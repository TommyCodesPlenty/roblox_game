local S = {}
function S.Ability(d)
	local a = d.ability
	if not a then
		return "Body impacts only"
	end
	if a.criticalChance then
		return string.format(
			"%s/%s shots · %g damage · %gs · %g%% chance for %s (%g damage)",
			a.projectileTexts[1],
			a.projectileTexts[2],
			a.damage,
			a.interval,
			a.criticalChance * 100,
			a.criticalText,
			a.criticalDamage
		)
	elseif a.projectileBounces then
		return string.format(
			"%g damage every %gs · %g wall bounces",
			a.damage,
			a.interval,
			a.projectileBounces
		)
	elseif a.type == "Gun" and a.projectileCount then
		return string.format(
			"%g-shot fan · %g damage per shot · every %gs",
			a.projectileCount,
			a.damage,
			a.interval
		)
	elseif a.type == "Verity" then
		return string.format(
			"%g / %g / %g impact; %g%% chance to advance per damage event",
			a.phases[1],
			a.phases[2],
			a.phases[3],
			a.chance * 100
		)
	elseif a.type == "Zone" then
		return string.format("%g DPS per overlapping zone; %gs duration; opposite walls", a.dps, a.duration)
	elseif a.type == "Bat" then
		return string.format("%g bat damage; %g-stud reach; %gs hit cooldown", a.damage, a.length, a.cooldown)
	else
		return string.format(
			"%g damage every %gs; %g studs/s%s",
			a.damage,
			a.interval,
			a.projectileSpeed,
			a.type == "CR6" and "; one wall bounce" or "; straight shots"
		)
	end
end
function S.Summary(d)
	return string.format("%g HP · %g body damage\n%s", d.maxHealth, d.impactDamage, S.Ability(d))
end
return S
