# None of his words reaches the log (spec/01 §8). `filter_parameters` lists the names of what is his in the params, in the
# rows and in the statements; a list has not the param of tomorrow, so a request's params are judged by a rule besides,
# from what each command declares (Brain::Commands::Logged). The rule is the requests' alone: a row's `inspect` keeps its
# columns, and the log has no row.
module WordsOutOfTheRequestLog
  def parameter_filter
    @parameter_filter ||= Brain::Commands::Logged::Filter.new(super)
  end

  private
    # As Rack reads it: a `;` is a character of the value, and what has no `=` is a text with no name.
    def filtered_query_string
      query_string.split("&").map do |part|
        name, value = part.split("=", 2)
        value ? parameter_filter.filter(name => value).first.join("=") : Brain::Commands::Logged::MASK
      end.join("&")
    end
end

ActionDispatch::Request.prepend WordsOutOfTheRequestLog

# A job's arguments: a record is written by its class and id, and a text only when it is a code, a date or a number.
# An error it met is written by its class and its place: the message quotes the file, the name or the answer it was about.
module TextsOutOfTheJobLog
  %i[ enqueue enqueue_at perform enqueue_retry retry_stopped discard step ].each do |name|
    define_method(name) { |event| super(unsaid(event)) }
  end

  private
    def unsaid(event)
      errors = { exception_object: event.payload[:exception_object] || event.payload[:job]&.enqueue_error, error: event.payload[:error] }.compact
      errors.any? ? event.dup.tap { it.instance_variable_set(:@payload, event.payload.merge(errors.transform_values { |error| Brain::Commands::Logged.unsaid(error) })) } : event
    end

    def format(argument)
      argument.is_a?(String) && !Brain::Commands::Logged.shaped?(argument) ? Brain::Commands::Logged::MASK : super
    end
end

# A file of his is stored under its name (P-05), and a note's is its first words: the log has the folder, the year, the
# month and the kind. Active Storage's own random keys stay whole.
module NamesOutOfTheStorageLog
  RANDOM = /\A[a-z0-9]{28}\z/
  FOLDER = %r{\A\d{4}/\d{2}/[a-z-]+/}

  def service_delete_prefixed(event) = super(unnamed(event, :prefix))
  def service_url(event) = super(unnamed(event, :url))

  private
    def key_in(event) = unnamed_key(super)

    def unnamed(event, field)
      event.dup.tap { it.instance_variable_set(:@payload, event.payload.merge(field => unnamed_key(event.payload[field]))) }
    end

    def unnamed_key(key) = RANDOM.match?(key.to_s) ? key : "#{key.to_s[FOLDER]}#{ActiveSupport::ParameterFilter::FILTERED}"
end

# A file handed over is told by the request that asked for it, never by its name or its path.
module NamesOutOfTheSentLog
  def send_file(event) = info { "Sent file (#{event.duration.round(1)}ms)" }
  def send_data(event) = info { "Sent data (#{event.duration.round(1)}ms)" }
end

# The queue's own lines of an error, of a job's or of its threads'.
module MessagesOutOfTheQueueLog
  private
    def formatted_error(error) = "#{error.class} #{Brain::Commands::Logged.place(error)}".strip
end

Rails.application.config.after_initialize { SolidQueue::LogSubscriber.prepend MessagesOutOfTheQueueLog }
ActiveSupport.on_load(:active_job) { ActiveJob::LogSubscriber.prepend TextsOutOfTheJobLog }
ActiveSupport.on_load(:active_storage_blob) { ActiveStorage::LogSubscriber.prepend NamesOutOfTheStorageLog }
ActiveSupport.on_load(:action_controller) { ActionController::LogSubscriber.prepend NamesOutOfTheSentLog }
