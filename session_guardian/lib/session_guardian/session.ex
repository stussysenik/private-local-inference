defmodule SessionGuardian.Session do
  use GenServer
  require Logger

  @trace_root ".session_traces"

  def start_link(session_id) do
    GenServer.start_link(__MODULE__, session_id, name: via_tuple(session_id))
  end

  def log_event(session_id, event_type, payload) do
    GenServer.cast(via_tuple(session_id), {:log, event_type, payload})
  end

  def get_trace(session_id) do
    GenServer.call(via_tuple(session_id), :get_trace)
  end

  defp via_tuple(session_id) do
    {:via, Registry, {SessionGuardian.Registry, session_id}}
  end

  defp get_trace_dir do
    date_str = Date.utc_today() |> Date.to_string()
    path = Path.join(@trace_root, date_str)
    File.mkdir_p!(path)
    path
  end

  @impl true
  def init(session_id) do
    trace_dir = get_trace_dir()
    file_path = Path.join(trace_dir, "#{session_id}.wal")
    
    state = %{
      session_id: session_id,
      file_path: file_path,
      events: [],
      metadata: %{
        start_time: System.os_time(:nanosecond),
        date: Date.utc_today()
      }
    }
    
    # Fault-Tolerance: Recover state from Write-Ahead Log (WAL)
    # Search today's and recent days if needed, but primary is today
    state = if File.exists?(file_path) do
      events = recover_events(file_path)
      Logger.info("SessionGuardian: Recovered session #{session_id} with #{length(events)} events.")
      %{state | events: Enum.reverse(events)}
    else
      state
    end
    
    {:ok, state}
  end

  defp recover_events(path) do
    File.read!(path)
    |> String.split("\n", trim: true)
    |> Enum.map(fn line -> :erlang.binary_to_term(Base.decode64!(line)) end)
  end

  @impl true
  def handle_cast({:log, event_type, payload}, state) do
    event = %{
      hypertime: System.os_time(:nanosecond), # Nanosecond precision for hypertime
      type: event_type,
      payload: payload
    }
    
    # Append-only WAL for perfect retraceability
    log_line = Base.encode64(:erlang.term_to_binary(event)) <> "\n"
    File.write!(state.file_path, log_line, [:append])
    
    new_state = %{state | events: [event | state.events]}
    {:noreply, new_state}
  end

  @impl true
  def handle_call(:get_trace, _from, state) do
    {:reply, Enum.reverse(state.events), state}
  end
end
