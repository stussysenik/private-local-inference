defmodule SessionGuardian.Archive do
  @moduledoc """
  The Hypertime Archive Engine.
  Organizes and retrieves session history across days, weeks, and months.
  """
  require Logger

  @trace_root ".session_traces"

  def list_days do
    File.ls!(@trace_root)
    |> Enum.filter(&File.dir?(Path.join(@trace_root, &1)))
    |> Enum.sort(:desc)
  end

  def list_sessions_for_day(date_str) do
    day_path = Path.join(@trace_root, date_str)
    if File.dir?(day_path) do
      File.ls!(day_path)
      |> Enum.filter(&String.ends_with?(&1, ".wal"))
      |> Enum.map(&String.replace(&1, ".wal", ""))
    else
      []
    end
  end

  def get_full_session(date_str, session_id) do
    file_path = Path.join([@trace_root, date_str, "#{session_id}.wal"])
    if File.exists?(file_path) do
      File.read!(file_path)
      |> String.split("\n", trim: true)
      |> Enum.map(fn line -> :erlang.binary_to_term(Base.decode64!(line)) end)
      |> Enum.sort_by(& &1.hypertime)
    else
      {:error, :not_found}
    end
  end

  def hypertime_stats do
    # Aggregates usage patterns into Hypertime buckets
    days = list_days()
    Enum.map(days, fn day ->
      sessions = list_sessions_for_day(day)
      %{
        date: day,
        session_count: length(sessions),
        # You could add more detailed aggregation here
      }
    end)
  end
end
