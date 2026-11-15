local E={CoinsPerWin=100,CoinsPerLoss=20,CoinsPerDraw=20,RollCost=0}
E.Pools={
 Brainrot={name="Brainrot Dispenser",ids={"Tung","Verity","SixSeven"},cost=0,weights={}},
 Normal={name="Normal Ball Dispenser",allOther=true,cost=0,weights={}},
}
local tiers={
 Common={weight=65,order=1,color=Color3.fromRGB(210,220,239)},
 Rare={weight=24.5,order=2,color=Color3.fromRGB(103,194,255)},
 Epic={weight=8,order=3,color=Color3.fromRGB(197,135,255)},
 Legendary={weight=2,order=4,color=Color3.fromRGB(255,204,89)},
 Mythic={weight=.5,order=5,color=Color3.fromRGB(255,116,190)},
}
E.Rarities=tiers
function E.MatchReward(verdict) return if verdict=="win" then E.CoinsPerWin elseif verdict=="loss" then E.CoinsPerLoss elseif verdict=="draw" then E.CoinsPerDraw else 0 end
function E.GetCost(poolId) local p=E.Pools[poolId or "Normal"];return p and p.cost end
function E.GetPool(balls,poolId)
 local p=E.Pools[poolId or "Normal"];if not p then return {} end
 local ids={}
 if p.ids then for _,id in p.ids do if balls[id] then table.insert(ids,id) end end
 else
  local excluded={} for _,id in E.Pools.Brainrot.ids do excluded[id]=true end
  for id in balls do if not excluded[id] then table.insert(ids,id) end end
 end
 table.sort(ids);return ids
end
-- Preserve historical per-ball relative weights. Former store-only balls use
-- the existing average weight of their rarity, so they remain obtainable.
function E.BaseWeights(balls)
 local counts={} for _,d in balls do if not d.freeClaim then counts[d.rarity]=(counts[d.rarity] or 0)+1 end end
 local weights={} for id,d in balls do weights[id]=tiers[d.rarity].weight/math.max(1,counts[d.rarity] or 0) end
 return weights
end
function E.GetOdds(balls,poolId)
 poolId=poolId or "Normal";local pool=E.GetPool(balls,poolId);local base=E.BaseWeights(balls);local sum=0;local odds={}
 for _,id in pool do local weight=E.Pools[poolId].weights[id] or base[id];odds[id]=weight;sum+=weight end
 for id,v in odds do odds[id]=v/sum end
 return odds,pool
end
function E.Roll(balls,rng,poolId)
 local odds,pool=E.GetOdds(balls,poolId);local n=rng:NextNumber();local sum=0
 for _,id in pool do sum+=odds[id];if n<sum then return id end end
 return pool[#pool]
end
return table.freeze(E)