--!strict
return function(town: any, budget: number)
	local clipDepth = 0.3
	local allowedPairs: { [string]: boolean } = {}
	for _, pair in
		{
			{ "Gift Ribbon", "Wrapped Gift" },
			{ "Gift Ribbon", "Gift Ribbon" },
			{ "Ribbon", "Wrapped Stock" },
			{ "Window Frame", "Window Glow" },
			{ "HitchPost", "HitchRail" },
			{ "Tree Star", "Tree Topper" },
		}
	do
		allowedPairs[pair[1] .. "|" .. pair[2]] = true
		allowedPairs[pair[2] .. "|" .. pair[1]] = true
	end
	local function enumName(value: any): string?
		return if value == nil then nil else string.match(tostring(value), "([%w]+)$")
	end
	-- The character an NPC body part belongs to (its rig has a HumanoidRootPart), so a body's own parts may overlap.
	local function characterOf(instance: any): any
		local node = instance.Parent
		while node and node ~= town do
			if node:FindFirstChild("HumanoidRootPart") then
				return node
			end
			node = node.Parent
		end
		return nil
	end
	type Box = { name: string, part: any, cf: any, half: any, reach: number, character: any }
	local boxes: { Box } = {}
	local origin = town:GetPivot().Position
	for _, descendant in town:GetDescendants() do
		if
			descendant:IsA("BasePart")
			and (descendant.__props.Transparency or 0) < 0.95
			and (enumName(descendant.__props.Shape) or "Block") == "Block"
		then
			local half = descendant.Size / 2
			table.insert(boxes, {
				name = descendant.Name,
				part = descendant,
				cf = descendant.CFrame,
				half = half,
				reach = half.Magnitude,
				character = characterOf(descendant),
			})
		end
	end
	local function axesOf(cf: any): { any }
		return { cf.RightVector, cf.UpVector, cf.LookVector }
	end
	local function overlapDepth(a: Box, b: Box): number
		local ra, rb = axesOf(a.cf), axesOf(b.cf)
		local ea, eb = { a.half.X, a.half.Y, a.half.Z }, { b.half.X, b.half.Y, b.half.Z }
		local axes = { ra[1], ra[2], ra[3], rb[1], rb[2], rb[3] }
		for i = 1, 3 do
			for j = 1, 3 do
				local cross = ra[i]:Cross(rb[j])
				if cross.Magnitude > 1e-6 then
					table.insert(axes, cross.Unit)
				end
			end
		end
		local offset = b.cf.Position - a.cf.Position
		local best = math.huge
		for _, axis in axes do
			local reach = 0
			for k = 1, 3 do
				reach += ea[k] * math.abs(axis:Dot(ra[k])) + eb[k] * math.abs(axis:Dot(rb[k]))
			end
			local overlap = reach - math.abs(offset:Dot(axis))
			if overlap <= 0 then
				return 0
			end
			best = math.min(best, overlap)
		end
		return best
	end
	local function clipAllowed(a: Box, b: Box): boolean
		if allowedPairs[a.name .. "|" .. b.name] then
			return true
		end
		if a.character and a.character == b.character then
			return true
		end
		-- Posts are planted in the ground or stand in a floor.
		local function planted(ground: string, post: string): boolean
			return (ground == "Snowfield" or string.find(ground, "Floor$") ~= nil)
				and string.find(post, "Post$") ~= nil
		end
		return planted(a.name, b.name) or planted(b.name, a.name)
	end
	local clips: { string } = {}
	for i = 1, #boxes do
		local a = boxes[i]
		for j = i + 1, #boxes do
			local b = boxes[j]
			if (a.cf.Position - b.cf.Position).Magnitude <= a.reach + b.reach and not clipAllowed(a, b) then
				local depth = overlapDepth(a, b)
				if depth > clipDepth + 0.001 then
					local where = (a.cf.Position + b.cf.Position) / 2 - origin
					table.insert(
						clips,
						string.format(
							"%s <-> %s (%.2f deep at model-local %.1f, %.1f, %.1f)",
							a.name,
							b.name,
							depth,
							where.X,
							where.Y,
							where.Z
						)
					)
				end
			end
		end
	end
	assert(#boxes > 40, "empty stop geometry")
	assert(#clips == 0, town.Name .. " clips:\n" .. table.concat(clips, "\n"))
	local parts = 0
	for _, node in town:GetDescendants() do
		if node:IsA("BasePart") then
			parts += 1
		end
	end
	assert(parts <= budget, `{town.Name} exceeds {budget} parts ({parts})`)
end
