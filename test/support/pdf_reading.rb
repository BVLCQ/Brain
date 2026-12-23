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

  # `program` runs once Brain gave it the word, as bin/brain-pdf-text does; with none, the reader does not even start.
  def with_a_reader(program = nil)
    was = Original::PdfText.script
    Tempfile.create([ "leitor", ".rb" ]) do |file|
      file.write("$stdout.sync = true; puts 'ready'; $stdin.gets\n#{program}") if program
      file.flush
      Original::PdfText.script = file.path
      yield
    end
  ensure
    Original::PdfText.script = was
  end
end
