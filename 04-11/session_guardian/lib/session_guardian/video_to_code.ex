defmodule SessionGuardian.VideoToCode do
  @moduledoc """
  Founder's Mode: Video-to-Code Pipeline.
  Handles link downloading, frame extraction, and multimodal inference.
  """
  require Logger

  @video_processor "/home/ubuntu/models/private-local-inference/video_processor.py"
  @python_bin "/home/ubuntu/models/private-local-inference/.venv/bin/python3"

  def run(session_id, video_url, prompt \\ "Clone this UI in React/Tailwind.") do
    SessionGuardian.log(session_id, :video_to_code_start, %{url: video_url})
    
    IO.puts("[VideoToCode] Processing link: #{video_url}...")
    
    # 1. Extract Frames via Python (with 3min safety cap)
    case System.cmd(@python_bin, [@video_processor, video_url]) do
      {output, 0} ->
        data = Jason.decode!(output)
        
        if data["status"] == "success" do
          duration = data["duration_seconds"]
          IO.puts("    -> Extracted #{data["frames_count"]} frames from #{duration}s video.")
          
          if duration >= 180.0 do
            IO.puts("    [WARNING] Video exceeded 3-minute cap. Processing first 180s only.")
            SessionGuardian.log(session_id, :video_cap_reached, %{duration: duration})
          end

          # 2. Parallel Inference with Vision
          SessionGuardian.Inference.chat(session_id, prompt, [
            model: "kimi-k2.5",
            images: data["images"],
            task_type: "vision"
          ])
        else
          error = data["error"] || "Unknown error during frame extraction"
          SessionGuardian.log(session_id, :video_to_code_failure, %{error: error})
          {:error, error}
        end

      {error, _} ->
        Logger.error("Video Processor CRASH: #{error}")
        SessionGuardian.log(session_id, :video_to_code_failure, %{error: error})
        {:error, :processor_crash}
    end
  end
end
