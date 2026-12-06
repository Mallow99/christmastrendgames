--!strict
-- Prints Lua source files absent from the built place's sourcemap, one per line.
-- An explicit Rojo mapping can include a module inside a glob-ignored folder.
local fs = require("@lune/fs")
local serde = require("@lune/serde")

type SourcemapNode = {
	filePaths: { string }?,
	children: { SourcemapNode }?,
}

local included: { [string]: boolean } = {}
local function collect(node: SourcemapNode)
	for _, path in node.filePaths or {} do
		included[path:gsub("\\", "/")] = true
	end
	for _, child in node.children or {} do
		collect(child)
	end
end

local function printExcluded(directory: string)
	local children = fs.readDir(directory)
	table.sort(children)
	for _, name in children do
		local path = directory .. "/" .. name
		if fs.isDir(path) then
			printExcluded(path)
		elseif name:match("%.lua[u]?$") and not included[path] then
			print(path)
		end
	end
end

collect(serde.decode("json", fs.readFile("build/sourcemap.json")) :: SourcemapNode)
printExcluded("src")
