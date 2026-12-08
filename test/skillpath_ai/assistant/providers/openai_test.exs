defmodule SkillpathAi.Assistant.Providers.OpenAITest do
  use ExUnit.Case, async: true

  @moduletag :capture_log

  alias SkillpathAi.Assistant.Providers.OpenAI

  @stub OpenAI
  @secret "sk-super-secret"

  defp opts(extra \\ []) do
    Keyword.merge(
      [
        api_key: @secret,
        model: "gpt-4o-mini",
        max_tokens: 700,
        connect_timeout: 1_000,
        receive_timeout: 1_000,
        max_retries: 2,
        retry_delay: 0,
        req_options: [plug: {Req.Test, @stub}]
      ],
      extra
    )
  end

  @request %{system: "SYSTEM", prompt: "<data>{}</data>"}

  defp ok_body(text, finish \\ "stop"),
    do: %{
      "choices" => [
        %{"message" => %{"role" => "assistant", "content" => text}, "finish_reason" => finish}
      ]
    }

  test "sends the documented request and returns the text" do
    test = self()

    Req.Test.stub(@stub, fn conn ->
      {:ok, body, conn} = Plug.Conn.read_body(conn)
      send(test, {:request, conn, Jason.decode!(body)})
      Req.Test.json(conn, ok_body("hello"))
    end)

    assert {:ok, "hello"} = OpenAI.complete(@request, opts())

    assert_receive {:request, conn, body}
    assert conn.method == "POST"
    assert conn.request_path == "/v1/chat/completions"
    assert Plug.Conn.get_req_header(conn, "authorization") == ["Bearer " <> @secret]
    assert body["model"] == "gpt-4o-mini"
    assert body["max_tokens"] == 700

    assert body["messages"] == [
             %{"role" => "system", "content" => "SYSTEM"},
             %{"role" => "user", "content" => "<data>{}</data>"}
           ]
  end

  test "only the first choice is used" do
    Req.Test.stub(@stub, fn conn ->
      Req.Test.json(conn, %{
        "choices" => [
          %{"message" => %{"content" => "a"}, "finish_reason" => "stop"},
          %{"message" => %{"content" => "b"}, "finish_reason" => "stop"}
        ]
      })
    end)

    assert {:ok, "a"} = OpenAI.complete(@request, opts())
  end

  test "model and limits come from the options" do
    test = self()

    Req.Test.stub(@stub, fn conn ->
      {:ok, body, conn} = Plug.Conn.read_body(conn)
      send(test, {:body, Jason.decode!(body)})
      Req.Test.json(conn, ok_body("x"))
    end)

    assert {:ok, _} = OpenAI.complete(@request, opts(model: "another-model", max_tokens: 50))
    assert_receive {:body, %{"model" => "another-model", "max_tokens" => 50}}
  end

  test "refuses to call without an API key" do
    for key <- [nil, ""] do
      assert {:error, :unauthorized} = OpenAI.complete(@request, opts(api_key: key))
    end
  end

  test "retries a transient 429 then succeeds" do
    {:ok, calls} = Agent.start_link(fn -> 0 end)

    Req.Test.stub(@stub, fn conn ->
      case Agent.get_and_update(calls, &{&1 + 1, &1 + 1}) do
        1 -> conn |> Plug.Conn.put_status(429) |> Req.Test.json(%{"error" => "slow down"})
        _ -> Req.Test.json(conn, ok_body("finally"))
      end
    end)

    assert {:ok, "finally"} = OpenAI.complete(@request, opts())
    assert Agent.get(calls, & &1) == 2
  end

  test "gives up after the bounded number of retries" do
    {:ok, calls} = Agent.start_link(fn -> 0 end)

    Req.Test.stub(@stub, fn conn ->
      Agent.update(calls, &(&1 + 1))
      conn |> Plug.Conn.put_status(503) |> Req.Test.json(%{"error" => "down"})
    end)

    assert {:error, {:http, 503}} = OpenAI.complete(@request, opts(max_retries: 2))
    assert Agent.get(calls, & &1) == 3
  end

  test "a persistent 429 is reported as rate limited" do
    Req.Test.stub(@stub, fn conn -> conn |> Plug.Conn.put_status(429) |> Req.Test.json(%{}) end)
    assert {:error, :rate_limited} = OpenAI.complete(@request, opts(max_retries: 0))
  end

  test "client errors are not retried" do
    {:ok, calls} = Agent.start_link(fn -> 0 end)

    Req.Test.stub(@stub, fn conn ->
      Agent.update(calls, &(&1 + 1))
      conn |> Plug.Conn.put_status(400) |> Req.Test.json(%{"error" => "bad"})
    end)

    assert {:error, {:http, 400}} = OpenAI.complete(@request, opts())
    assert Agent.get(calls, & &1) == 1
  end

  test "authentication failures are reported without retrying" do
    for status <- [401, 403] do
      Req.Test.stub(@stub, fn conn ->
        conn |> Plug.Conn.put_status(status) |> Req.Test.json(%{})
      end)

      assert {:error, :unauthorized} = OpenAI.complete(@request, opts())
    end
  end

  test "timeouts and network failures become generic errors" do
    Req.Test.stub(@stub, fn conn -> Req.Test.transport_error(conn, :timeout) end)
    assert {:error, :timeout} = OpenAI.complete(@request, opts(max_retries: 0))

    Req.Test.stub(@stub, fn conn -> Req.Test.transport_error(conn, :nxdomain) end)
    assert {:error, :network} = OpenAI.complete(@request, opts())
  end

  test "malformed, empty and truncated responses are rejected" do
    Req.Test.stub(@stub, fn conn -> Req.Test.json(conn, %{"unexpected" => true}) end)
    assert {:error, :invalid_response} = OpenAI.complete(@request, opts())

    Req.Test.stub(@stub, fn conn ->
      Req.Test.json(conn, %{
        "choices" => [%{"message" => %{"content" => nil}, "finish_reason" => "stop"}]
      })
    end)

    assert {:error, :invalid_response} = OpenAI.complete(@request, opts())

    Req.Test.stub(@stub, fn conn ->
      Req.Test.json(conn, ok_body("{\"answer\": \"cut", "length"))
    end)

    assert {:error, :truncated} = OpenAI.complete(@request, opts())
  end

  test "errors never contain the API key or response bodies" do
    Req.Test.stub(@stub, fn conn ->
      conn |> Plug.Conn.put_status(500) |> Req.Test.json(%{"error" => "leaky #{@secret}"})
    end)

    assert {:error, reason} = OpenAI.complete(@request, opts(max_retries: 0))
    refute inspect(reason) =~ @secret
    refute inspect(reason) =~ "leaky"
  end
end
