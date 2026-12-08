--!strict
-- Plays the generated NPC clips (ReplicatedStorage.Anim.NpcClips) on NpcBuilder rigs by writing Motor6D.Transform
-- every frame. No animation assets are uploaded: the clips ship as data, so they work in Studio and live.
--
-- Two layers per model:
--   * locomotion: the set's Idle or Move loop, chosen by ground speed (the train's motion is subtracted for
--     enemies riding a car), played at a rate that matches the stride so feet don't skate; crossfaded.
--   * action: one-shot clips the server triggers (AnimSignal). The clip is time-stretched so its "hit" marker
--     lands at the server's hit time; it fades in and out over the locomotion. Joints a clip doesn't key keep
--     the locomotion (upper-body clips leave the legs walking).
-- Plus feedback on damage (HitNonce): a short white flash, a 60 ms hitstop and a flinch.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Anim = ReplicatedStorage:WaitForChild("Anim")
local NpcClips = require(Anim:WaitForChild("NpcClips")) :: any
local NpcAnimSets = require(Anim:WaitForChild("NpcAnimSets"))

local NpcAnimator = {}

-- Giants (bosses at RigScale >= 3) shake the ground: listeners hear each footstep and each heavy hit.
-- (model, world position on the ground, strength 0..1)
NpcAnimator.StompListeners = {} :: { (Model, Vector3, number) -> () }
local GIANT_SCALE = 3

local JOINT_NAMES = { "RootJoint", "Neck", "Right Shoulder", "Left Shoulder", "Right Hip", "Left Hip" }
local FULL_RATE_DISTANCE = 90
local MAX_DISTANCE = 170
local LOCO_FADE = 0.22
local ACTION_FADE_IN = 0.08
local ACTION_FADE_OUT = 0.16
local HITSTOP = 0.06
local FLASH_TIME = 0.09
local MAX_FLASHES = 10

type Decoded = {
	name: string,
	fps: number,
	loop: boolean,
	length: number,
	frames: number,
	stride: number?,
	hit: number?,
	joints: { [string]: { CFrame } },
}

type Track = {
	clip: Decoded,
	t: number,
	speed: number,
	weight: number,
	maxWeight: number,
	hold: boolean, -- stay on the last frame (Death)
	fadingOut: boolean,
	stretchUntil: number?, -- clip time at which a time-stretched wind-up returns to speed 1
}

type State = {
	joints: { [string]: Motor6D }?,
	scale: number,
	loco: Track?,
	fadeFrom: Track?,
	fade: number,
	moving: boolean,
	action: Track?,
	nonce: any,
	hitNonce: any,
	dead: boolean,
	frozenUntil: number,
	lastPosition: Vector3?,
	speed: number,
	floor: BasePart?,
	floorCheckAt: number,
	skip: number,
	giant: boolean,
}

local decodedCache: { [string]: Decoded | false } = {}
local states: { [Model]: State } = setmetatable({}, { __mode = "k" }) :: any
local flashes = 0

local function decode(name: string?): Decoded?
	if not name then
		return nil
	end
	local cached = decodedCache[name]
	if cached ~= nil then
		return if cached then cached :: Decoded else nil
	end
	local clip = NpcClips[name]
	if not clip then
		decodedCache[name] = false
		return nil
	end
	local joints: { [string]: { CFrame } } = {}
	local frames = 1
	for joint, track in clip.Joints do
		local stride = track.S :: number
		local data = track.F :: { number }
		local list: { CFrame } = {}
		local count = #data // stride
		for i = 0, count - 1 do
			local b = i * stride
			if stride == 7 then
				list[i + 1] = CFrame.new(
					data[b + 1],
					data[b + 2],
					data[b + 3],
					data[b + 4],
					data[b + 5],
					data[b + 6],
					data[b + 7]
				)
			else
				list[i + 1] = CFrame.new(0, 0, 0, data[b + 1], data[b + 2], data[b + 3], data[b + 4])
			end
		end
		joints[joint] = list
		frames = math.max(frames, count)
	end
	local decoded: Decoded = {
		name = name,
		fps = clip.Fps,
		loop = clip.Loop,
		length = clip.Length,
		frames = frames,
		stride = clip.Stride,
		hit = clip.Markers.hit,
		joints = joints,
	}
	decodedCache[name] = decoded
	return decoded
end

local function sample(track: Track, joint: string): CFrame?
	local list = track.clip.joints[joint]
	if not list then
		return nil
	end
	local count = #list
	if count == 1 then
		return list[1]
	end
	local f = track.t * track.clip.fps
	if track.clip.loop then
		f = f % (count - 1) -- the last frame repeats the first
	else
		f = math.clamp(f, 0, count - 1)
	end
	local i = math.floor(f)
	local a = list[i + 1]
	local b = list[math.min(i + 2, count)]
	return a:Lerp(b, f - i)
end

local function newTrack(clip: Decoded, t: number, speed: number, weight: number): Track
	return {
		clip = clip,
		t = t,
		speed = speed,
		weight = weight,
		maxWeight = 1,
		hold = false,
		fadingOut = false,
		stretchUntil = nil,
	}
end

local function findJoints(model: Model): { [string]: Motor6D }?
	local found: { [string]: Motor6D } = {}
	local count = 0
	for _, name in JOINT_NAMES do
		local parent = if name == "RootJoint"
			then model:FindFirstChild("HumanoidRootPart")
			else model:FindFirstChild("Torso")
		local joint = parent and parent:FindFirstChild(name)
		if joint and joint:IsA("Motor6D") then
			found[name] = joint
			count += 1
		end
	end
	return if count > 0 then found else nil
end

local function flash(model: Model)
	if flashes >= MAX_FLASHES then
		return
	end
	flashes += 1
	local highlight = Instance.new("Highlight")
	highlight.FillColor = Color3.new(1, 1, 1)
	highlight.FillTransparency = 0.35
	highlight.OutlineTransparency = 1
	highlight.DepthMode = Enum.HighlightDepthMode.Occluded
	highlight.Adornee = model
	highlight.Parent = model
	task.delay(FLASH_TIME, function()
		highlight:Destroy()
		flashes -= 1
	end)
end

-- Starts a server-triggered action so its hit marker lands at `hitAt` (server time).
local function startAction(state: State, clip: Decoded, hitAt: number?, serverNow: number)
	local hit = clip.hit or 0
	local remaining = if hitAt then hitAt - serverNow else 0
	local track
	if remaining > 0.06 and hit > 0 then
		-- Stretch (or squeeze) the wind-up to the server's telegraph, then play the rest at normal speed.
		track = newTrack(clip, 0, math.clamp(hit / remaining, 0.3, 2.5), 0)
		track.stretchUntil = hit
	else
		-- The hit is happening now (or already happened): start just before contact.
		track = newTrack(clip, math.max(0, hit - math.max(0.08, -remaining)), 1, 0)
	end
	state.action = track
end

local function horizontalSpeed(state: State, model: Model, root: BasePart, dt: number, now: number): number
	-- Ground speed relative to whatever the NPC stands on (a moving train car counts as ground).
	local velocity = root.AssemblyLinearVelocity
	if root.Anchored then
		local last = state.lastPosition
		velocity = if last and dt > 0 then (root.Position - last) / dt else Vector3.zero
	end
	state.lastPosition = root.Position
	if now >= state.floorCheckAt then
		state.floorCheckAt = now + 0.25
		local params = RaycastParams.new()
		params.FilterType = Enum.RaycastFilterType.Exclude
		params.FilterDescendantsInstances = { model }
		local result = workspace:Raycast(root.Position, Vector3.new(0, -8 * state.scale, 0), params)
		local floor: BasePart? = if result then result.Instance else nil
		-- Train cars are anchored and carry the train's velocity on their chassis (TrainController).
		if floor and floor.AssemblyLinearVelocity.Magnitude < 0.01 then
			local car = floor:FindFirstAncestorOfClass("Model")
			local chassis = car and car.PrimaryPart
			if chassis and chassis.AssemblyLinearVelocity.Magnitude >= 0.01 then
				floor = chassis
			end
		end
		state.floor = floor
	end
	local floor = state.floor
	if floor and floor.Parent then
		velocity -= floor.AssemblyLinearVelocity
	end
	local flat = Vector3.new(velocity.X, 0, velocity.Z).Magnitude
	state.speed += (flat - state.speed) * math.clamp(dt * 8, 0, 1)
	return state.speed
end

local function chooseLoco(
	state: State,
	model: Model,
	set: NpcAnimSets.AnimSet,
	speed: number
): (Decoded?, number)
	if model:GetAttribute("Stunned") then
		return decode("Stunned"), 1
	end
	if model:GetAttribute("Celebrating") and set.Cheer then
		return decode(set.Cheer), 1
	end
	if model:GetAttribute("Waving") and set.Wave then
		return decode(set.Wave), 1
	end
	-- Hysteresis so an NPC easing to a stop doesn't flicker between loops.
	if state.moving then
		state.moving = speed > 0.8
	else
		state.moving = speed > 1.6
	end
	if state.moving then
		local clip = decode(set.Move)
		if clip and clip.stride then
			local natural = clip.stride * state.scale / clip.length -- studs per second at rate 1
			return clip, math.clamp(speed / natural, 0.55, 2.2)
		end
		return clip, 1
	end
	return decode(set.Idle), 1
end

local function stomp(model: Model, position: Vector3, strength: number)
	for _, listener in NpcAnimator.StompListeners do
		task.spawn(listener, model, position, strength)
	end
end

local function step(model: Model, state: State, dt: number, now: number, serverNow: number)
	local root = model.PrimaryPart
	if not root then
		return
	end
	local joints = state.joints or findJoints(model)
	state.joints = joints
	if not joints then
		return
	end
	local set = NpcAnimSets.Get(model:GetAttribute("AnimSet") :: string?)

	-- Damage feedback.
	local hitNonce = model:GetAttribute("HitNonce")
	if hitNonce ~= state.hitNonce then
		if not state.dead then
			flash(model)
			state.frozenUntil = now + HITSTOP
			local current = state.action
			local flinchName = set.Flinch or "Flinch"
			if not current or current.clip.name == flinchName or current.fadingOut then
				local flinch = decode(flinchName)
				if flinch then
					local track = newTrack(flinch, 0, 1, 0)
					track.maxWeight = 0.65
					state.action = track
				end
			end
		end
		state.hitNonce = hitNonce
	end

	-- Server-triggered actions; death overrides everything and holds.
	if model:GetAttribute("Dead") and not state.dead then
		state.dead = true
		local death = decode(set.Death or "Death")
		if death then
			local track = newTrack(death, 0, 1, 0)
			track.hold = true
			state.action = track
		end
	end
	local nonce = model:GetAttribute("AnimNonce")
	if nonce ~= state.nonce then
		state.nonce = nonce
		if not state.dead then
			local clip = decode(model:GetAttribute("AnimAction") :: string?)
			if clip then
				startAction(state, clip, model:GetAttribute("AnimHitAt") :: number?, serverNow)
			end
		end
	end

	-- Locomotion.
	local speed = horizontalSpeed(state, model, root, dt, now)
	local locoClip, rate = chooseLoco(state, model, set, speed)
	local loco = state.loco
	if locoClip and (not loco or loco.clip ~= locoClip) then
		state.fadeFrom = loco
		state.fade = 0
		local track = newTrack(locoClip, 0, rate, 1)
		if loco and loco.clip.loop and locoClip.loop then
			-- Keep the gait phase across a switch so feet don't jump.
			track.t = (loco.t / loco.clip.length) * locoClip.length
		end
		state.loco = track
		loco = track
	elseif loco then
		loco.speed = rate
	end

	-- Snow Globe: frozen solid, the pose stops and the body takes an icy tint until it thaws.
	local iced = model:GetAttribute("Frozen") == true
	local tint = model:FindFirstChild("FrozenTint")
	if iced and not tint then
		local highlight = Instance.new("Highlight")
		highlight.Name = "FrozenTint"
		highlight.FillColor = Color3.fromRGB(170, 225, 255)
		highlight.FillTransparency = 0.25
		highlight.OutlineColor = Color3.fromRGB(235, 250, 255)
		highlight.DepthMode = Enum.HighlightDepthMode.Occluded
		highlight.Adornee = model
		highlight.Parent = model
	elseif not iced and tint then
		tint:Destroy()
	end
	local frozen = iced or now < state.frozenUntil
	local advance = if frozen then 0 else dt
	if loco then
		local before = loco.t
		loco.t += advance * loco.speed
		-- Footfalls: the gait's right foot lands at phase 0.25, the left at 0.75.
		if state.giant and state.moving and loco.clip.stride then
			local length = loco.clip.length
			local p0, p1 = (before / length) % 1, (loco.t / length) % 1
			for _, contact in { 0.25, 0.75 } do
				local crossed = if p1 >= p0
					then p0 < contact and p1 >= contact
					else p0 < contact or p1 >= contact
				if crossed then
					local side = if contact < 0.5 then 1 else -1
					local foot = root.CFrame * CFrame.new(side * 0.5 * state.scale, -3 * state.scale, 0)
					stomp(model, foot.Position, math.min(1, state.scale / 4) * 0.35)
				end
			end
		end
	end
	local from = state.fadeFrom
	if from then
		from.t += advance * from.speed
		state.fade += dt / LOCO_FADE
		if state.fade >= 1 then
			state.fadeFrom = nil
			from = nil
		end
	end
	local action = state.action
	if action then
		local before = action.t
		action.t += advance * action.speed
		local hit = action.clip.hit
		if
			state.giant
			and hit
			and before < hit
			and action.t >= hit
			and action.clip.name ~= (set.Flinch or "Flinch")
		then
			local ground = root.CFrame * CFrame.new(0, -3 * state.scale, -2 * state.scale)
			stomp(model, ground.Position, 0.8)
		end
		if action.stretchUntil and action.t >= action.stretchUntil then
			action.speed = 1
			action.stretchUntil = nil
		end
		if action.hold then
			action.weight = math.min(action.maxWeight, action.weight + dt / ACTION_FADE_IN)
			action.t = math.min(action.t, action.clip.length)
		elseif action.t >= action.clip.length - ACTION_FADE_OUT then
			action.fadingOut = true
			action.weight -= dt / ACTION_FADE_OUT
			if action.weight <= 0 or action.t >= action.clip.length then
				state.action = nil
				action = nil
			end
		else
			action.weight = math.min(action.maxWeight, action.weight + dt / ACTION_FADE_IN)
		end
	end

	-- Compose and write.
	local scale = state.scale
	for name, joint in joints :: { [string]: Motor6D } do
		local pose = if loco then sample(loco, name) else nil
		if from then
			local old = sample(from, name)
			if old then
				pose = old:Lerp(pose or CFrame.identity, math.clamp(state.fade, 0, 1))
			end
		end
		local base = pose or CFrame.identity
		if action and action.weight > 0 then
			local over = sample(action, name)
			if over then
				base = base:Lerp(over, math.clamp(action.weight, 0, 1))
			end
		end
		joint.Transform = CFrame.new(base.Position * scale) * base.Rotation
	end
end

-- Animates the given NPC models near the camera. Call once per rendered frame.
function NpcAnimator.StepModels(models: { any }, dt: number, cameraPosition: Vector3, serverNow: number)
	local now = os.clock()
	for _, model in models do
		if not model:IsA("Model") then
			continue
		end
		local root = model.PrimaryPart
		if not root or model:GetAttribute("TemplateNpc") then
			continue -- generated R15 avatars animate themselves (NpcTemplates plays their idle)
		end
		local distance = (root.Position - cameraPosition).Magnitude
		if distance > MAX_DISTANCE then
			continue
		end
		local state = states[model]
		if not state then
			local scale = model:GetAttribute("RigScale")
			state = {
				joints = nil,
				scale = if type(scale) == "number" then scale else 1,
				loco = nil,
				fadeFrom = nil,
				fade = 1,
				moving = false,
				action = nil,
				-- Actions and hits already on the model when it streams in are history, not news.
				nonce = model:GetAttribute("AnimNonce"),
				hitNonce = model:GetAttribute("HitNonce"),
				dead = false,
				frozenUntil = 0,
				lastPosition = nil,
				speed = 0,
				floor = nil,
				floorCheckAt = 0,
				skip = 0,
				giant = model:GetAttribute("IsBoss") == true
					and type(scale) == "number"
					and scale >= GIANT_SCALE,
			}
			states[model] = state
		end
		-- Far NPCs update at a third of the frame rate.
		local s = state :: State
		if distance > FULL_RATE_DISTANCE then
			s.skip += dt
			if s.skip < 0.05 then
				continue
			end
			step(model, s, s.skip, now, serverNow)
			s.skip = 0
		else
			step(model, s, dt, now, serverNow)
		end
	end
end

-- Animates every NPC model in `folder` near the camera. Call once per rendered frame.
function NpcAnimator.Step(folder: Instance?, dt: number, cameraPosition: Vector3, serverNow: number)
	if folder then
		NpcAnimator.StepModels(folder:GetChildren(), dt, cameraPosition, serverNow)
	end
end

return NpcAnimator
