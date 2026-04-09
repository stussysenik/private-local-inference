defmodule SessionGuardian do
  @moduledoc """
  Public API for the SessionGuardian fault-tolerant tracer.
  Uses Elixir's OTP to ensure every session is perfectly retraceable and indestructible.
  """

  def start_session(session_id) do
    DynamicSupervisor.start_child(
      SessionGuardian.SessionSupervisor,
      {SessionGuardian.Session, session_id}
    )
  end

  def log(session_id, event_type, payload \\ %{}) do
    # Auto-heal: Start the session process if it crashed or doesn't exist
    case Registry.lookup(SessionGuardian.Registry, session_id) do
      [] -> start_session(session_id)
      _ -> :ok
    end
    SessionGuardian.Session.log_event(session_id, event_type, payload)
  end

  def trace(session_id) do
    case Registry.lookup(SessionGuardian.Registry, session_id) do
      [] -> {:error, :session_not_running_or_recovered}
      _ -> SessionGuardian.Session.get_trace(session_id)
    end
  end
end
