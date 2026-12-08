--!strict

local WeldUtils = {}

function WeldUtils.makeWeldConstraint(part0: BasePart, part1: BasePart): WeldConstraint
	local weld = Instance.new("WeldConstraint")
	weld.Name = "Weld"
	weld.Part0 = part0
	weld.Part1 = part1
	weld.Parent = part0
	return weld
end

function WeldUtils.modelWeld(root: Instance, target: BasePart)
	if root:IsA("BasePart") then
		WeldUtils.makeWeldConstraint(target, root)
	end
	for _, descendant in root:GetDescendants() do
		if descendant:IsA("BasePart") then
			WeldUtils.makeWeldConstraint(descendant, target)
		end
	end
end

function WeldUtils.unanchorModel(root: Instance)
	if root:IsA("BasePart") then
		root.Anchored = false
	end
	for _, descendant in root:GetDescendants() do
		if descendant:IsA("BasePart") then
			descendant.Anchored = false
		end
	end
end

function WeldUtils.applySeatWeldOffset(seatWeld: Weld)
	seatWeld.C0 = CFrame.new(0, -0.5, 0)
		* CFrame.fromEulerAnglesXYZ(-(math.pi / 2), 0, 0)
		* CFrame.Angles(math.rad(13), 0, 0)
end

return table.freeze(WeldUtils)
