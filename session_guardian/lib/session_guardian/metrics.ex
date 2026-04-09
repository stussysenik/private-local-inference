defmodule SessionGuardian.Metrics do
  use GenServer

  @table :hot_telemetry

  def start_link(_) do
    GenServer.start_link(__MODULE__, nil, name: __MODULE__)
  end

  def log_metric(model_name, duration_ms, tokens) do
    GenServer.cast(__MODULE__, {:log, model_name, duration_ms, tokens})
  end

  def get_summary do
    :ets.tab2list(@table)
  end

  @impl true
  def init(_) do
    :ets.new(@table, [:named_table, :public, :set])
    {:ok, %{}}
  end

  @impl true
  def handle_cast({:log, model_name, duration_ms, tokens}, state) do
    # Simple real-time aggregation in ETS
    case :ets.lookup(@table, model_name) do
      [{^model_name, count, total_ms, total_tokens}] ->
        :ets.insert(@table, {model_name, count + 1, total_ms + duration_ms, total_tokens + tokens})
      [] ->
        :ets.insert(@table, {model_name, 1, duration_ms, tokens})
    end
    {:noreply, state}
  end
end
