defmodule Mix.Tasks.Swarm.VideoTest do
  @moduledoc """
  Founder's Mode: Video-to-Code E2E Test.
  Usage: mix swarm.video_test <video_url>
  """
  use Mix.Task

  def run([url | _]) do
    Application.ensure_all_started(:session_guardian)
    session_id = "video_test_#{:os.system_time(:millisecond)}"
    
    IO.puts("--- STARTING VIDEO-TO-CODE TEST ---")
    case SessionGuardian.VideoToCode.run(session_id, url) do
      {:ok, response, duration} ->
        IO.puts("\n[SUCCESS] Kimi K2.5 completed analysis in #{duration}ms")
        IO.puts("--- MODEL OUTPUT ---")
        IO.puts(get_in(response, ["choices", Access.at(0), "message", "content"]))
        
      {:error, reason} ->
        IO.puts("\n[FAILED] Video-to-code failed: #{inspect(reason)}")
    end
    IO.puts("--- TEST COMPLETE ---")
  end

  def run(_) do
    IO.puts("Usage: mix swarm.video_test <video_url>")
  end
end
