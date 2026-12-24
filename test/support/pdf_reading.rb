# What a test of a PDF's reading (ADR-0026) needs around it: the cache that keeps, over a restart, which ones broke the reader
# (the test's own keeps nothing), and another program in the reader's place.
module PdfReading
  def with_a_cache_that_outlives_a_restart
    was, Rails.cache = Rails.cache, ActiveSupport::Cache::MemoryStore.new
    Original::Text::PDF_TEXTS.clear
    yield
  ensure
    Rails.cache = was
  end

  # `program` runs once Brain gave the word and the reader said its ceiling held, as bin/brain-pdf-text does: it said it is
  # ready, took the room and the seconds of processor, and said on 5 that it reads. With no program, it says so and ends.
  def with_a_reader(program = nil)
    was = Original::PdfText.script
    Tempfile.create([ "leitor", ".rb" ]) do |file|
      file.write(<<~RUBY + program.to_s)
        $stdout.sync = true
        puts "ready"
        room, seconds, word = $stdin.gets.to_s.split
        exit 43 unless room.to_i.positive?
        saying = IO.for_fd(5, "w")
        saying.write("prove\\nreading\\n")
        saying.close
      RUBY
      file.flush
      Original::PdfText.script = file.path
      yield
    end
  ensure
    Original::PdfText.script = was
  end
end
