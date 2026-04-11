defmodule SessionGuardian.Swarm do
  @moduledoc """
  Founder's Mode: High-Concurrency Agent Orchestration.
  Allows multiple agents/models to run in parallel while maintaining perfect retraceability.
  """
  require Logger

  # Founder's Mode: System Safety Caps
  @system_max_concurrency 8
  @default_timeout 120_000

  @doc """
  Runs multiple prompts across the swarm in parallel.
  Enforces @system_max_concurrency to prevent memory leaks and VRAM exhaustion.
  """
  def parallel_inference(session_id, prompts, opts \\ []) do
    # Safety first: User can request, but system caps at @system_max_concurrency
    requested_concurrency = opts[:max_concurrency] || 4
    concurrency = min(requested_concurrency, @system_max_concurrency)
    timeout = opts[:timeout] || @default_timeout

    if requested_concurrency > @system_max_concurrency do
      SessionGuardian.log(session_id, :system_warning, %{
        msg: "Requested concurrency #{requested_concurrency} exceeds safety cap. Throttling to #{@system_max_concurrency}."
      })
    end

    SessionGuardian.log(session_id, :swarm_start, %{
      count: length(prompts),
      concurrency: concurrency
    })

    prompts
    |> Task.async_stream(fn prompt ->
      SessionGuardian.Inference.chat(session_id, prompt, opts)
    end, max_concurrency: concurrency, timeout: timeout, on_timeout: :kill)
    |> Enum.to_list()
    |> handle_results(session_id)
  end

  defp handle_results(results, session_id) do
    # Task.async_stream returns {:ok, result} or {:exit, reason}
    # We need to unpack the nested {:ok, ...} | {:error, ...} from Inference.chat
    {successes, failures} = Enum.reduce(results, {[], []}, fn 
      {:ok, {:ok, res, dur}}, {s, f} -> {[{res, dur} | s], f}
      {:ok, {:error, reason}}, {s, f} -> {s, [reason | f]}
      {:exit, reason}, {s, f} -> {s, [reason | f]}
      _, acc -> acc
    end)

    SessionGuardian.log(session_id, :swarm_complete, %{
      success_count: length(successes),
      failure_count: length(failures)
    })

    %{successes: successes, failures: failures}
  end
end
