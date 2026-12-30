# What happened, printed when a system test fails, here and in CI (#104): a test that is red once in a hundred runs says
# nothing with "no matches", and by the next run it is gone. The page's last events (failure_trace.js) and the requests the
# server answered, on one clock, then the page as it was: its address, headings, open dialogs and what their fields held.
#
# It lives in the tests alone. The driver puts the listener in the browser, and the server's side is a wrapper around the
# app Capybara runs, so the app neither serves nor knows any of it. A test that passes prints nothing. What the app keeps
# out of its log stays out of here: addresses and fields go through its parameter filter, and no header or cookie is read.
module FailureTrace
  extend ActiveSupport::Concern

  LINES = 60
  WIDTH = 220
  WORDS = %w[ title question answer quote q ].freeze
  SCRIPT = File.read(File.join(__dir__, "failure_trace.js"))

  # The machine's clock, which `travel_to` leaves alone and the browser's agrees with.
  def self.now
    Process.clock_gettime(Process::CLOCK_REALTIME)
  end

  # The app as Capybara serves it, noting what came in and what went out.
  class Server
    KEPT = 80
    # A request with no answer for this many seconds is stuck, and where the process stood then is kept: by the time the test fails
    # it may have gone on, and nothing says what it waited for.
    STUCK = 4
    Request = Struct.new(:came, :line, :status, :left, :thread, :stood)

    @requests, @lock = [], Mutex.new

    class << self
      def note(request)
        @lock.synchronize do
          @requests.push(request).then { it.shift if it.size > KEPT }
          @watch = Thread.new { watch } unless @watch&.alive?
        end
      end

      def since(moment)
        @lock.synchronize { @requests.dup }.select { it.left.nil? || it.left >= moment }
      end

      private
        def watch
          loop do
            sleep 0.5
            stuck = @lock.synchronize { @requests.select { it.left.nil? && it.stood.nil? && FailureTrace.now - it.came > STUCK } }
            stuck.each { it.stood = Standing.of(it.thread) }
          end
        end
    end

    def initialize(app)
      @app = app
    end

    def call(env)
      return @app.call(env) if env["PATH_INFO"].start_with?("/assets/", "/cable")

      request = Request.new(FailureTrace.now, "#{env["REQUEST_METHOD"]} #{ActionDispatch::Request.new(env).filtered_path}", nil, nil, Thread.current)
      self.class.note(request)
      begin
        @app.call(env).tap { |status, *| request.status = status }
      rescue Exception => error # rubocop:disable Lint/RescueException
        request.status = error.class.name
        raise
      ensure
        request.left = FailureTrace.now
      end
    end
  end

  # Where each thread of the process stands, for a request that does not answer: its own first, and then every other that is in the
  # app or in the database, as one of them may have what it waits for.
  module Standing
    TOP, OURS, WHOLE = 3, 12, 60
    TELLS = %r{\A(?:#{Regexp.escape(Rails.root.to_s)}/|.*/gems/(?:activerecord|sqlite3|solid_\w+|turbo-rails)-)}

    def self.of(thread)
      [ thread, *Thread.list.without(thread, Thread.current) ].filter_map do |one|
        frames = one.backtrace.to_a
        kept = frames.first(TOP) | frames.grep(TELLS).first(OURS)
        [ "#{one == thread ? "the request's thread" : "thread #{one.name}"}, #{one.status || "ended"}:", *kept.map { "  #{short(it)}" } ] if one == thread || frames.any?(TELLS)
      end.flatten.first(WHOLE)
    end

    def self.short(frame) = frame.delete_prefix("#{Rails.root}/").sub(%r{\A.*/gems/}, "")
    private_class_method :short
  end

  included do
    # Here, since Rails sets Capybara's app as its own class loads.
    Capybara.app = Server.new(Capybara.app)
    setup :trace_the_page
  end

  # Before Rails closes the page.
  def before_teardown
    puts failure_trace, stuck_requests unless passed? || skipped?
  ensure
    super
  end

  private
    def trace_the_page
      @traced_from = FailureTrace.now
      browser = page.driver.browser
      return if browser.instance_variable_get(:@failure_trace)

      browser.execute_cdp("Page.addScriptToEvaluateOnNewDocument", source: SCRIPT)
      browser.instance_variable_set(:@failure_trace, true)
    end

    # Never the reason a test is red: what cannot be read is said, and the rest is printed.
    def failure_trace
      failed = FailureTrace.now
      seen = begin
        page.evaluate_script("window.failureTrace && window.failureTrace()")
      rescue StandardError => error
        { "unread" => "#{error.class}: #{error.message.lines.first}" }
      end || { "unread" => "it is not a page of the app" }

      report = [ "What happened in #{self.class}##{name}, in seconds since it began (it failed at #{clock(failed)}):" ]
      moments = moments_of(seen["events"]) + answers
      page_now = page_as_it_was(seen)
      room = LINES - report.size - page_now.size
      report += [ *moments.sort_by(&:first).last(room).map { |at, line| "#{clock(at).rjust(8)}  #{line}" }, *page_now ]
      "\n#{report.map { it.gsub(/[[:cntrl:]]+/, " ").truncate(WIDTH) }.join("\n")}\n\n"
    rescue StandardError => error
      "\nWhat happened in #{name} could not be told: #{error.class}: #{error.message}\n\n"
    end

    # Apart from the trace and its room: rare, and the one thing that tells what a request waited for.
    def stuck_requests
      Server.since(@traced_from).select(&:stood).map do |request|
        "#{request.line} had no answer after #{Server::STUCK} s, and the process stood here:\n#{request.stood.map { it.truncate(WIDTH) }.join("\n")}\n\n"
      end
    rescue StandardError => error
      "Where a request stood could not be told: #{error.class}: #{error.message}\n\n"
    end

    def moments_of(events)
      Array(events).filter_map do |at, what, about, url|
        at /= 1000.0
        [ at, [ "page   ", what, about.presence, filtered(url).presence ].compact.join(" ") ] if at >= @traced_from
      end
    end

    def answers
      Server.since(@traced_from).map do |request|
        if request.left
          [ request.left, "server  #{request.line} #{request.status}, in #{((request.left - request.came) * 1000).round} ms" ]
        else
          [ FailureTrace.now, "server  #{request.line} came at #{clock(request.came)} and has no answer yet" ]
        end
      end
    end

    def page_as_it_was(seen)
      return [ "the page could not be read: #{seen["unread"]}" ] if seen["unread"]

      state = { "submit" => seen["submit"], "visit" => seen["visit"], "focus on" => seen["focus"], "page" => ("busy" if seen["busy"]) }.compact.map { |name, value| "#{name} #{value}" }
      dialogs = seen["dialogs"].flat_map do |dialog|
        [ "dialog: #{dialog["title"].inspect}#{" says #{dialog["errors"].join(" | ")}" if dialog["errors"].any?}",
          *dialog["fields"].reject { |_, value, _| value.blank? }.first(20).map { |name, value, off| "  #{name} = #{held(name, value).inspect}#{" (disabled)" if off}" } ]
      end
      [ "address: #{filtered(seen["address"])} · h1: #{seen["headings"].map(&:inspect).join(", ").presence || "none"} · #{state.join(" · ")}",
        *("toasts: #{seen["toasts"].map(&:inspect).join(", ")}" if seen["toasts"].any?), *dialogs.first(LINES / 2) ]
    end

    # An address without its host, and with what the app filters from its own log filtered.
    def filtered(url)
      path = url.to_s.sub(%r{\Ahttps?://[^/]+}, "")
      path.gsub(/([?&])([^=&#]+)=([^&#]*)/) { "#{$1}#{$2}=#{filter.filter($2 => $3).values.first}" }
    end

    # What a field held, unless the app filters its name, or it is a credential's plain `value`. The app filters the owner's
    # words too (WORDS); a test's are made up, and they are what a red test needs told.
    def held(name, value)
      return value if name[/\w+(?=\]?\z)/].in?(WORDS)

      kept = filter.filter(Rack::Utils.parse_nested_query("#{CGI.escape(name)}=x")).to_s.exclude?("[FILTERED]")
      kept && !name.match?(/\bvalue\]?\z/) ? value : "[FILTERED]"
    end

    def filter
      @filter ||= ActiveSupport::ParameterFilter.new(Rails.application.config.filter_parameters)
    end

    def clock(moment)
      format("%.3f", moment - @traced_from)
    end
end
