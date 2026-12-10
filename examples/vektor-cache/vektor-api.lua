---@meta

--- Vektor configuration API
--- This file provides type annotations for LSP support only.
--- It is never executed — the real `user` function is implemented
--- natively in Zig and registered into the Lua state at runtime.

---@class vektor.UserConfig
---@field name string User's login name (required)
---@field shell string Login shell, e.g. "zsh", "bash", "fish" (required)
---@field groups string[] Supplementary group names, e.g. { "wheel", "audio" } (required)

--- Declare a system user.
---@param config vektor.UserConfig
---@return boolean success
function user(config) end

---@alias vektor.InitSystem
---| "dinit"
---| "openrc"
---| "runit"
---| "s6"

--- Set the init system to use.
---@param name vektor.InitSystem
function init_system(name) end
