defmodule SessionGuardian.Validator do
  @moduledoc """
  Correctness Layer: Validates code blocks from LLM responses.
  Supports Elixir, Python, and Shell syntax checking.
  """
  require Logger

  def validate_code_blocks(text) do
    # 1. Extract code blocks via regex
    blocks = Regex.scan(~r/```(?<lang>\w+)\n(?<code_content>.*?)```/s, text, capture: :all_names)
    
    Enum.map(blocks, fn [lang, code] ->
      check_syntax(lang, code)
    end)
  end

  defp check_syntax("elixir", code) do
    case Code.string_to_quoted(code) do
      {:ok, _quoted} -> {:ok, "elixir", nil}
      {:error, {line, error, _token}} -> {:error, "elixir", "Line #{line}: #{error}"}
    end
  end

  defp check_syntax("python", code) do
    case System.cmd("python3", ["-m", "py_compile", "-"], input: code) do
      {_output, 0} -> {:ok, "python", nil}
      {error, _} -> {:error, "python", error}
    end
  end

  defp check_syntax("sh", code) do
    case System.cmd("bash", ["-n"], input: code) do
      {_output, 0} -> {:ok, "sh", nil}
      {error, _} -> {:error, "sh", error}
    end
  end

  defp check_syntax(lang, _code), do: {:ok, lang, nil}
end
