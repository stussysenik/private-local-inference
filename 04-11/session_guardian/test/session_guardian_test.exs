defmodule SessionGuardianTest do
  use ExUnit.Case
  alias SessionGuardian.{Inference, Swarm, Archive}

  @session_id "test_session_#{:os.system_time(:millisecond)}"

  setup do
    # We use the real trace root but ensure it exists
    File.mkdir_p!(".session_traces")
    :ok
  end

  test "SessionGuardian: Durable Logging and Retrieval" do
    # 1. Start session and log
    SessionGuardian.log(@session_id, :test_start, %{status: :ok})
    SessionGuardian.log(@session_id, :test_ping, %{payload: "Founder's Mode"})
    
    # 2. Give the GenServer a moment to flush to disk
    Process.sleep(100)
    
    # 3. Retrieve trace via Archive
    date_str = Date.utc_today() |> Date.to_string()
    events = Archive.get_full_session(date_str, @session_id)
    
    assert is_list(events)
    assert Enum.any?(events, fn e -> e.type == :test_start end)
    assert Enum.any?(events, fn e -> e.payload[:payload] == "Founder's Mode" end)
  end

  test "Swarm: Parallel Agent Execution and Error Tracking" do
    prompts = ["Parallel Prompt 1", "Parallel Prompt 2"]
    
    # 1. Run parallel swarm
    # This will likely result in :inference_failure due to test env, which is PERFECT for testing logs.
    swarm_results = Swarm.parallel_inference(@session_id, prompts, max_concurrency: 2)
    
    # 2. Wait for WAL flush
    Process.sleep(200)
    
    # 3. Check WAL for rich error data
    date_str = Date.utc_today() |> Date.to_string()
    events = Archive.get_full_session(date_str, @session_id)
    
    assert Enum.any?(events, fn e -> e.type == :swarm_start end)
    assert Enum.any?(events, fn e -> e.type == :swarm_complete end)
    assert Enum.any?(events, fn e -> e.type in [:inference_success, :inference_failure, :inference_crash] end)
  end
end
