defmodule SessionGuardian.Application do
  @moduledoc false
  use Application

  @impl true
  def start(_type, _args) do
    children = [
      {Registry, keys: :unique, name: SessionGuardian.Registry},
      {DynamicSupervisor, strategy: :one_for_one, name: SessionGuardian.SessionSupervisor},
      SessionGuardian.Metrics
    ]

    opts = [strategy: :one_for_one, name: SessionGuardian.Supervisor]
    Supervisor.start_link(children, opts)
  end
end
