require "test_helper"

# The probe of a connection (P6-01a, spec/06 §4, ADR-0007, P0-07): the agent's answer parsed tolerantly and stored as
# data, one immutable row per probe; the capabilities read from the stored inputs, never from the connector's name; a
# door's availability judged by the last ok probe's list; and the boundaries — unicode in a name and an input stored
# whole, an answer with none of Google's tools as no answer, a rambling answer capped, no control character kept. The scan cap is asserted by
# its mechanism, never by a wall clock (review-pitfalls.md 30: a wall-clock bound on this machine flakes with load,
# not with the code — the bound here read 2.41 s and 3.55 s under a parallel lane and failed three full gates,
# apps/brain #39); a real budget belongs in test/performance/, not in the suite.
class Connections::ProbeTest < ActiveSupport::TestCase
  include ProbedConnector
  test "reads the document whole out of the prose and fences around it, skipping what is no tool" do
    answer = %(Claro! Aqui está:\n\n```json\n{"tools": [ {"name": "mcp__claude_ai_Google_Drive__create_file",
      "inputs": ["title", "textContent"]}, {"name": "mcp__claude_ai_Google_Calendar__create_event", "inputs": []},
      {"nome": "sem name"}, "uma string", 42 ]}\n```\n\nEspero que ajude!)

    probe = Connections::Probe.read(answer, connection: "google")

    assert probe.ok?
    assert_equal [ "mcp__claude_ai_Google_Drive__create_file", "mcp__claude_ai_Google_Calendar__create_event" ], probe.tool_names
    assert_equal [ "title", "textContent" ], probe.tools.first["inputs"]
    assert_empty probe.tools.second["inputs"]
  end

  test "reads a falhou row when the answer carries no tools list, with Brain's words and none of the agent's" do
    probe = Connections::Probe.read("Não sei do que você está falando, mas vou te contar uma história longa…", connection: "google")

    assert_not probe.ok?
    assert_equal "falhou", probe.status
    assert_empty probe.tools
    assert_equal I18n.t("connections.probe.failures.unreadable"), probe.message
    assert_not_includes probe.message, "história"
  end

  test "stores unicode line separators whole in a name and an input" do
    probe = Connections::Probe.read(%({"tools": [{"name": "mcp__claude_ai_Google_Drive__update_file x  ",
      "inputs": ["content   file"] }]}), connection: "google")

    assert probe.ok?
    assert_equal "mcp__claude_ai_Google_Drive__update_file x  ", probe.tools.first["name"]
    assert_equal [ "content   file" ], probe.tools.first["inputs"]
  end

  test "keeps no control character and nothing over the caps" do
    answer = %({"tools": [ {"name": "mcp__google__bad\\u0000name"}, {"name": "mcp__google__#{"m" * 200}"}, {"name": "mcp__google__ok", "inputs": ["bad\\u0007input"]},
      {"name": "mcp__google__ok", "inputs": ["#{"i" * 80}"]} ]} #{"{\"tools\": [{\"name\": \"mcp__google__overflow\"}]}" * 100})

    probe = Connections::Probe.read(answer, connection: "google")

    assert probe.ok?
    assert_equal %w[ mcp__google__ok ] * 2, probe.tool_names, "no name with a control character, none over the cap; the overflow answer is capped away"
    assert_equal [ [], [] ], probe.tools.map { |tool| tool["inputs"] }, "no input with a control character, none over the cap"
  end

  test "reads a document that closes just inside the scan cap" do
    # The scan of an answer works on the first SCAN_MAX characters only (the fix round of PR #33): a document that
    # closes inside the cap is still an answer, however long the padding before it is.
    document = %({"tools": [{"name": "mcp__claude_ai_Google_Calendar__create_event"}]})
    answer = "x" * (Connections::Probe::SCAN_MAX - document.length) + document

    probe = Connections::Probe.read(answer, connection: "google")

    assert probe.ok?, "a document that closes inside the scan cap is read, whatever the padding before it"
    assert_equal [ "mcp__claude_ai_Google_Calendar__create_event" ], probe.tool_names
  end

  test "judges a multi-MB brace-padded answer in work bounded by the scan cap, and a document padded past the cap is no answer" do
    # 300 unclosed braces just inside the cap, the document beyond it: uncapped, every brace scans the whole
    # multi-MB answer (O(n²) over agent-controlled text, the review of PR #33); capped, the work ends with the cap.
    # The falhou below is the proof the cap fired — uncapped, the padded document would parse and the probe be ok.
    # No wall clock is asserted here (review-pitfalls.md 30, apps/brain #39): the cap is the mechanism, pinned from
    # both sides — a document that closes inside the cap reads, one padded past it does not — and a real budget
    # belongs in test/performance/, not in the suite.
    answer = "#{"x" * 980_000}#{"{" * 300}#{"x" * 1_300_000}" + %({"tools": [{"name": "mcp__claude_ai_Google_Calendar__create_event"}]})

    probe = Connections::Probe.read(answer, connection: "google")

    assert_equal "falhou", probe.status, "a document past the scan cap is no answer Brain reads"
    assert_equal I18n.t("connections.probe.failures.unreadable"), probe.message
  end

  test "a probe run still queued or running keeps the connection's Sondar disabled; a finished one or another connection's does not" do
    assert_not Connections::Probe.probe_active?

    acting_as(:owner) { Run.start(:connection_probe, arguments: { connection: "google" }) }
    run = Run.find_by!(kind: "connection_probe")
    assert Connections::Probe.probe_active?, "the queued probe run keeps Sondar disabled"

    acting_as(:owner) { run.update!(status: Run::STATUSES[:succeeded]) }
    assert_not Connections::Probe.probe_active?, "a finished probe run frees Sondar"

    acting_as(:owner) { Run.start(:connection_probe, arguments: { connection: "outro" }) }
    assert_not Connections::Probe.probe_active?, "another connection's unfinished run is not this connection's"
  end

  test "reads an empty tool list, one with nothing that is a tool, or with another connector's alone, as no answer" do
    %w[ {"tools":[]} {"tools":[{"nome":"x"},42]} {"tools":[{"name":"mcp__claude_ai_Slack__slack_read_channel"},{"name":"mcp__demo__google_search"},{"name":"Bash"}]} ].each do |answer|
      probe = Connections::Probe.read(answer, connection: "google")

      assert_equal [ "falhou", I18n.t("connections.probe.failures.nothing"), [] ], [ probe.status, probe.message, probe.tools ], answer
    end
  end

  test "keeps Google's tools alone, Gmail's among them, whatever else he has connected" do
    gmail, drive = "mcp__claude_ai_Gmail__search_threads", "mcp__google-drive__create_file"
    probe = Connections::Probe.read(JSON.generate(tools: [ "mcp__claude_ai_Slack__slack_send_message", gmail, drive ].map { { name: it } }), connection: "google")
    assert_equal [ true, [ gmail, drive ], [ gmail, drive ] ], [ probe.ok?, probe.tool_names, probe.tools.pluck("name") ]

    kept = probed([ "mcp__claude_ai_Slack__slack_send_message", gmail ])
    assert_equal [ true, [ gmail ] ], [ kept.ok?, kept.tool_names ], "of a row from before, too"
  end

  test "trusts none kept as ok with no tool, before the check could see his connector: no door is refused or offered by it" do
    setting = DoorSetting.new(door: "drive", enabled: true)
    [ [], %w[ mcp__claude_ai_Slack__slack_send_message ] ].each do |tools|
      kept = probed(tools)

      assert_not kept.ok?
      assert_equal [ :failed, I18n.t("connections.probe.failures.nothing") ], kept.availability_of(setting)
      assert_nil Connections::Probe.missing_tools(setting.tools, "google")
      assert_nil Connections::Probe.last_answer("google")
    end
    answered = probed(setting.tools)
    probed([])
    assert_equal answered, Connections::Probe.last_answer("google")
    assert_nil probed([], status: "falhou").message, "one that failed says only what it said"
  end

  test "the capabilities come from the stored inputs, never from the connector's or the agent's name" do
    probe = Connections::Probe.read(%({"tools": [
      {"name": "mcp__claude_ai_Google_Drive__update_file", "inputs": ["fileId", "etag"]},
      {"name": "mcp__claude_ai_Google_Calendar__create_event", "inputs": ["summary", "startTime"]} ]}), connection: "google")

    assert_not probe.capability?("replace_file_content"), "no content input on update_file, as P0-07 recorded"
    assert_not probe.capability?("private_event_mark"), "no extendedProperties on create_event, as P0-07 recorded"

    renamed = Connections::Probe.read(%({"tools": [{"name": "mcp__google-da-padaria__update_file", "inputs": ["content"]}]}), connection: "google")

    assert renamed.capability?("replace_file_content"), "the same input under another connector's name carries it"
  end

  test "a door is available when the last ok probe lists every tool, unavailable with the missing ones, unprobed with no ok probe" do
    setting = DoorSetting.new(door: "drive", enabled: true)
    DoorSetting.declared # warm the registry
    tools = setting.tools
    assert_not_empty tools, "the drive door declares its tools"

    ok = probed(tools)
    assert_equal [ :available, nil ], ok.availability_of(setting)

    falhou = probed([], status: "falhou", message: "a resposta não veio")
    assert_equal [ :failed, "a resposta não veio" ], falhou.availability_of(setting)

    fewer = probed(tools.first(2))
    state, missing = fewer.availability_of(setting)
    assert_equal :unavailable, state
    assert_equal tools.drop(2).join(", "), missing

    assert_equal [ :unprobed, nil ], Connections::Probe.new(status: "ok", tools: []).availability_of(setting)
  end

  test "the door runner's guard names the tools a successful probe no longer finds, and refuses nothing without one" do
    setting = DoorSetting.new(door: "drive")
    tools = setting.tools
    missing = probed(tools.first(1))

    assert_equal tools.drop(1), Connections::Probe.missing_tools(tools, "google")
    assert_nil Connections::Probe.missing_tools(tools, "encomendas"), "a connection never probed judges nothing"

    probed([], status: "falhou")
    assert_nil Connections::Probe.missing_tools(tools, "google"), "the newest probe failed: its connection's state is unknown, and it judges nothing"

    probed(tools)
    assert_nil Connections::Probe.missing_tools(tools, "google")
  end

  test "a row is never changed once written" do
    probe = Connections::Probe.create!(connection: "google", status: "ok", tools: [ { "name" => "mcp__claude_ai_Google_Docs__update_doc", "inputs" => [] } ])

    assert probe.readonly?
    assert_raises(ActiveRecord::ReadOnlyRecord) { probe.update!(status: "falhou") }
  end

  test "a probe of a connection is a slug of an extension's own, and its status is ok or falhou" do
    probe = Connections::Probe.new(connection: "Google!", status: "talvez", tools: [])

    assert_not probe.valid?
    assert probe.errors.where(:connection).present?
    assert probe.errors.where(:status).present?
    assert_empty probe.errors.where(:tools)
  end
end
