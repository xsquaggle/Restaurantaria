--!strict
-- The worn counter as separate pieces, for the restoration: the body, the board, its two
-- screws and the dark shape under the board. The worn counter in the game is one mesh, so the
-- pieces are taken out of THAT mesh as it is (same triangles, same UVs, same pictures): no
-- piece is modelled, moved or reshaped here, and the approved model itself is not changed.
--
-- This is the Studio route (EditableMesh). It works wherever the Mesh / Image APIs do; a live
-- game needs either those APIs switched on for the experience or the same pieces imported
-- once as their own meshes (see the integration note). Which piece is which comes from the
-- paint map's list of the Blender file's loose parts (RestorePaintData.parts): a part is found
-- by its triangle count and where it sits.

local AssetService = game:GetService("AssetService")

local RestoreKit = {}

export type Part = { role: string, tris: number, centre: { number }, size: { number } }
export type Kit = {
	body: MeshPart,
	board: MeshPart?,
	shadow: MeshPart?,
	details: MeshPart?,
	top: MeshPart?,
	screws: { MeshPart },
	pieces: { MeshPart },
	scale: number, -- studs for one metre of the model
	destroy: (Kit) -> (),
	stats: { [string]: number },
}

-- "detail": the hinges, washers, screw holes, the pine shelf lip and the dark panel behind the
-- crooked door. They are not enamel, so they are their own piece and scrubbing never repaints them.
local GROUPS = { body = "body", top = "top", detail = "details", board = "board", board_shadow = "shadow", screw_a = "screw1", screw_b = "screw2" }

-- Metres in the worn mesh's own units: the underside of the wooden top, less a hair. A face wholly
-- above it belongs to the top.
RestoreKit.TOP = 0.2365

-- A MeshPart from a mesh that will not change again. A fixed copy costs the client far less of its
-- room for editable things than the editable mesh does (measured in play, 24 Dec 2026: six editable
-- pieces took 14 of the 19 picture-sized units the client had; fixed, they took none), so the
-- editable mesh is destroyed as soon as the copy exists. Where no copy can be made the mesh goes
-- into `held`, for the caller to destroy with the part.
function RestoreKit.fixed(mesh: EditableMesh, held: { EditableMesh }): MeshPart?
	local content = Content.fromObject(mesh)
	local ok, result, copy = pcall(function()
		return AssetService:CreateDataModelContentAsync(content)
	end)
	local fixed = ok and result == Enum.CreateContentResult.Success
	if fixed then
		content = copy
	end
	local built, part = pcall(function()
		return AssetService:CreateMeshPartAsync(content, { CollisionFidelity = Enum.CollisionFidelity.Box })
	end)
	if fixed or not built or not part then
		mesh:Destroy()
	else
		table.insert(held, mesh)
	end
	return if built then part else nil
end

-- worn: the worn counter as it stands in the room (a MeshPart on an uploaded mesh).
-- parts: the loose parts to tell apart (centre and size in the model's metres).
-- Returns nil when the mesh cannot be read (no Mesh / Image APIs, or out of memory).
-- A new mesh holding the given faces of `source`, moved so that `centre` is its origin, and scaled.
local function copy(source: EditableMesh, list: { number }, centre: Vector3, scale: Vector3): EditableMesh?
	local made, mesh = pcall(function()
		return AssetService:CreateEditableMesh()
	end)
	if not made or not mesh then
		return nil
	end
	local vmap: { [number]: number } = {}
	local nmap: { [number]: number } = {}
	local umap: { [number]: number } = {}
	for _, f in list do
		local vs = source:GetFaceVertices(f)
		local ns = source:GetFaceNormals(f)
		local us = source:GetFaceUVs(f)
		local nv, nn, nu = table.create(3), table.create(3), table.create(3)
		for i = 1, 3 do
			local v = vs[i]
			local id = vmap[v]
			if not id then
				id = mesh:AddVertex((source:GetPosition(v) - centre) * scale)
				vmap[v] = id
			end
			nv[i] = id
			local n = ns[i]
			id = nmap[n]
			if not id then
				id = mesh:AddNormal(source:GetNormal(n) :: Vector3)
				nmap[n] = id
			end
			nn[i] = id
			local u = us[i]
			id = umap[u]
			if not id then
				id = mesh:AddUV(source:GetUV(u) :: Vector2)
				umap[u] = id
			end
			nu[i] = id
		end
		local face = mesh:AddTriangle(nv[1], nv[2], nv[3])
		mesh:SetFaceNormals(face, nn)
		mesh:SetFaceUVs(face, nu)
	end
	return mesh
end
function RestoreKit.split(worn: MeshPart, parts: { Part }): Kit?
	local began = os.clock()
	local ok, source = pcall(function()
		return AssetService:CreateEditableMeshAsync(worn.MeshContent)
	end)
	if not ok or not source then
		warn("[RestoreKit] the worn counter's mesh could not be read: " .. tostring(source))
		return nil
	end
	local scale = worn.Size.X / worn.MeshSize.X
	local faces = source:GetFaces()
	local verts = source:GetVertices()

	-- Loose parts: the importer split vertices at seams, so join them by position first.
	local rep: { [number]: number } = {}
	local parent: { [number]: number } = {}
	local byPlace: { [number]: number } = {}
	local place: { [number]: Vector3 } = {}
	for _, v in verts do
		local p = source:GetPosition(v)
		place[v] = p
		local key = (math.round(p.X * 2000) + 8192) * 268435456 + (math.round(p.Y * 2000) + 8192) * 16384 + (math.round(p.Z * 2000) + 8192)
		local r = byPlace[key]
		if not r then
			byPlace[key] = v
			r = v
			parent[r] = r
		end
		rep[v] = r
	end
	local function find(a: number): number
		while parent[a] ~= a do
			parent[a] = parent[parent[a]]
			a = parent[a]
		end
		return a
	end
	local faceVerts: { [number]: { number } } = {}
	for _, f in faces do
		local vs = source:GetFaceVertices(f)
		faceVerts[f] = vs
		local a = find(rep[vs[1]])
		for i = 2, #vs do
			local b = find(rep[vs[i]])
			if a ~= b then
				parent[b] = a
			end
		end
	end
	type Loose = { faces: { number }, lo: Vector3, hi: Vector3 }
	local loose: { [number]: Loose } = {}
	for _, f in faces do
		local vs = faceVerts[f]
		local r = find(rep[vs[1]])
		local l = loose[r]
		if not l then
			l = { faces = {}, lo = Vector3.one * math.huge, hi = Vector3.one * -math.huge }
			loose[r] = l
		end
		table.insert(l.faces, f)
		for _, v in vs do
			l.lo, l.hi = l.lo:Min(place[v]), l.hi:Max(place[v])
		end
	end

	-- Which group each loose part belongs to. Anything not recognised stays on the body.
	-- The wooden top is its own piece (the widest island, and the highest of those): it stays as it is
	-- when the front is exchanged for the clean one.
	local topOf: Loose? = nil
	for _, l in loose do
		if l.hi.X - l.lo.X > 0.9 * worn.MeshSize.X and (not topOf or l.lo.Y > topOf.lo.Y) then
			topOf = l
		end
	end
	local groups: { [string]: { number } } = { body = {}, top = {}, details = {}, board = {}, shadow = {}, screw1 = {}, screw2 = {} }
	local matched, unmatched = 0, 0
	for _, l in loose do
		local centre, size = (l.lo + l.hi) / 2, l.hi - l.lo
		local role = if l == topOf then "top" else "body"
		local best = 0.004
		for _, p in parts do
			if math.abs(p.tris - #l.faces) <= 4 then
				local d = (centre - Vector3.new(p.centre[1], p.centre[2], p.centre[3])).Magnitude + (size - Vector3.new(p.size[1], p.size[2], p.size[3])).Magnitude
				if d < best then
					best, role = d, p.role
				end
			end
		end
		if best < 0.004 then
			matched += 1
		else
			unmatched += 1
		end
		local group = groups[GROUPS[role] or "body"]
		table.move(l.faces, 1, #l.faces, #group + 1, group)
	end

	-- One new mesh per group, copied triangle for triangle, centred on its own box and in studs.
	local pieces: { MeshPart } = {}
	local meshes: { EditableMesh } = {}
	local function make(name: string, list: { number }): MeshPart?
		if #list == 0 then
			return nil
		end
		local lo, hi = Vector3.one * math.huge, Vector3.one * -math.huge
		for _, f in list do
			for _, v in faceVerts[f] do
				lo, hi = lo:Min(place[v]), hi:Max(place[v])
			end
		end
		local centre = (lo + hi) / 2
		local mesh = copy(source, list, centre, Vector3.one * scale)
		if not mesh then
			return nil
		end
		local part = RestoreKit.fixed(mesh, meshes)
		if not part then
			warn("[RestoreKit] no part for " .. name)
			return nil
		end
		part.Name = "restore_" .. name
		part.Anchored = true
		part.CanCollide = false
		part.CanQuery = false
		part.CanTouch = false
		part.CastShadow = worn.CastShadow
		part.Material = worn.Material
		part.Color = worn.Color
		part.CFrame = worn.CFrame * CFrame.new(centre * scale)
		table.insert(pieces, part)
		return part
	end

	local body = make("body", groups.body)
	if not body then
		source:Destroy()
		for _, p in pieces do
			p:Destroy()
		end
		return nil
	end
	local board = make("board", groups.board)
	local shadow = make("shadow", groups.shadow)
	local details = make("details", groups.details)
	local top = make("top", groups.top)
	local screws: { MeshPart } = {}
	for i, name in { "screw1", "screw2" } do
		local s = make(name, groups[name])
		if s then
			screws[i] = s
		end
	end
	source:Destroy()

	local kit: Kit = {
		body = body,
		board = board,
		shadow = shadow,
		details = details,
		top = top,
		screws = screws,
		pieces = pieces,
		scale = scale,
		destroy = function(self: Kit)
			for _, p in self.pieces do
				p:Destroy()
			end
			table.clear(self.pieces)
			for _, mesh in meshes do
				mesh:Destroy()
			end
			table.clear(meshes)
		end,
		stats = { faces = #faces, matched = matched, unmatched = unmatched, seconds = os.clock() - began, board = #groups.board, shadow = #groups.shadow, screw1 = #groups.screw1, screw2 = #groups.screw2 },
	}
	return kit
end

-- The Studio route's paint map: the same records as RestorePaintData's blob (RestorePaint.build),
-- read from the two meshes as they are in the place instead of from the Blender files. For
-- every triangle of the worn counter the camera can see: its corners in the worn picture, on
-- the counter, and in the clean counter's picture at the nearest point of the clean counter's
-- surface. A cross-check of the packed data, and the proof's source while that data is not in
-- the place. Returns nil when the meshes cannot be read.
-- The approved clean counter without its wooden top, as one fixed piece standing where `like`
-- stands: what the front becomes when the scrub is finished, with the clean model's own faces and
-- maps. The worn top stays until it is wiped. The approved model itself is not touched: the faces
-- come from a copy of its mesh.
function RestoreKit.front(clean: MeshPart, like: MeshPart, held: { EditableMesh }): MeshPart?
	local ok, source = pcall(function()
		return AssetService:CreateEditableMeshAsync(clean.MeshContent)
	end)
	if not ok or not source then
		return nil
	end
	-- A mesh read from an asset cannot lose faces in a running game ("EditableMesh is fixed-size",
	-- found in play, 24 Dec 2026), so the faces that stay are copied into a new one.
	local line = RestoreKit.TOP * clean.MeshSize.Y / like.MeshSize.Y
	local list: { number } = {}
	local lo, hi = Vector3.one * math.huge, Vector3.one * -math.huge
	for _, f in source:GetFaces() do
		local corners = source:GetFaceVertices(f)
		local low = math.huge
		for _, v in corners do
			low = math.min(low, source:GetPosition(v).Y)
		end
		if low < line then
			table.insert(list, f)
			for _, v in corners do
				local p = source:GetPosition(v)
				lo, hi = lo:Min(p), hi:Max(p)
			end
		end
	end
	local centre = (lo + hi) / 2
	local scale = clean.Size / clean.MeshSize
	local mesh = copy(source, list, centre, scale)
	source:Destroy()
	if not mesh then
		return nil
	end
	local part = RestoreKit.fixed(mesh, held)
	if not part then
		return nil
	end
	part.Name = "restore_front"
	part.Anchored = true
	part.CanCollide = false
	part.CanQuery = false
	part.CanTouch = false
	part.CastShadow = clean.CastShadow
	part.Material = clean.Material
	part.Color = clean.Color
	part.CFrame = like.CFrame * CFrame.new(centre * scale)
	RestoreKit.wear(part, clean)
	return part
end
function RestoreKit.paintMap(worn: MeshPart, clean: MeshPart, breathe: (() -> ())?): buffer?
	local ok, wm, cm = pcall(function()
		return AssetService:CreateEditableMeshAsync(worn.MeshContent), AssetService:CreateEditableMeshAsync(clean.MeshContent)
	end)
	if not ok or not wm or not cm then
		return nil
	end
	local faces = wm:GetFaces()
	local out = buffer.create(12 + #faces * 76)
	-- The two meshes were imported at different scales (the worn one in metres, the clean one in
	-- studs; found in play, 24 Dec 2026): a point of the worn mesh is looked up in the clean
	-- mesh's own units.
	local k = clean.MeshSize / worn.MeshSize
	local n = 0
	for i, f in faces do
		if breathe and i % 32 == 0 then
			breathe()
		end
		local vs = wm:GetFaceVertices(f)
		local us = wm:GetFaceUVs(f)
		local corners = { wm:GetPosition(vs[1]), wm:GetPosition(vs[2]), wm:GetPosition(vs[3]) }
		local normal = (corners[2] - corners[1]):Cross(corners[3] - corners[1])
		if normal.Magnitude < 1e-12 then
			continue
		end
		normal = normal.Unit
		local stored = wm:GetNormal(wm:GetFaceNormals(f)[1])
		if stored and stored:Dot(normal) < 0 then
			normal = -normal
		end
		-- Faces turned away from the camera (the counter's back is +Z) or downward are never seen.
		if normal.Z > 0.3 or normal.Y < -0.5 then
			continue
		end
		local centre = (corners[1] + corners[2] + corners[3]) / 3
		local face = cm:FindClosestPointOnSurface(centre * k)
		local qs, qu = cm:GetFaceVertices(face), cm:GetFaceUVs(face)
		local q1 = cm:GetPosition(qs[1])
		local e0, e1 = cm:GetPosition(qs[2]) - q1, cm:GetPosition(qs[3]) - q1
		local c1, c2, c3 = cm:GetUV(qu[1]) :: Vector2, cm:GetUV(qu[2]) :: Vector2, cm:GetUV(qu[3]) :: Vector2
		local d00, d01, d11 = e0:Dot(e0), e0:Dot(e1), e1:Dot(e1)
		local denom = d00 * d11 - d01 * d01
		if denom < 1e-18 then
			continue
		end
		local top = centre.Y > 0.2392 -- the wooden top's slab
		local o = 12 + n * 76
		for i, p in corners do
			local uv = wm:GetUV(us[i]) :: Vector2
			buffer.writef32(out, o + (i - 1) * 8, uv.X)
			buffer.writef32(out, o + (i - 1) * 8 + 4, uv.Y)
			buffer.writef32(out, o + 24 + (i - 1) * 8, p.X)
			buffer.writef32(out, o + 24 + (i - 1) * 8 + 4, if top then p.Z else p.Y)
			-- The clean triangle's own flat mapping, carried out to this corner.
			local e2 = p * k - q1
			local d20, d21 = e2:Dot(e0), e2:Dot(e1)
			local b = (d11 * d20 - d01 * d21) / denom
			local c = (d00 * d21 - d01 * d20) / denom
			local cu = c1 * (1 - b - c) + c2 * b + c3 * c
			buffer.writef32(out, o + 48 + (i - 1) * 8, cu.X)
			buffer.writef32(out, o + 48 + (i - 1) * 8 + 4, cu.Y)
		end
		buffer.writeu32(out, o + 72, if top then 4 else 3)
		n += 1
	end
	buffer.writestring(out, 0, "PPT1")
	buffer.writeu32(out, 4, n)
	buffer.writeu32(out, 8, 1024)
	wm:Destroy()
	cm:Destroy()
	return out
end

-- The worn counter's own look on a piece: the same pictures the approved model wears.
function RestoreKit.wear(piece: MeshPart, like: MeshPart)
	local look = like:FindFirstChildOfClass("SurfaceAppearance")
	if look then
		look:Clone().Parent = piece
	else
		piece.TextureContent = like.TextureContent
	end
end

-- The body's look with its colour picture replaced by one that can be painted on; the other
-- maps (normal, roughness, metalness) stay the approved model's own. Returns the look, or nil
-- when it could not be made (the body then keeps the plain picture as its texture).
-- Gives each of `parts` a look whose colour is `picture`, so painting the picture repaints them,
-- with the model's own bump, roughness and metal maps beside it. Returns why it could not (the
-- parts then wear the plain picture) and the pictures it holds, for the caller to destroy.
function RestoreKit.paintable(parts: { MeshPart }, like: MeshPart, picture: EditableImage): (string?, { EditableImage })
	local kept: { EditableImage } = {}
	local looks: { SurfaceAppearance } = {}
	local function plain(why: string): (string?, { EditableImage })
		for _, made in looks do
			made:Destroy()
		end
		for _, image in kept do
			image:Destroy()
		end
		table.clear(kept)
		for _, part in parts do
			part.TextureContent = Content.fromObject(picture)
		end
		return why, kept
	end
	local look = like:FindFirstChildOfClass("SurfaceAppearance")
	if not look then
		return plain("the model has no surface look")
	end
	-- The engine builds a look only from pictures held in memory (found in play, 24 Dec 2026:
	-- "NormalMap value should be an EditableImage Content"; an asset's own map and a fixed copy
	-- were both refused), so the other maps are read in too. They never change, and a client's
	-- room for such pictures is small, so they are held small: the bump map at 512 a side at
	-- most, the two single-channel maps at 256.
	local maps: { [string]: Content } = { ColorMap = Content.fromObject(picture) }
	local function keep(key: string, content: Content, limit: number)
		if content == Content.none or content.SourceType == Enum.ContentSourceType.None then
			return
		end
		local ok, image = pcall(function()
			return AssetService:CreateEditableImageAsync(content)
		end)
		if not ok or not image then
			return
		end
		local want = math.min(limit, picture.Size.X)
		if image.Size.X > want then
			local small = AssetService:CreateEditableImage({ Size = Vector2.new(want, want) })
			if small then
				local k = want / image.Size.X
				small:DrawImageTransformed(Vector2.new(want / 2, want / 2), Vector2.new(k, k), 0, image, { CombineType = Enum.ImageCombineType.Overwrite })
				image:Destroy()
				image = small
			end
		end
		table.insert(kept, image)
		maps[key] = Content.fromObject(image)
	end
	keep("NormalMap", look.NormalMapContent, 512)
	keep("RoughnessMap", look.RoughnessMapContent, 256)
	keep("MetalnessMap", look.MetalnessMapContent, 256)
	for _, part in parts do
		local ok, made = pcall(function()
			return AssetService:CreateSurfaceAppearanceAsync(maps)
		end)
		if not ok or not made then
			warn("[RestoreKit] no paintable look: " .. tostring(made))
			return plain(tostring(made))
		end
		made.AlphaMode = look.AlphaMode
		made.Parent = part
		table.insert(looks, made)
	end
	return nil, kept
end

return RestoreKit
