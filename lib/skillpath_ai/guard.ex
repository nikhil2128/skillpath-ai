defmodule SkillpathAi.Guard do
  @moduledoc """
  Rate limiting and a circuit breaker, shared by the AI assistant and the
  authentication endpoints.

  State lives in a public ETS table owned by this process and is updated with
  atomic counters, so concurrent requests cannot slip past a limit. It is
  **per node**: behind a load balancer the effective limit is the configured
  limit times the number of nodes (documented trade-off, see ARCHITECTURE.md).

    * `hit/4` counts an event in a fixed window and refuses it past the limit.
    * The breaker opens after `breaker_threshold` consecutive provider
      failures and stays open for `breaker_cooldown_seconds`, so a provider
      outage does not make every question wait for a timeout.
  """
  use GenServer

  @table __MODULE__
  @sweep_every :timer.minutes(5)

  ## Client

  def start_link(_opts), do: GenServer.start_link(__MODULE__, nil, name: __MODULE__)

  @doc """
  Counts one event for `key` in the current `window_seconds` window.

  Returns `:ok` while the count is within `limit`, else
  `{:error, {:rate_limited, retry_after_seconds}}`.
  """
  @spec hit(term(), term(), pos_integer(), pos_integer(), keyword()) ::
          :ok | {:error, {:rate_limited, pos_integer()}}
  def hit(bucket, key, limit, window_seconds, opts \\ []) do
    now = Keyword.get_lazy(opts, :now, &now/0)
    window = div(now, window_seconds)
    ets_key = {:rate, bucket, key, window}
    expires_at = (window + 1) * window_seconds

    count = :ets.update_counter(@table, ets_key, {2, 1}, {ets_key, 0, expires_at})

    if count <= limit, do: :ok, else: {:error, {:rate_limited, max(expires_at - now, 1)}}
  end

  @doc "True while the provider circuit breaker is open."
  @spec breaker_open?(keyword()) :: boolean()
  def breaker_open?(opts \\ []) do
    now = Keyword.get_lazy(opts, :now, &now/0)

    case :ets.lookup(@table, :breaker_open_until) do
      [{_, until}] -> now < until
      [] -> false
    end
  end

  @doc "Records a successful provider call: resets the failure streak and closes the breaker."
  @spec record_success() :: :ok
  def record_success do
    :ets.delete(@table, :failures)
    :ets.delete(@table, :breaker_open_until)
    :ok
  end

  @doc "Records a failed provider call and opens the breaker once the threshold is reached."
  @spec record_failure(pos_integer(), pos_integer(), keyword()) :: :ok
  def record_failure(threshold, cooldown_seconds, opts \\ []) do
    now = Keyword.get_lazy(opts, :now, &now/0)
    failures = :ets.update_counter(@table, :failures, {2, 1}, {:failures, 0})

    if failures >= threshold do
      :ets.insert(@table, {:breaker_open_until, now + cooldown_seconds})
      :ets.delete(@table, :failures)
    end

    :ok
  end

  @doc "Clears all state. For tests."
  def reset, do: :ets.delete_all_objects(@table)

  ## Server

  @impl true
  def init(nil) do
    :ets.new(@table, [
      :named_table,
      :public,
      :set,
      read_concurrency: true,
      write_concurrency: true
    ])

    schedule_sweep()
    {:ok, nil}
  end

  @impl true
  def handle_info(:sweep, state) do
    now = now()
    :ets.select_delete(@table, [{{{:rate, :_, :_, :_}, :_, :"$1"}, [{:<, :"$1", now}], [true]}])
    schedule_sweep()
    {:noreply, state}
  end

  defp schedule_sweep, do: Process.send_after(self(), :sweep, @sweep_every)
  defp now, do: System.system_time(:second)
end
