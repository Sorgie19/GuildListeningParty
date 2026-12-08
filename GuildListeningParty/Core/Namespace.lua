-- Guild Listening Party: shared addon namespace and module registry.
--
-- Every file receives the same private table as its second vararg. Nothing
-- else in the addon creates globals except the SavedVariables table, the
-- slash command registration and the small public table defined in
-- Core/Bootstrap.lua.

local ADDON_NAME, ns = ...

ns.ADDON_NAME = ADDON_NAME or "GuildListeningParty"

-- Fallback used when the TOC metadata cannot be read. tests/test_packaging.lua
-- fails if this drifts from "## Version" in the TOC.
ns.VERSION = "0.3.0"

ns.modules = {}
ns.moduleOrder = {}

--- Registers a module or service. Modules are initialised by
--- Core/Bootstrap.lua in registration (TOC) order, which keeps dependencies
--- explicit: a module may only rely on modules loaded before it while a file
--- is being loaded. At run time modules reach each other through GetModule.
function ns:NewModule(name, module)
    assert(type(name) == "string" and name ~= "", "module name required")
    assert(self.modules[name] == nil, "duplicate module: " .. name)
    module = module or {}
    module.name = name
    self.modules[name] = module
    self.moduleOrder[#self.moduleOrder + 1] = name
    return module
end

function ns:GetModule(name)
    return self.modules[name]
end

--- Calls `method` on every registered module that implements it, in
--- registration order (or reverse order for teardown). Errors are isolated so
--- one failing module cannot prevent the others from running.
function ns:ForEachModule(method, reverse, ...)
    local order = self.moduleOrder
    local first, last, step = 1, #order, 1
    if reverse then
        first, last, step = #order, 1, -1
    end
    for i = first, last, step do
        local module = self.modules[order[i]]
        local fn = module and module[method]
        if type(fn) == "function" then
            local ok, err = pcall(fn, module, ...)
            if not ok and self.Logger then
                self.Logger:Error("%s:%s failed: %s", order[i], method, tostring(err))
            end
        end
    end
end
