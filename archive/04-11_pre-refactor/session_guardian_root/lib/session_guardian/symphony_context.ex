defmodule SessionGuardian.SymphonyContext do
  @moduledoc """
  Unconventional Telemetry: Tracking the "Symphony" of Inference.
  Monitors Context Pressure and Hallucination Signals.
  """
  
  def track_context_pressure(session_id, prompt_tokens, max_context) do
    pressure = Float.round(prompt_tokens / max_context, 4)
    SessionGuardian.log(session_id, :context_pressure, %{pressure: pressure, tokens: prompt_tokens})
    
    if pressure > 0.8 do
      SessionGuardian.log(session_id, :founder_alert, %{msg: "KV Cache Wall Approaching: Consider context pruning."})
    end
  end

  def detect_hallucination_signals(session_id, response_text) do
    # Unconventional Metric: Repetition Penalty Proxy
    words = String.split(response_text, ~r/\s+/)
    unique_ratio = length(Enum.uniq(words)) / length(words)
    
    if unique_ratio < 0.3 and length(words) > 50 do
      SessionGuardian.log(session_id, :entropy_alert, %{msg: "High Repetition Detected: Potential Model Collapse/Hallucination."})
    end
  end
end
