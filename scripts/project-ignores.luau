--!strict
-- Prints each `globIgnorePaths` entry of default.project.json, one per line. check.sh uses this so strict
-- analysis skips exactly the files the place excludes (their requires cannot resolve in the place's sourcemap).
local fs = require("@lune/fs")
local serde = require("@lune/serde")

local project = serde.decode("json", fs.readFile("default.project.json"))
for _, path in project.globIgnorePaths or {} do
	print(path)
end
