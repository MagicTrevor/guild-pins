-- Tests for Logic.lua, outside the game. Run: busted (from the repository).

local function load()
    local ns = {}
    local chunk = assert(loadfile("Logic.lua"))
    chunk("GuildPins", ns)
    return ns.Logic
end

local Logic = load()
local pi = math.pi

describe("position messages", function()
    it("round-trips every field", function()
        local text = Logic.FormatPosition(1429, 0.41234, 0.6, "PALADIN", 42, "1.0.0", { dead = true })
        assert.are.equal("P1;1429;0.4123;0.6000;PALADIN;42;1.0.0;d", text)
        local kind, p = Logic.Parse(text)
        assert.are.equal("P", kind)
        assert.are.same({ mapID = 1429, x = 0.4123, y = 0.6, class = "PALADIN", level = 42,
            version = "1.0.0", dead = true }, p)
    end)

    it("reads a 0.2 message (no version, no flags)", function()
        local kind, p = Logic.Parse("P1;1429;0.5;0.5;MAGE;30")
        assert.are.equal("P", kind)
        assert.is_nil(p.version)
        assert.is_false(p.dead)
    end)

    it("ignores fields and flags it doesn't know", function()
        local kind, p = Logic.Parse("P1;1429;0.5;0.5;MAGE;30;1.4.0;dzq;extra;more")
        assert.are.equal("P", kind)
        assert.is_true(p.dead)
        assert.are.equal("1.4.0", p.version)
    end)

    it("drops bad values but keeps the position", function()
        local _, p = Logic.Parse("P1;1429;0.5;0.5;mage;300;<script>;")
        assert.is_nil(p.class)
        assert.is_nil(p.level)
        assert.is_nil(p.version)
    end)

    it("refuses malformed positions", function()
        assert.is_nil(Logic.Parse("P1;1429;1.5;0.5;MAGE;30"))   -- off the map
        assert.is_nil(Logic.Parse("P1;1429;-0.1;0.5;MAGE;30"))
        assert.is_nil(Logic.Parse("P1;abc;0.5;0.5;MAGE;30"))
        assert.is_nil(Logic.Parse("P1;12.5;0.5;0.5;MAGE;30"))  -- not a map ID
        assert.is_nil(Logic.Parse("P1;0;0.5;0.5;MAGE;30"))
        assert.is_nil(Logic.Parse("P1;1429"))
        assert.is_nil(Logic.Parse("P2;1429;0.5;0.5;MAGE;30"))  -- another format version
        assert.is_nil(Logic.Parse(""))
        assert.is_nil(Logic.Parse(nil))
        assert.is_nil(Logic.Parse(("P1;1;0.5;0.5;" .. ("A"):rep(300))))
    end)

    it("knows leave and hello, and nothing else", function()
        assert.are.equal("L", Logic.Parse(Logic.FormatLeave()))
        assert.are.equal("Q", Logic.Parse(Logic.FormatHello()))
        assert.is_nil(Logic.Parse("L2"))
        assert.is_nil(Logic.Parse("X1;whatever"))
    end)

    it("fits in one addon message", function()
        local text = Logic.FormatPosition(99999, 1, 1, "DEMONHUNTER", 100, "10.10.10-beta", { dead = true })
        assert.is_true(#text <= 255)
    end)
end)

describe("versions", function()
    it("compares part by part", function()
        assert.is_true(Logic.IsNewer("1.0.1", "1.0.0"))
        assert.is_true(Logic.IsNewer("1.10.0", "1.9.9"))
        assert.is_true(Logic.IsNewer("2", "1.99.99"))
        assert.is_false(Logic.IsNewer("1.0.0", "1.0.0"))
        assert.is_false(Logic.IsNewer("1.0", "1.0.0"))
        assert.is_false(Logic.IsNewer("0.9.9", "1.0.0"))
    end)

    it("tells versions from junk", function()
        assert.is_true(Logic.IsVersion("1.0"))
        assert.is_true(Logic.IsVersion("0.3.0"))
        assert.is_false(Logic.IsVersion("@project-version@"))
        assert.is_false(Logic.IsVersion(nil))
    end)
end)

describe("looks", function()
    it("fades dots after 45 seconds, down to 35%", function()
        assert.are.equal(1, Logic.Freshness(0))
        assert.are.equal(1, Logic.Freshness(45))
        assert.is_true(Logic.Freshness(60) < 1)
        assert.are.equal(0.35, Logic.Freshness(90))
        assert.are.equal(0.35, Logic.Freshness(500))
        -- A source that sends less often fades later.
        assert.are.equal(1, Logic.Freshness(75, 150))
        assert.is_true(Logic.Freshness(100, 150) < 1)
        assert.are.equal(0.35, Logic.Freshness(150, 150))
    end)

    it("keeps badges even and growing", function()
        local last = 0
        for _, count in ipairs({ 1, 2, 3, 5, 6, 9, 10, 50 }) do
            for _, dot in ipairs({ 8, 13, 14, 24 }) do
                assert.are.equal(0, Logic.BadgeSize(dot, count) % 2)
            end
            local size = Logic.BadgeSize(14, count)
            assert.is_true(size >= last)
            last = size
        end
    end)
end)

describe("minimap placement", function()
    local function near(a, b) return math.abs(a - b) < 1e-9 end
    -- A 1000 x 1000 yard map, me in the middle.
    local function offset(x, y, facing) return Logic.MinimapOffset(0.5, 0.5, x, y, 1000, 1000, facing) end

    it("puts east right and north up on a fixed minimap", function()
        local r, u, d = offset(0.6, 0.5)
        assert.is_true(near(r, 100) and near(u, 0) and near(d, 100))
        r, u = offset(0.5, 0.4)   -- smaller y is north
        assert.is_true(near(r, 0) and near(u, 100))
    end)

    it("turns the way I face to the top", function()
        -- Facing west (pi/2): a guildmate to the west is straight up.
        local r, u = offset(0.4, 0.5, pi / 2)
        assert.is_true(near(r, 0) and near(u, 100))
        -- Facing east (3pi/2): someone to the north is on the left.
        r, u = offset(0.5, 0.4, 3 * pi / 2)
        assert.is_true(near(r, -100) and near(u, 0))
        -- Facing north (0): same as a fixed minimap.
        r, u = offset(0.6, 0.5, 0)
        assert.is_true(near(r, 100) and near(u, 0))
    end)

    it("keeps the distance when turning", function()
        local _, _, d1 = offset(0.73, 0.21)
        local _, _, d2 = offset(0.73, 0.21, 1.234)
        assert.is_true(near(d1, d2))
    end)

    it("knows round and square edges", function()
        assert.is_true(Logic.Inside(70, 70, 100, false))
        assert.is_false(Logic.Inside(70, 75, 100, true))   -- the corner of a square, outside a circle
        assert.is_true(Logic.Inside(60, 60, 100, true))
        assert.is_false(Logic.Inside(101, 0, 100, false))
    end)
end)

describe("stacks", function()
    local function pt(x, y) return { sx = x, sy = y } end

    it("keeps apart dots that don't touch", function()
        local stacks = Logic.Stack({ pt(0, 0), pt(20, 0), pt(0, 20) }, 15)
        assert.are.equal(3, #stacks)
    end)

    it("joins dots that would overlap", function()
        local a, b, c = pt(0, 0), pt(5, 5), pt(100, 100)
        local stacks = Logic.Stack({ a, b, c }, 15)
        assert.are.equal(2, #stacks)
        assert.are.same({ a, b }, stacks[1])
    end)

    it("doesn't chain a line of dots into one stack", function()
        local stacks = Logic.Stack({ pt(0, 0), pt(10, 0), pt(20, 0), pt(30, 0) }, 15)
        assert.are.equal(2, #stacks)
    end)
end)

describe("minimap edge", function()
    local function near(a, b) return math.abs(a - b) < 1e-9 end

    it("leaves offsets inside alone", function()
        local r, u = Logic.ToEdge(30, 40, 100, true)
        assert.is_true(near(r, 30) and near(u, 40))
    end)

    it("pulls offsets outside onto a round edge, same direction", function()
        local r, u = Logic.ToEdge(300, 400, 100, true)
        assert.is_true(near(r, 60) and near(u, 80))
    end)

    it("pulls offsets outside onto a square edge", function()
        local r, u = Logic.ToEdge(300, 150, 100, false)
        assert.is_true(near(r, 100) and near(u, 50))
    end)
end)

describe("parsing into a reused table", function()
    it("fills the given table and clears old values", function()
        local out = {}
        Logic.Parse("P1;1;0.5;0.5;MAGE;30;1.0.0;d", out)
        local kind, p = Logic.Parse("P1;2;0.1;0.2", out)
        assert.are.equal("P", kind)
        assert.are.equal(out, p)
        assert.are.equal(2, p.mapID)
        assert.is_nil(p.class)
        assert.is_nil(p.version)
        assert.is_false(p.dead)
    end)
end)

describe("names", function()
    it("keeps the surname and drops a realm", function()
        assert.are.equal("Oalkin Windsetter", Logic.ShortName("Oalkin Windsetter"))
        assert.are.equal("Oalkin Windsetter", Logic.ShortName("Oalkin Windsetter-Realm7PvE"))
        assert.are.equal("Oalkin", Logic.ShortName("Oalkin-Realm"))
        assert.are.equal("Oalkin", Logic.ShortName("Oalkin"))
    end)

    it("gives the first name alone", function()
        assert.are.equal("Oalkin", Logic.FirstName("Oalkin Windsetter"))
        assert.are.equal("Oalkin", Logic.FirstName("Oalkin-Realm"))
        assert.are.equal("Oalkin", Logic.FirstName("Oalkin"))
    end)
end)
