# What tried to leave this machine while a block ran (J-07, R4), for the privacy suite. It answers every request to another
# host itself, as a machine with no network does, so code that swallows the error is caught too, and nothing goes: each such request, by whatever client WebMock
# sees; each row of the register for a host outside, a refused one too, as a page that only tries is a page that would; and
# each program started that is not one of `PROGRAMS`, whatever the way it is started, for an agent or a `git` reaches the world by itself. Sockets opened by
# hand are `test/static/outbound_only_test.rb`'s.
module Leaving
  # Programs Brain starts that open no connection, each with what it is for.
  PROGRAMS = { "ps" => "whether a process is alive", "sysctl" => "when the machine started", "df" => "how much room a backup has",
    "brain-pdf-text" => "the reader of a PDF, by the name its keeper has" }.freeze

  # Every program started in this process, by whatever way Ruby has: a hook put once, that adds nothing when nobody listens.
  module Started
    mattr_accessor :names

    # What a command line starts: the program itself, or, of a shell or an `env`, what it is told to run.
    def self.note(argv)
      return unless names

      words = argv.reject { it.is_a?(Hash) }.flatten.grep(String)
      words = words.first.split if words.one?
      name = File.basename(words.first.to_s)
      return names.push(name) unless %w[ sh bash zsh env nice nohup ].include?(name)

      rest = words.drop(1).drop_while { it.start_with?("-") || it.include?("=") }
      # `sh -c script name …`: the script goes by the name it is given, or by its first word.
      names.push(words.include?("-c") && rest[1] ? rest[1] : File.basename(rest.first.to_s.split.first || name))
    end

    # `system` and its like are every object's own, and private; Kernel and Process answer them to anybody.
    WAYS = %i[ spawn system ` exec ].freeze
    Private = Module.new { WAYS.each { |way| private define_method(way) { |*argv, **options, &block| Started.note(argv); super(*argv, **options, &block) } } }
    Public = Private.dup.tap { it.send(:public, *WAYS) }
    Pipes = Module.new { define_method(:popen) { |*argv, **options, &block| Started.note(argv); super(*argv, **options, &block) } }

    def self.listen
      return if Kernel.include?(Private)

      Kernel.prepend(Private)
      [ Kernel, Process ].each { it.singleton_class.prepend(Public) }
      IO.singleton_class.prepend(Pipes)
    end
  end

  def leaving
    Started.listen
    Started.names = programs = []
    seen, last = [], EgressEntry.maximum(:id).to_i
    stub = stub_request(:any, ->(uri) { !Outbound::Destination.new(URI(uri.to_s)).local? }).to_return do |request|
      seen << [ "request", request.uri.host ]
      raise Errno::ECONNREFUSED, "nothing leaves in a test"
    end

    yield
    seen + EgressEntry.remote.where("id > ?", last).pluck(:purpose, :host) + (programs - PROGRAMS.keys).map { [ "program", it ] }
  ensure
    Started.names = nil
    WebMock::StubRegistry.instance.remove_request_stub(stub) if stub
  end
end
