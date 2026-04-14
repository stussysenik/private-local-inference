defmodule SessionGuardian.ToolRegistry do
  @moduledoc """
  Founder's Mode: Tool Schema Registry.
  Ensures models call tools with correct arguments before logging.
  """

  @tools %{
    "get_weather" => %{required: ["city"], optional: ["units"]},
    "optimize_vram" => %{required: [], optional: ["threshold"]},
    "analyze_hypertime" => %{required: ["session_id"], optional: ["granularity"]}
  }

  def validate_call(name, args) do
    case Map.get(@tools, name) do
      nil -> {:error, "Unknown tool: #{name}"}
      schema ->
        # Basic check: are required args in the args string?
        missing = Enum.filter(schema.required, fn req ->
          not String.contains?(args, req)
        end)

        if length(missing) == 0 do
          {:ok, name}
        else
          {:error, "Missing required arguments for #{name}: #{Enum.join(missing, ", ")}"}
        end
    end
  end
end
