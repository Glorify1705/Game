-- Keep the UI in screen coordinates and use a single reversible transform
-- for every board layer and pointer hit test.
local Layout = { width = 4032, height = 2304, centerX = 2016, centerY = 1152 }
local current, extent = nil, 20
local zoom, cx, cy = 1, Layout.centerX, Layout.centerY

local vx, vy, zoom_speed = 0, 0, 0
local target_zoom, tactical_zoom = 2, 2
local tracked_tile, following, anchor_x, anchor_y
local PAN_SPEED, PAN_RESPONSE, COAST = 850, 12, 8
local FOLLOW_RESPONSE, ZOOM_RESPONSE = 16, 18

function Layout.set_arena(arena)
	extent = arena.size
	vx, vy, zoom_speed = 0, 0, 0
	tracked_tile, following, anchor_x, anchor_y = nil, false, nil, nil
	target_zoom, tactical_zoom = 2, 2
	zoom, cx, cy = 2, Layout.centerX, Layout.centerY
	current = nil
end

local function clamp(v, a, b)
	return math.max(a, math.min(b, v))
end

local function bounds(w, h, ui, scale)
	return math.max(0, 64 * extent + 20 - w / (2 * scale)),
		math.max(0, 32 * extent + 114 - (h - 200 * ui) / (2 * scale))
end

function Layout.current()
	local w, h = G.window.dimensions()
	if current and w == current.width and h == current.height then
		return current
	end
	local ui = math.min(w / 1280, h / 800)
	local scale = math.min(w / (128 * extent + 40), (h - 200 * ui) / (64 * extent + 228)) * zoom
	local dx, dy = bounds(w, h, ui, scale)
	local x = clamp(cx, Layout.centerX - dx, Layout.centerX + dx)
	local y = clamp(cy, Layout.centerY - dy, Layout.centerY + dy)
	if x ~= cx then
		vx = 0
	end
	if y ~= cy then
		vy = 0
	end
	cx, cy = x, y
	current = {
		width = w,
		height = h,
		ui = ui,
		margin = (w - 1280 * ui) / 2,
		footer = h - 800 * ui,
		board = scale,
		left = w / 2 - cx * scale,
		top = h / 2 - cy * scale,
		sky = math.max(w / 1280, (h - 104 * ui) / 696),
		zoom = zoom,
	}
	return current
end

function Layout.board_point(x, y)
	local l = Layout.current()
	return (x - l.left) / l.board, (y - l.top) / l.board
end

function Layout.footer_point(x, y)
	local l = Layout.current()
	return (x - l.margin) / l.ui, (y - l.footer) / l.ui
end

local function follow()
	following = true
	anchor_x, anchor_y = nil, nil
end

-- A shop purchase or the end of a walk can refresh the move list on the
-- same tile. Don't undo a manual camera adjustment in either case.
function Layout.focus(tile, immediate)
	if tile == tracked_tile and not immediate then
		return
	end
	tracked_tile = tile
	follow()
	if immediate then
		cx, cy = tile.x, tile.y - 32
		current = nil
	end
end

-- Exact critically damped spring for a stationary target. Keep velocity across
-- repeated wheel ticks and focus changes so they don't restart the easing.
local function spring(value, velocity, target, rate, dt)
	local delta = value - target
	local k = velocity + rate * delta
	local decay = math.exp(-rate * dt)
	local offset = (delta + k * dt) * decay
	local speed = (velocity - rate * k * dt) * decay
	if math.abs(offset) < 0.00001 and math.abs(speed) < 0.0001 then
		return target, 0
	end
	return target + offset, speed
end

-- Integrate velocity analytically so the glide distance is independent of FPS.
local function pan(value, velocity, target, dt)
	local rate = target == 0 and COAST or PAN_RESPONSE
	local decay = math.exp(-rate * dt)
	local speed = target + (velocity - target) * decay
	if math.abs(speed) < 0.05 then
		speed = 0
	end
	return value + target * dt + (velocity - target) * (1 - decay) / rate, speed
end

local function axis(a, b)
	return (G.input.is_key_down(a) and 1 or 0) - (G.input.is_key_down(b) and 1 or 0)
end

function Layout.update(dt, unit_x, unit_y)
	local input = G.input
	local l = Layout.current()
	if input.is_key_pressed("f") then
		if target_zoom == 1 then
			target_zoom = tactical_zoom
		else
			tactical_zoom, target_zoom = target_zoom, 1
		end
		follow()
	elseif input.is_key_pressed("c") then
		follow()
	end
	local _, wheel = input.mouse_wheel()
	if wheel ~= 0 then
		local next_zoom = clamp(target_zoom * 1.2 ^ wheel, 1, 4)
		if next_zoom ~= target_zoom then
			if next_zoom == 1 then
				tactical_zoom = target_zoom
			end
			target_zoom = next_zoom
			-- Store the wheel position relative to the viewport, independently of
			-- subsequent mouse movement. A deliberate zoom takes over from tracking.
			local x, y = input.mouse_position()
			anchor_x, anchor_y = x / l.width - 0.5, y / l.height - 0.5
			following = false
			vx, vy = 0, 0
		end
	end
	local x, y = axis("right", "left"), axis("down", "up")
	if following and (x ~= 0 or y ~= 0) then
		-- Take over even during a long automatic camera move.
		local limit = PAN_SPEED * l.ui / l.board
		local factor = limit / math.max(limit, math.sqrt(vx * vx + vy * vy))
		vx, vy = vx * factor, vy * factor
		following = false
	end
	if
		not following
		and x == 0
		and y == 0
		and vx == 0
		and vy == 0
		and zoom == target_zoom
		and zoom_speed == 0
	then
		return
	end

	-- Interpolate magnification in log space for equal-feeling zoom in and out.
	local old_x, old_y = cx, cy
	local scale = l.board
	if zoom ~= target_zoom or zoom_speed ~= 0 then
		local goal = math.log(target_zoom)
		local z
		z, zoom_speed = spring(math.log(zoom), zoom_speed, goal, ZOOM_RESPONSE, dt)
		local next_zoom = z == goal and target_zoom or clamp(math.exp(z), 1, 4)
		if next_zoom == 1 or next_zoom == 4 then
			zoom_speed = 0
		end
		scale = l.board * next_zoom / zoom
		zoom = next_zoom
		if anchor_x then
			local change = 1 / l.board - 1 / scale
			cx = cx + anchor_x * l.width * change
			cy = cy + anchor_y * l.height * change
		end
	end

	if following then
		local dx, dy = bounds(l.width, l.height, l.ui, scale)
		local tx = clamp(unit_x, Layout.centerX - dx, Layout.centerX + dx)
		local ty = clamp(unit_y - 32, Layout.centerY - dy, Layout.centerY + dy)
		cx, vx = spring(cx, vx, tx, FOLLOW_RESPONSE, dt)
		cy, vy = spring(cy, vy, ty, FOLLOW_RESPONSE, dt)
	else
		local speed = PAN_SPEED * l.ui / (scale * math.max(1, math.sqrt(x * x + y * y)))
		cx, vx = pan(cx, vx, x * speed, dt)
		cy, vy = pan(cy, vy, y * speed, dt)
	end
	if cx ~= old_x or cy ~= old_y or zoom ~= l.zoom then
		current = nil
	end
end
return Layout
