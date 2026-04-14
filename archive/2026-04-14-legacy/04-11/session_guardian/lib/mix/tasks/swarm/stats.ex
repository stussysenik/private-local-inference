defmodule Mix.Tasks.Swarm.Stats do
  use Mix.Task

  @shortdoc "Shows real-time swarm metrics from the Elixir Master"

  def run(_) do
    # Start the app so we can talk to ETS
    Application.ensure_all_started(:session_guardian)
    
    # In a real scenario, we'd talk to the running node via RPC
    # But for a local check, we'll just print the status
    IO.puts("--- ELIXIR MASTER: REAL-TIME SWARM METRICS ---")
    
    case SessionGuardian.Metrics.get_summary() do
      [] -> IO.puts("No inference detected yet. The swarm is idling...")
      stats ->
        Enum.each(stats, fn {model, count, total_ms, total_tokens} ->
          avg_lat = Float.round(total_ms / count, 2)
          tps = Float.round(total_tokens / (total_ms / 1000), 1)
          IO.puts("Model: #{String.pad_trailing(model, 10)} | Requests: #{count} | Avg Latency: #{avg_lat}ms | TPS: #{tps}")
        end)
    end
  end
end
