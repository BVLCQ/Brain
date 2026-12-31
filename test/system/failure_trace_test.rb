require "test_helper"
require "open3"

# What a red system test prints (FailureTrace, #104), from a real one: a child process runs tests that fail on purpose, with
# a browser and a database of its own.
class FailureTraceTest < ActiveSupport::TestCase
  test "tells what the page and the server did before a failure, in order, and what the page held" do
    out = run_child <<~RUBY
      test "fails on purpose" do
        visit dev_session_path
        visit new_task_path
        assert_selector "turbo-cable-stream-source[connected]", visible: :all
        fill_in "Título", with: "Fornada de sábado"
        fill_in "Prazo", with: "31/02"
        click_button "Criar tarefa"
        assert_selector "[data-field=due] [data-field-error]"
        page.execute_script("addEventListener('turbo:load', () => { document.documentElement.dataset.refreshed = '' }, { once: true })")
        Turbo::StreamsChannel.broadcast_refresh_to Event::Broadcastable::STREAM
        assert_selector "html[data-refreshed]", visible: :all
        page.execute_script("history.replaceState({}, '', location.pathname + '?api_token=fermento-abc&code=fermento-def')")
        page.execute_script("document.querySelector('dialog form').insertAdjacentHTML('beforeend', '<input name=\\"provider[api_key]\\" value=\\"fermento-ghi\\"><input type=password name=x value=\\"fermento-jkl\\">')")
        assert_selector "h1", text: "Nunca vem"
      end
    RUBY

    told = [ "typed task[due]", "click Criar tarefa", "submit-start POST /tarefas", "server  POST /tarefas 422, in", "submit-end refused", "before-render morph",
      "render the h1 is the same node", "refresh heard", "visit replace /tarefas/nova" ]
    places = told.map { |line| out.index(line).tap { |place| assert place, "#{line} is not told:\n#{out}" } }
    assert_equal places.sort, places, out
    assert_match(/address: .*h1: "Tarefas"/, out)
    assert_match(/dialog: "Nova tarefa" says data inexistente/, out)
    assert_includes out, 'task[title] = "Fornada de sábado"'
    assert_includes out, 'provider[api_key] = "[FILTERED]"'
    assert_no_match(/fermento-|_brain_session|authenticity_token\] = "[^\[]/, out)
    assert_operator trace_of(out).lines.size, :<=, 60
  end

  test "says why a refresh was left out, and which request has no answer yet" do
    out = run_child <<~RUBY
      test "fails on purpose" do
        visit dev_session_path
        visit new_task_path
        assert_selector "turbo-cable-stream-source[connected]", visible: :all
        gate = Queue.new
        listing = TasksController.instance_method(:create)
        TasksController.define_method(:create) { gate.pop(timeout: 4); listing.bind_call(self) }
        fill_in "Título", with: "Fornada de sábado"
        click_button "Criar tarefa"
        Turbo::StreamsChannel.broadcast_refresh_to Event::Broadcastable::STREAM
        assert_selector "h1", text: "Fornada de sábado", wait: 1
      ensure
        failed = $!
        raise failed if failed
      end
    RUBY

    assert_match(/refresh left out a submit is under way/, out)
    assert_match(/POST \/tarefas came at \d+\.\d+ and has no answer yet/, out)
    assert_match(/submit waiting/, out)
  end

  test "says where the process stood while a request had no answer, though it was answered before the failure" do
    out = run_child <<~RUBY
      test "fails on purpose" do
        visit dev_session_path
        visit new_task_path
        gate = Queue.new
        TasksController.define_method(:create) { gate.pop(timeout: 5.5); head :no_content }
        holder = Thread.new { ActiveRecord::Base.connection_pool.with_connection { gate.num_waiting; sleep 8 } }.tap { it.name = "holder" }
        fill_in "Título", with: "Fornada de sábado"
        click_button "Criar tarefa"
        assert_selector "h1", text: "Nunca vem", wait: 7
      ensure
        holder&.kill
      end
    RUBY

    # The 5,5 s it was held for, and whatever a busy machine adds to them.
    assert_operator out[/server  POST \/tarefas 204, in (\d+) ms/, 1].to_i, :>=, 5_500, out
    assert_match(/POST \/tarefas had no answer after 4 s, and the process stood here:\nthe request's thread, sleep:\n  .*child_test\.rb:\d+:in 'Thread::Queue#pop'/, out)
    assert_match(/^thread holder, sleep:$/, out)
    assert_no_match(/ActionCable-server-worker/, out)
  end

  test "prints nothing for a test that passes, and never hides a failure it cannot tell" do
    out = run_child <<~RUBY
      test "passes" do
        visit rails_health_check_path
        assert true
      end

      test "fails on purpose with no page" do
        visit "about:blank"
        page.driver.browser.define_singleton_method(:execute_script) { |*| raise Selenium::WebDriver::Error::NoSuchWindowError, "gone" }
        flunk "a falha de sempre"
      end
    RUBY

    assert_match(/2 runs, \d+ assertions, 1 failures, 0 errors/, out)
    assert_includes out, "a falha de sempre"
    assert_equal 1, out.scan("What happened in").size, out
    assert_includes out, "the page could not be read"
  end

  private
    def run_child(tests)
      Dir.mktmpdir do |dir|
        file = File.join(dir, "child_test.rb")
        File.write(file, "require \"application_system_test_case\"\n\nclass ChildTest < ApplicationSystemTestCase\n#{tests.indent(2)}end\n")
        out, status = Open3.capture2e({ "DATABASE_URL" => "sqlite3:#{dir}/test.sqlite3", "PARALLEL_WORKERS" => "1" }, "bin/rails", "test", file, chdir: Rails.root.to_s)
        assert_not status.success?, out
        out.force_encoding(Encoding::UTF_8)
      end
    end

    def trace_of(out)
      out[/^What happened in.*?(?=\n\n)/m]
    end
end
