require "test_helper"
require "turbo/broadcastable/test_helper"

# Live updates (E-13, spec/04 §7): once a domain change commits, its event tells the owner's open pages, with the
# drawer's entry and a page refresh, on the one stream only the owner's session can open.
class Event::BroadcastableTest < ActiveSupport::TestCase
  include Turbo::Broadcastable::TestHelper

  STREAM = Event::Broadcastable::STREAM

  test "sends the drawer's entry and a refresh once a change commits" do
    streams = capture_turbo_stream_broadcasts(STREAM) do
      @task = acting_as(:agent) { Task.open(title: "Renovar o alvará da vigilância sanitária", prov: "observado", source: "SRC-0007") }
    end

    entry, refresh = streams
    assert_equal [ "prepend", "refresh" ], streams.map { it["action"] }
    assert_equal "activity_list", entry["target"]
    event = @task.events.sole
    assert_equal ActionView::RecordIdentifier.dom_id(event), entry.at_css("template tr")["id"]
    assert_equal "Agente claude-code", entry.at_css("template tr [data-activity-who]").text.squish
    assert_equal "Abriu #{@task.code}", entry.at_css("template tr [data-activity-what]").text.squish
    assert_equal "agent", entry.at_css("template tr")["data-actor"]
    assert_nil refresh["target"]
  end

  test "sends one entry per event and nothing for a change that rolled back" do
    # The edit's entry, and the opening's entry again: its Desfazer no longer holds now that the task changed (E-11).
    streams = capture_turbo_stream_broadcasts(STREAM) do
      acting_as(:owner) do
        task = Task.open(title: "Encomendar fermento natural")
        task.edit(priority: "alta")
      end
    end
    assert_equal %w[ prepend refresh prepend replace refresh ], streams.map { it["action"] }

    rolled_back = capture_turbo_stream_broadcasts(STREAM) do
      acting_as(:owner) do
        Task.transaction do
          Task.open(title: "Comprar sacos de papel")
          raise ActiveRecord::Rollback
        end
      end
    end
    assert_empty rolled_back
  end

  test "escapes an agent's words in the drawer's entry" do
    hostile = %(<script>alert("x")</script><img src=x onerror=alert(1)>)

    streams = capture_turbo_stream_broadcasts(STREAM) do
      Current.set(presence: "agent", actor_name: hostile, quote: %(<b onmouseover="alert(2)">pode</b>)) do
        Task.open(title: hostile, prov: "observado", source: "SRC-0007")
      end
    end

    template = streams.first.at_css("template")
    assert_empty template.css("script, img, b"), "the agent's markup stays text"
    assert_includes template.inner_html, "&lt;script&gt;alert"
    assert_includes template.inner_html, "&lt;img src=x onerror=alert(1)&gt;"
    assert_includes template.text, %(Agente “<script>alert(["]x["])</script><img src=x onerror=alert(1)>”)
  end

  test "renders the entry from the event alone, whoever is present when it goes out" do
    task = Current.set(presence: "agent", actor_name: "claude-code") do
      Task.open(title: "Revisar o contrato do gás", prov: "observado", source: "SRC-0007")
    end
    event = task.events.sole

    entries = [ nil, "owner", "unattended", "system" ].map do |presence|
      Current.reset
      Current.zone = ActiveSupport::TimeZone["America/Sao_Paulo"]
      Current.presence = presence
      capture_turbo_stream_broadcasts(STREAM) { event.send(:broadcast_live) }.first.at_css("template").inner_html
    end

    assert_equal 1, entries.uniq.size
    assert_includes entries.first, ">Agente claude-code</td>"
    assert_includes entries.first, ">Abriu #{task.code}</span>"
  end

  test "keeps quiet inside a bulk write and refreshes once after it" do
    assert_no_turbo_stream_broadcasts STREAM do
      Event.suppressing_turbo_broadcasts do
        acting_as(:owner) { Task.open(title: "Separar as formas de panetone") }
        Event.broadcast_refresh
      end
    end

    assert_equal [ "refresh" ], capture_turbo_stream_broadcasts(STREAM) { Event.broadcast_refresh }.map { it["action"] }
  end

  test "a failed broadcast never fails the change it reports" do
    ActionCable.server.define_singleton_method(:broadcast) { |*| raise IOError, "cable down" }
    task = acting_as(:owner) { Task.open(title: "Trocar a borracha da porta da câmara fria") }

    assert task.persisted?
    assert_equal 1, task.events.count
  ensure
    ActionCable.server.singleton_class.remove_method(:broadcast)
    assert_equal [ IOError ], take_after_commit_errors.map(&:class)
  end
end
