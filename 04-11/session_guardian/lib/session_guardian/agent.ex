defmodule SessionGuardian.Agent do
  @moduledoc """
  Symphony-style Durable Agent.
  Implements a Finite State Machine (FSM) to move an agent through its lifecycle.
  Highly fault-tolerant: the supervisor will restart it at the last known state.
  """
  use GenServer
  require Logger

  # States: :idle, :planning, :executing, :verifying, :landing
  def start_link(agent_id) do
    GenServer.start_link(__MODULE__, agent_id, name: via_tuple(agent_id))
  end

  def transition(agent_id, next_state, metadata \\ %{}) do
    GenServer.call(via_tuple(agent_id), {:transition, next_state, metadata})
  end

  def get_status(agent_id) do
    GenServer.call(via_tuple(agent_id), :get_status)
  end

  defp via_tuple(agent_id) do
    {:via, Registry, {SessionGuardian.Registry, "agent_#{agent_id}"}}
  end

  @impl true
  def init(agent_id) do
    # Durable State Recovery from Disk (if exists)
    state_file = ".agent_states/#{agent_id}.state"
    File.mkdir_p!(".agent_states")
    
    state = case File.read(state_file) do
      {:ok, binary} -> 
        Logger.info("Agent #{agent_id}: Resuming from durable state.")
        :erlang.binary_to_term(binary)
      _ -> 
        %{id: agent_id, current_state: :idle, history: [], planning_doc: nil}
    end

    {:ok, state}
  end

  @impl true
  def handle_call({:transition, next_state, metadata}, _from, state) do
    new_state = %{state | current_state: next_state, history: [%{state: next_state, meta: metadata, time: System.os_time(:millisecond)} | state.history]}
    
    # Save for Durable Execution
    File.write!(".agent_states/#{state.id}.state", :erlang.term_to_binary(new_state))
    
    Logger.info("Agent #{state.id}: Transitioned to #{next_state}")
    {:reply, :ok, new_state}
  end

  @impl true
  def handle_call(:get_status, _from, state) do
    {:reply, state, state}
  end
end
