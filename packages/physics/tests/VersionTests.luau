--!strict

local Version = require("../../core/src/Shared/Version")

local VersionTests = {}

function VersionTests.register(Harness: any)
	Harness.test(
		"Version: extended SemVer parsing, channel inference, and build metadata",
		function()
			local canary = Version.parse("v0.9.0-canary.20261219.1+b142.a1b2c3d")
			Harness.assertTrue(canary ~= nil, "canary parses")
			if canary ~= nil then
				Harness.assertEqual(canary.major, 0, "canary major")
				Harness.assertEqual(canary.minor, 9, "canary minor")
				Harness.assertEqual(canary.patch, 0, "canary patch")
				Harness.assertEqual(canary.channel, "canary", "canary channel")
				Harness.assertEqual(canary.prerelease, "canary.20261219.1", "canary prerelease")
				Harness.assertEqual(canary.build, "b142.a1b2c3d", "canary build")
			end

			local stable = Version.parse("1.2.3+b99.deadbeef")
			Harness.assertTrue(stable ~= nil, "stable with build parses")
			if stable ~= nil then
				Harness.assertEqual(stable.channel, "stable", "stable channel")
				Harness.assertEqual(stable.prerelease, nil, "stable has no prerelease")
				Harness.assertEqual(stable.build, "b99.deadbeef", "stable build")
			end

			Harness.assertEqual(Version.parse(""), nil, "rejects empty")
			Harness.assertEqual(Version.parse("1.2"), nil, "rejects short version")
			Harness.assertEqual(Version.parse("1.2.3+"), nil, "rejects trailing plus")
			Harness.assertEqual(Version.parse("1.2.3-"), nil, "rejects trailing dash")
			Harness.assertEqual(
				Version.parse("1.2.3-beta..1"),
				nil,
				"rejects empty prerelease segment"
			)
		end
	)

	Harness.test(
		"Version: channel precedence, numeric segments, and ignored build metadata",
		function()
			local ordered = {
				"1.0.0-canary.20261218.1",
				"1.0.0-canary.20261219.1",
				"1.0.0-canary.20261219.2",
				"1.0.0-alpha.1",
				"1.0.0-alpha.2",
				"1.0.0-alpha.10",
				"1.0.0-beta.1",
				"1.0.0-beta.2",
				"1.0.0-beta.10",
				"1.0.0-rc.1",
				"1.0.0-rc.2",
				"1.0.0",
				"1.0.1-canary.20261220.1",
				"2.0.0-alpha.1",
			}
			for i = 1, #ordered - 1 do
				local a = Version.parse(ordered[i])
				local b = Version.parse(ordered[i + 1])
				Harness.assertTrue(
					a ~= nil and b ~= nil,
					"both parse: " .. ordered[i] .. " vs " .. ordered[i + 1]
				)
				if a ~= nil and b ~= nil then
					Harness.assertEqual(
						Version.compare(a, b),
						-1,
						ordered[i] .. " < " .. ordered[i + 1]
					)
					Harness.assertEqual(
						Version.compare(b, a),
						1,
						ordered[i + 1] .. " > " .. ordered[i]
					)
				end
			end

			local b1 = Version.parse("1.0.0-beta.2+b10.aaaaaaa")
			local b2 = Version.parse("1.0.0-beta.2+b99.bbbbbbb")
			Harness.assertTrue(b1 ~= nil and b2 ~= nil, "build metadata versions parse")
			if b1 ~= nil and b2 ~= nil then
				Harness.assertEqual(Version.compare(b1, b2), 0, "build metadata ignored in compare")
			end

			Harness.assertTrue(
				Version.channelRank("canary") < Version.channelRank("alpha"),
				"canary < alpha"
			)
			Harness.assertTrue(
				Version.channelRank("alpha") < Version.channelRank("beta"),
				"alpha < beta"
			)
			Harness.assertTrue(Version.channelRank("beta") < Version.channelRank("rc"), "beta < rc")
			Harness.assertTrue(
				Version.channelRank("rc") < Version.channelRank("stable"),
				"rc < stable"
			)
		end
	)
end

return table.freeze(VersionTests)
