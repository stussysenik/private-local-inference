defmodule Mix.Tasks.Swarm.SmokeTest do
  @moduledoc """
  Founder's Mode E2E Smoke Test.
  Verifies the entire stack: Elixir Master -> Ollama -> VRAM -> Hypertime WAL.
  """
  use Mix.Task
  require Logger

  def run(_) do
    # 1. Boot the application (to ensure Supervisor/Registry are active)
    Application.ensure_all_started(:session_guardian)
    
    session_id = "smoke_test_#{:os.system_time(:millisecond)}"
    IO.puts("--- STARTING E2E SMOKE TEST: #{session_id} ---")

    # 2. Test 1: High-Frequency Parallel Swarm (5 agents)
    IO.puts("[1/3] Testing Parallel Swarm (5 Agents)...")
    prompts = [
      "Say 'Elixir is fast'",
      "Say 'VRAM is critical'",
      "Say 'Hypertime is real'",
      "Say 'DuckDB is power'",
      "Say 'Swarm is 8'"
    ]
    
    results = SessionGuardian.Swarm.parallel_inference(session_id, prompts, max_concurrency: 5)
    
    IO.puts("    -> Total results processed: #{length(results.successes) + length(results.failures)}")
    IO.puts("    -> Successes: #{length(results.successes)} | Failures: #{length(results.failures)}")

    # 3. Test 2: Tool-Call Detection & Intent (The "Finding")
    IO.puts("[2/3] Testing Tool-Call Detection Intent...")
    # Using a prompt that forces the model to include the pattern
    tool_prompt = "Repeat this EXACTLY: call:get_weather(city='San Francisco')"
    case SessionGuardian.Inference.chat(session_id, tool_prompt) do
      {:ok, _response, duration} -> 
        IO.puts("    -> Inference complete in #{duration}ms")
      {:error, reason} ->
        IO.puts("    -> Inference FAILED: #{inspect(reason)}")
    end

    # 4. Test 3: Hypertime Trace Verification (Retraceability)
    IO.puts("[3/4] Verifying Hypertime WAL (Retraceability)...")
    Process.sleep(500) # Give GenServer a moment to flush WAL
    
    date_str = Date.utc_today() |> Date.to_string()
    events = SessionGuardian.Archive.get_full_session(date_str, session_id)
    
    if is_list(events) and length(events) > 0 do
      IO.puts("    -> PASSED: WAL contains #{length(events)} hypertime events.")
      
      # Look for the tool call event
      if Enum.any?(events, fn e -> e.type == :tool_calls_detected end) do
        IO.puts("    -> PASSED: Tool-call pattern successfully detected and logged.")
      else
        IO.puts("    -> FAILED: Tool-call detection missed.")
      end
    else
      IO.puts("    -> FAILED: WAL is empty or session not found.")
    end

    # 5. Test 4: Correctness & Self-Correction (Symphony Logic)
    IO.puts("[4/4] Testing Correctness & Self-Correction Loop...")
    # Intentionally trigger a schema violation by missing 'city'
    broken_tool_prompt = "Hey, call:get_weather() without any arguments."
    SessionGuardian.Inference.chat(session_id, broken_tool_prompt, max_retries: 1)
    
    Process.sleep(500)
    final_events = SessionGuardian.Archive.get_full_session(date_str, session_id)
    
    if Enum.any?(final_events, fn e -> e.type == :auto_retry end) do
      IO.puts("    -> PASSED: Auto-retry successfully triggered for correctness failure.")
    else
      IO.puts("    -> FAILED: Auto-retry was not triggered.")
    end

    IO.puts("--- SMOKE TEST COMPLETE ---")
  end
end
