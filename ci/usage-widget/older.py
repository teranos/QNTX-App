"""「[Opus 5.6] Takes out of a copy of Axioma.swift what an Xcode older than 27 does not know.」"""
import sys

ASKS = "@Environment(\\.isDynamicIslandLimitedInWidth) private var limited"
said = open(sys.argv[1]).read()
if said.count(ASKS) != 1:
    sys.exit("Axioma.swift does not ask once whether the Dynamic Island is limited in width")
open(sys.argv[1], "w").write(said.replace(ASKS, "private let limited = false"))
