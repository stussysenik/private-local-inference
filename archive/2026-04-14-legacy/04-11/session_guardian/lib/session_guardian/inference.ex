defmodule SessionGuardian.Inference do
  @moduledoc """
  The Elixir-based Brain for the Inference Swarm.
  Orchestrates calls to vLLM and llama-server with auto-routing based on intent.
  """
  require Logger

  @urls %{
    "gemma-4" => "http://localhost:11434/v1",
    "glm-5.1" => "http://localhost:8001/v1",
    "kimi-k2.5" => "http://localhost:8002/v1"
  }

  @max_contexts %{
    "gemma-4" => 32_768,
    "glm-5.1" => 128_000,
    "kimi-k2.5" => 256_000
  }

  def chat(session_id, prompt, opts \\ []) do
    max_retries = opts[:max_retries] || 1
    execute_inference(session_id, prompt, opts, max_retries)
  end

  defp execute_inference(session_id, prompt, opts, retries_left) do
    SessionGuardian.log(session_id, :inference_start, %{prompt: prompt})
    
    try do
      model = choose_model(prompt, opts)
      prompt_tokens = div(String.length(prompt), 4)
      SessionGuardian.SymphonyContext.track_context_pressure(session_id, prompt_tokens, @max_contexts[model] || 32768)
      
      start_time = System.monotonic_time(:millisecond)
      images = opts[:images] || []
      
      case post_chat(model, prompt, images) do
        {:ok, response} ->
          end_time = System.monotonic_time(:millisecond)
          duration = end_time - start_time
          response_text = get_in(response, ["choices", Access.at(0), "message", "content"]) || ""

          syntax_errors = SessionGuardian.Validator.validate_code_blocks(response_text)
          |> Enum.filter(fn {status, _, _} -> status == :error end)

          tool_calls = detect_tool_calls(response_text)
          schema_violations = Enum.map(tool_calls, fn %{name: name, args: args} ->
            SessionGuardian.ToolRegistry.validate_call(name, args)
          end)
          |> Enum.filter(fn {status, _} -> status == :error end)

          if (length(syntax_errors) > 0 or length(schema_violations) > 0) and retries_left > 0 do
            error_msg = format_errors(syntax_errors, schema_violations)
            Logger.warn("Inference Correctness Failure on session #{session_id}: Retrying (Retries left: #{retries_left})")
            SessionGuardian.log(session_id, :auto_retry, %{errors: error_msg})
            
            re_prompt = "#{prompt}\n\n[SYSTEM ALERT]: Your previous response had errors:\n#{error_msg}\nPlease fix them in your next response."
            execute_inference(session_id, re_prompt, opts, retries_left - 1)
          else
            SessionGuardian.SymphonyContext.detect_hallucination_signals(session_id, response_text)

            if length(tool_calls) > 0 do
              SessionGuardian.log(session_id, :tool_calls_detected, %{tools: tool_calls})
            end

            SessionGuardian.log(session_id, :inference_success, %{
              model: model,
              duration_ms: duration,
              tool_calls_count: length(tool_calls),
              correctness_status: if(length(syntax_errors) > 0, do: :errors_remaining, else: :passed),
              response: response
            })
            
            {:ok, response, duration}
          end

        {:error, reason} ->
          Logger.error("Inference failure: #{inspect(reason)}")
          SessionGuardian.log(session_id, :inference_failure, %{reason: reason})
          {:error, reason}
      end
    rescue
      e ->
        stack = __STACKTRACE__ |> Exception.format_stacktrace()
        Logger.error("Inference CRASH: #{inspect(e)}\n#{stack}")
        SessionGuardian.log(session_id, :inference_crash, %{error: inspect(e), stacktrace: stack})
        {:error, :crash}
    catch
      kind, reason ->
        stack = __STACKTRACE__ |> Exception.format_stacktrace()
        Logger.error("Inference THROW: #{kind} #{inspect(reason)}\n#{stack}")
        SessionGuardian.log(session_id, :inference_throw, %{kind: kind, reason: inspect(reason), stacktrace: stack})
        {:error, :throw}
    end
  end

  defp format_errors(syntax_errors, schema_violations) do
    syntax_str = syntax_errors |> Enum.map(fn {:error, lang, err} -> "[#{lang}] #{err}" end) |> Enum.join("; ")
    schema_str = schema_violations |> Enum.map(fn {:error, err} -> "[Tool] #{err}" end) |> Enum.join("; ")
    "#{syntax_str} #{schema_str}" |> String.trim()
  end

  defp choose_model(prompt, opts) do
    task_type = opts[:task_type] || "research"
    cond do
      opts[:model] -> opts[:model]
      task_type == "vision" -> "kimi-k2.5"
      task_type in ["strategy", "planning"] -> "glm-5.1"
      task_type in ["research", "execution", "coding"] -> "gemma-4"
      String.length(prompt) > 2000 -> "glm-5.1"
      true -> "gemma-4"
    end
  end

  defp post_chat(model, prompt, images \\ []) do
    url = Map.get(@urls, model, "http://localhost:8000/v1")
    body = %{
      model: model,
      messages: [%{role: "user", content: prompt}],
      stream: false
    }
    body = if length(images) > 0, do: Map.put(body, :images, images), else: body

    # High-Performance Receive Timeout (15 minutes)
    case Req.post("#{url}/chat/completions", json: body, receive_timeout: 900_000) do
      {:ok, %{status: 200, body: body}} -> {:ok, body}
      {:ok, %{status: status}} -> {:error, "Unexpected status from #{model}: #{status}"}
      {:error, reason} -> {:error, reason}
    end
  end

  defp detect_tool_calls(text) do
    patterns = [~r/(?:<call:|call:)?(?<name>[\w\.]+)\((?<args>.*?)\)(?:<\/call>)?/]
    Enum.flat_map(patterns, fn regex ->
      Regex.scan(regex, text, capture: :all_names)
      |> Enum.map(fn [name, args] -> %{name: name, args: args} end)
    end)
    |> Enum.uniq()
  end
end
