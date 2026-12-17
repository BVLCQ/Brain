# The timeouts each connection is opened with, as Net::HTTP.start is handed them, for the tests of per-call timeouts and
# deadlines (P5-05): the connection still goes through WebMock, so the stubs answer it as usual.
module HttpTimeouts
  def capturing_http_timeouts
    seen = []
    http = Net::HTTP
    own = http.singleton_methods(false).include?(:start)
    original = http.method(:start)
    http.define_singleton_method(:start) do |*args, **options, &block|
      seen << options.slice(:open_timeout, :read_timeout, :write_timeout)
      original.call(*args, **options, &block)
    end
    yield
    seen
  ensure
    own ? http.define_singleton_method(:start, original) : http.singleton_class.send(:remove_method, :start)
  end
end
