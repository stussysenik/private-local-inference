defmodule Mix.Tasks.Swarm.Archive do
  use Mix.Task

  @shortdoc "Browses the Hypertime Session Archive"

  def run(args) do
    Application.ensure_all_started(:session_guardian)
    
    case args do
      ["list"] -> 
        IO.puts("--- HYPERTIME ARCHIVE: AVAILABLE DAYS ---")
        SessionGuardian.Archive.list_days() |> Enum.each(&IO.puts("- #{&1}"))

      ["day", date_str] ->
        IO.puts("--- SESSIONS FOR #{date_str} ---")
        SessionGuardian.Archive.list_sessions_for_day(date_str) |> Enum.each(&IO.puts("- #{&1}"))

      ["show", date_str, session_id] ->
        IO.puts("--- FULL SESSION TRACE: #{session_id} ON #{date_str} ---")
        case SessionGuardian.Archive.get_full_session(date_str, session_id) do
          {:error, :not_found} -> IO.puts("Session not found in archive.")
          events -> 
            Enum.each(events, fn event ->
              time = format_nanos(event.hypertime)
              IO.puts("[#{time}] #{String.pad_trailing(Atom.to_string(event.type), 15)} | #{inspect(event.payload)}")
            end)
        end

      _ ->
        IO.puts("Usage: mix swarm.archive [list | day <date> | show <date> <session_id>]")
    end
  end

  defp format_nanos(nanos) do
    DateTime.from_unix!(nanos, :nanosecond) |> DateTime.to_time() |> Time.to_string()
  end
end
