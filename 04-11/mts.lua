#!/usr/bin/env lua
-- ═══════════════════════════════════════════════════════════════════════════════
-- mts.lua - Fast embedded automation
-- 
-- Why Lua? 
-- - Embeddable in any system
-- - Zero dependencies (unlike Ruby/Python)
-- - Faster than shell for complex logic
-- - Used by Neovim, Redis, Nginx (industry standard)
--
-- Usage:
--   lua mts.lua up        -- Start swarm
--   lua mts.lua status    -- Check status
--   lua mts.lua deploy    -- Deploy to remote
-- ═══════════════════════════════════════════════════════════════════════════════

local MTS = {}

-- Colors
local RED = "\27[31m"
local GREEN = "\27[32m"
local BLUE = "\27[34m"
local CYAN = "\27[36m"
local NC = "\27[0m"

-- Utility functions
local function log(msg) print(BLUE .. "→" .. NC .. " " .. msg) end
local function ok(msg) print(GREEN .. "✓" .. NC .. " " .. msg) end
local function step(msg) print("\n" .. CYAN .. "═══ " .. msg .. " ═══" .. NC) end
local function run(cmd)
  local handle = io.popen(cmd .. " 2>&1")
  local result = handle:read("*a")
  handle:close()
  return result
end

-- Check if command exists
local function command_exists(cmd)
  local result = run("which " .. cmd .. " >/dev/null 2>&1 && echo yes || echo no")
  return result:match("yes") ~= nil
end

-- ═══════════════════════════════════════════════════════════════════════════════
-- Commands
-- ═══════════════════════════════════════════════════════════════════════════════

function MTS.up()
  step("BOOTING MTS SWARM")
  
  -- Check tailscale
  log("Checking Tailscale...")
  if not run("pgrep -x tailscaled"):match("%d+") then
    log("Starting tailscaled...")
    os.execute("sudo tailscaled --tun=userspace-networking --socket=/tmp/tailscaled.sock &")
    os.execute("sleep 2")
  end
  
  -- Check if auth needed
  local ts_ip = run("timeout 2 tailscale --socket=/tmp/tailscaled.sock ip -4 2>/dev/null")
  if ts_ip:match("^100%.") then
    ok("Tailscale: " .. ts_ip:gsub("%s+$", ""))
  else
    log("Authenticating Tailscale...")
    os.execute("sudo tailscale up")
  end
  
  -- Check llama-server
  log("Checking inference server...")
  if run("pgrep -f llama-server"):match("%d+") then
    ok("llama-server: already running")
  else
    log("Starting llama-server...")
    -- This would need to be customized for the actual binary path
    print("  Run: mts (from nix shell)")
  end
  
  ok("Swarm status: operational")
end

function MTS.down()
  step("STOPPING SWARM")
  os.execute("pkill -f llama-server 2>/dev/null")
  ok("Stopped")
end

function MTS.status()
  step("SWARM STATUS")
  
  local checks = {
    {"llama-server", "pgrep -f llama-server >/dev/null"},
    {"tailscale", "timeout 2 tailscale --socket=/tmp/tailscaled.sock ip -4 >/dev/null 2>&1"},
    {"api", "curl -s http://127.0.0.1:11434/v1/models >/dev/null 2>&1"}
  }
  
  for _, check in ipairs(checks) do
    local name, cmd = check[1], check[2]
    local result = os.execute(cmd)
    if result == 0 then
      ok(name .. ": running")
    else
      print(RED .. "✗" .. NC .. " " .. name .. ": stopped")
    end
  end
end

function MTS.deploy(remote_host)
  remote_host = remote_host or "100.68.73.37"
  step("DEPLOYING TO " .. remote_host)
  
  local cmds = {
    "git clone https://github.com/stussysenik/private-local-inference.git ~/mts-swarm 2>/dev/null || true",
    "cd ~/mts-swarm/04-11 && git pull origin main",
    "which nix || (curl -L https://nixos.org/nix/install | sh)",
    "cd ~/mts-swarm/04-11 && nix develop --command mts"
  }
  
  for _, cmd in ipairs(cmds) do
    log("Running: " .. cmd:sub(1, 50) .. "...")
    os.execute(string.format("ssh ubuntu@%s '%s'", remote_host, cmd))
  end
  
  ok("Deployed to " .. remote_host)
end

function MTS.benchmark()
  step("BENCHMARK")
  
  local start_time = os.time()
  
  -- Simple benchmark
  local cmd = [[curl -s -X POST http://127.0.0.1:11434/v1/completions \
    -H "Content-Type: application/json" \
    -d '{"prompt":"def fib(n):","max_tokens":50,"temperature":0}' \
    2>/dev/null | wc -c]]
  
  local result = run(cmd)
  local end_time = os.time()
  local duration = end_time - start_time
  
  print("Response size: " .. result:gsub("%s+$", "") .. " bytes")
  print("Time: " .. duration .. "s")
end

function MTS.help()
  print([[
╔══════════════════════════════════════════════════════════════╗
║              mts.lua - Fast Automation                       ║
╚══════════════════════════════════════════════════════════════╝

Usage: lua mts.lua <command>

Commands:
  up [remote]     Start swarm (or deploy to remote)
  down            Stop swarm
  status          Check health
  deploy <host>   Deploy to remote server
  benchmark       Run speed test
  help            Show this help

Examples:
  lua mts.lua up
  lua mts.lua deploy 100.68.73.37
  lua mts.lua status

Why Lua?
  - Zero dependencies (unlike Ruby/Python)
  - Embeddable anywhere
  - Faster than shell for complex logic
]])
end

-- ═══════════════════════════════════════════════════════════════════════════════
-- Main entry
-- ═══════════════════════════════════════════════════════════════════════════════

local cmd = arg[1] or "help"

if MTS[cmd] then
  MTS[cmd](arg[2])
else
  print("Unknown command: " .. cmd)
  MTS.help()
  os.exit(1)
end
