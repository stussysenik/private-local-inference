#!/usr/bin/env ruby
# ═══════════════════════════════════════════════════════════════════════════════
# mts.rb - Ruby DSL for MTS Swarm
# 
# The most readable, memorable interface possible.
#
# Usage:
#   ./mts.rb              # Interactive REPL
#   ./mts.rb up           # Start swarm
#   ./mts.rb model gemma  # Change model
#   ./mts.rb restart      # Restart with new config
#
# Or write a script:
#   ./mts.rb <<'RUBY'
#     model "llama-3-70B"
#     context 131072
#     flash_attn true
#     start
#   RUBY
# ═══════════════════════════════════════════════════════════════════════════════

require 'open3'
require 'readline'

class MTSSwarm
  VERSION = "2.1.0"
  
  def initialize
    @config = {
      model: "gemma-4-31B-q4",
      context: 262144,
      flash_attn: true,
      continuous_batching: true,
      cache_type: "q8_0"
    }
  end
  
  # ═══════════════════════════════════════════════════════════════════════════
  # DSL Commands
  # ═══════════════════════════════════════════════════════════════════════════
  
  def model(name)
    @config[:model] = name
    puts "→ Model set to: #{name}"
  end
  
  def context(size)
    @config[:context] = size
    puts "→ Context size: #{size} tokens"
  end
  
  def flash_attn(enabled = true)
    @config[:flash_attn] = enabled
    puts "→ Flash Attention: #{enabled ? 'ON' : 'OFF'}"
  end
  
  def continuous_batching(enabled = true)
    @config[:continuous_batching] = enabled
    puts "→ Continuous Batching: #{enabled ? 'ON' : 'OFF'}"
  end
  
  def cache_type(type)
    @config[:cache_type] = type
    puts "→ KV Cache: #{type}"
  end
  
  def up
    start
  end
  
  def start
    puts "\n╔══════════════════════════════════════════════════════════════╗"
    puts "║              STARTING MTS SWARM                              ║"
    puts "╚══════════════════════════════════════════════════════════════╝\n"
    
    puts "Configuration:"
    @config.each { |k, v| puts "  #{k}: #{v}" }
    puts
    
    if system("which nix-shell >/dev/null 2>&1")
      puts "Using Nix..."
      exec("nix-shell --run spinup")
    elsif File.exist?("spinup.sh")
      puts "Using spinup.sh..."
      exec("./spinup.sh")
    else
      puts "Downloading spinup..."
      system("curl -fsSL https://raw.githubusercontent.com/stussysenik/private-local-inference/main/04-11/spinup.sh | bash")
    end
  end
  
  def down
    puts "→ Stopping swarm..."
    system("pkill -f llama-server 2>/dev/null")
    puts "✓ Stopped"
  end
  
  def stop
    down
  end
  
  def restart
    down
    sleep 1
    start
  end
  
  def status
    puts "\n═══ SWARM STATUS ═══\n"
    
    if system("pgrep -f llama-server >/dev/null")
      puts "✓ llama-server: running"
      system("pgrep -a llama-server | head -1 | awk '{print \"  PID:\", \$1}'")
    else
      puts "✗ llama-server: stopped"
    end
    
    if system("pgrep -x tailscaled >/dev/null")
      puts "✓ tailscaled: running"
    else
      puts "✗ tailscaled: stopped"
    end
    
    if system("curl -s http://127.0.0.1:11434/v1/models >/dev/null 2>&1")
      puts "✓ API: responding"
    else
      puts "✗ API: not responding"
    end
  end
  
  def backup
    puts "→ Creating backup..."
    if File.exist?("dayturn.sh")
      system("./dayturn.sh backup")
    else
      system("curl -fsSL https://raw.githubusercontent.com/stussysenik/private-local-inference/main/04-11/dayturn.sh | bash -s backup")
    end
  end
  
  def restore
    puts "→ Restoring..."
    if File.exist?("dayturn.sh")
      system("./dayturn.sh restore")
    else
      system("curl -fsSL https://raw.githubusercontent.com/stussysenik/private-local-inference/main/04-11/dayturn.sh | bash -s restore")
    end
  end
  
  def help
    puts <<~HELP
      
      ╔══════════════════════════════════════════════════════════════╗
      ║                    MTS Ruby DSL                              ║
      ╚══════════════════════════════════════════════════════════════╝
      
      CONFIGURATION:
        model "gemma-4-31B"      # Set model
        context 262144           # Set context size
        flash_attn true          # Enable flash attention
        continuous_batching true # Enable batching
        cache_type "q8_0"        # Set cache type
      
      CONTROL:
        start    # Start swarm
        up       # Alias for start
        down     # Stop swarm
        stop     # Alias for down
        restart  # Restart swarm
        status   # Check health
      
      PERSISTENCE:
        backup   # Save state
        restore  # Restore state
      
      EXAMPLES:
        ./mts.rb                    # Interactive mode
        ./mts.rb up                 # Quick start
        ./mts.rb model llama down up # Change model and restart
      
    HELP
  end
  
  # ═══════════════════════════════════════════════════════════════════════════
  # Interactive REPL
  # ═══════════════════════════════════════════════════════════════════════════
  
  def repl
    puts <<~BANNER
      
      ╔══════════════════════════════════════════════════════════════╗
      ║              MTS Swarm Interactive Console                   ║
      ║                                                              ║
      ║  Type 'help' for commands, 'start' to boot, 'exit' to quit  ║
      ╚══════════════════════════════════════════════════════════════╝
      
    BANNER
    
    while line = Readline.readline("mts> ", true)
      begin
        case line.strip
        when 'exit', 'quit', 'q'
          puts "Goodbye!"
          break
        when 'help', 'h'
          help
        when ''
          next
        else
          instance_eval(line)
        end
      rescue => e
        puts "Error: #{e.message}"
      end
    end
  end
end

# ═══════════════════════════════════════════════════════════════════════════════
# Main Entry Point
# ═══════════════════════════════════════════════════════════════════════════════

swarm = MTSSwarm.new

if ARGV.empty?
  # No args = interactive REPL
  swarm.repl
elsif ARGV[0] == '-e'
  # Execute Ruby code: ./mts.rb -e "model 'llama'; start"
  swarm.instance_eval(ARGV[1..-1].join(' '))
else
  # Execute command: ./mts.rb up
  cmd = ARGV[0]
  args = ARGV[1..-1]
  
  if swarm.respond_to?(cmd)
    swarm.send(cmd, *args)
  else
    puts "Unknown command: #{cmd}"
    puts "Try: ./mts.rb help"
    exit 1
  end
end
