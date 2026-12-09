-- Tests for Sources.lua, outside the game. Run: busted (from the repository).

local function load()
    local ns = {}
    assert(loadfile("Logic.lua"))("GuildPins", ns)
    assert(loadfile("Sources.lua"))("GuildPins", ns)
    return ns.Sources
end

local Sources = load()

describe("sources", function()
    it("finds each source by its prefix", function()
        assert.are.equal(Sources.native, Sources.byPrefix["DUIGuildPins"])
        assert.are.equal(Sources.guildon, Sources.byPrefix.Guildon)
        assert.is_nil(Sources.native.setting)
        assert.are.equal("others", Sources.guildon.setting)
        assert.are.equal(Sources.openmap, Sources.byPrefix.OpenMapLoc)
        assert.are.equal("others", Sources.openmap.setting)
        assert.is_true(Sources.native.rank < Sources.guildon.rank)
    end)

    it("reads Guild Pins' own messages as before", function()
        local kind, p = Sources.native.parse("P1;1429;0.5;0.25;MAGE;10")
        assert.are.equal("P", kind)
        assert.are.equal(1429, p.mapID)
        assert.are.equal("Q", (Sources.native.parse("Q1")))
    end)
end)

describe("Guildon messages", function()
    local parse = Sources.guildon.parse

    it("reads a position", function()
        local kind, p = parse("P:1429:4123:6000:42:2:0")
        assert.are.equal("P", kind)
        assert.are.same({ mapID = 1429, x = 0.4123, y = 0.6, class = "PALADIN", level = 42, dead = false }, p)
    end)

    it("reads older positions without a layer, and later ones with more fields", function()
        assert.are.equal("P", (parse("P:1429:1:2:60:3")))
        local kind, p = parse("P:1429:1:2:60:3:2:5:7")
        assert.are.equal("P", kind)
        assert.are.equal("HUNTER", p.class)
    end)

    it("takes the dot off on P:0", function()
        assert.are.equal("L", (parse("P:0")))
    end)

    it("leaves an unknown class or level out", function()
        local _, p = parse("P:1429:1:2:0:99")
        assert.is_nil(p.class)
        assert.is_nil(p.level)
    end)

    it("ignores everything else", function()
        for _, text in ipairs({ "W:", "W:m:1429:1:2", "H:0.13.8", "P:1429:10001:5:1:1", "P:0:1:1:1:1",
            "P:abc", "", "P:1429:1:2" }) do
            assert.is_nil(parse(text), text)
        end
        assert.is_nil(parse(("x"):rep(300)))
    end)
end)

describe("OpenMap messages", function()
    local parse = Sources.openmap.parse

    it("reads a position", function()
        local kind, p = parse("L1\t1429\t0.4123\t0.6000\tMAGE\t42")
        assert.are.equal("P", kind)
        assert.are.same({ mapID = 1429, x = 0.4123, y = 0.6, class = "MAGE", level = 42, dead = false }, p)
    end)

    it("leaves out an empty class or a zero level", function()
        local kind, p = parse("L1\t1429\t0.1\t0.2\t\t0")
        assert.are.equal("P", kind)
        assert.is_nil(p.class)
        assert.is_nil(p.level)
    end)

    it("takes the dot off on L0", function()
        assert.are.equal("L", (parse("L0")))
    end)

    it("writes positions the way OpenMap does, and reads them back", function()
        local om = Sources.openmap
        local text = om.format(1429, 0.41234, 0.6, "MAGE", 42)
        assert.are.equal("L1\t1429\t0.4123\t0.6000\tMAGE\t42", text)
        local kind, p = parse(text)
        assert.are.equal("P", kind)
        assert.are.same({ mapID = 1429, x = 0.4123, y = 0.6, class = "MAGE", level = 42, dead = false }, p)
        assert.are.equal("L1\t1429\t0.5000\t0.5000\t\t0", om.format(1429, 0.5, 0.5, nil, nil))
        assert.are.equal("L", (parse(om.leave)))
        assert.are.equal("shareOpenMap", om.share)
    end)

    it("is the only other source Guild Pins speaks", function()
        assert.is_nil(Sources.guildon.format)
        assert.is_nil(Sources.native.share)
    end)

    it("ignores hellos, versions and junk", function()
        for _, text in ipairs({ "H1", "H2\t0.9.0\tforever", "V1\t0.9.0\tforever", "L1\t1429\t1.5\t0.2\tMAGE\t1",
            "L1\t0\t0.1\t0.2\tMAGE\t1", "L1 1429 0.1 0.2 MAGE 1", "L1\t1429\t0.1", "" }) do
            assert.is_nil(parse(text), text)
        end
    end)
end)
