-- Minimal test helper for the off-device specs (no external dependencies).
local M = { passed = 0, failed = 0 }

local function show(v)
    if type(v) == "string" then return string.format("%q", v) end
    return tostring(v)
end

function M.eq(actual, expected, msg)
    if actual ~= expected then
        error((msg and (msg .. ": ") or "") .. "expected " .. show(expected) .. ", got " .. show(actual), 2)
    end
end

function M.test(name, fn)
    local ok, err = pcall(fn)
    if ok then
        M.passed = M.passed + 1
        print("  ok   " .. name)
    else
        M.failed = M.failed + 1
        print("  FAIL " .. name .. "\n       " .. tostring(err))
    end
end

return M
