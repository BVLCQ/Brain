# What Brain knows of one opportunity's one-pager, worked out from the runs of the door, the oldest first (Doors::OnePager), as of its folder
# (Doors::Folder::Standing): only a look says what is there.
class Doors::OnePager::Standing
  # `state` is Doors::OnePager::Place's; `id` the Doc Brain knows; `detail` the Detalhamento he last approved; `seen_at` when an agent last looked;
  # `known_at` when one last saw a Doc, or created one.
  attr_reader :state, :id, :detail, :seen_at, :known_at

  class << self
    # Each opportunity's, by its code: of the ones the door ever had to do with, whatever the folder.
    def all(door, runs: Doors::OnePager::Sending.runs(door))
      payloads = runs.order(:id).map { it.arguments["payload"] }.index_by { Approval.digest(it) }
      return {} if payloads.empty?

      rows = EgressEntry.door_runs.where(door:, payload_digest: payloads.keys).includes(:attempt).order(:id)
      rows.group_by { payloads[it.payload_digest]["code"] }.transform_values { |runs| new(runs.map { [ it, payloads[it.payload_digest] ] }) }
    end

    def of(door, code) = all(door, runs: Doors::OnePager::Sending.runs(door, code)).fetch(code) { new([]) }
  end

  def initialize(runs)
    @state, @seals, @places = "none", {}, {}
    runs.each do |run, payload|
      case run.kind
      when Doors::OnePager::LOOK then look(run)
      when Doors::OnePager::TEXT then wrote(run, payload)
      else ask(run, payload) if payload["act"] == Doors::OnePager::MAKE
      end
    end
  end

  def there? = state == "there"
  def empty? = state == "empty"
  # Whether the one that is there is one Brain created: any other is not Brain's to undo, nor to write in.
  def mine? = (there? || empty?) && @seals.key?(id)
  # The digest of what Brain left in it, and of nothing while it is empty.
  def seal = empty? ? Doors::OnePager.empty_seal : @seals[id]
  # Where Brain created it, and what it called it.
  def place = @places[id]
  # Whether one was asked for and nothing read since says whether it was created.
  def unsure? = @asked.present?

  private
    def look(run)
      return unless run.attempt&.ok?

      place = Doors::OnePager.place(run.attempt.report, id)
      @seen_at = run.attempt.created_at
      # The look of the yes that asked for it, which does not find it, does not say that it is not there: Drive's search may be late.
      return if place.state == "none" && @asked == run.approval_id

      @state, @id, @asked = place.state, place.id, nil
      @known_at = @seen_at unless place.state == "none"
    end

    def ask(run, payload)
      @asked, @detail = run.approval_id, payload["detail"]
      return unless (made = run.attempt&.report.to_h["written"]&.first)

      @seals[made] = Doors::OnePager.empty_seal
      @places[made] = payload.slice("root", "folder", "name")
      @id, @known_at = made, run.attempt.created_at
    end

    # From here on the Doc is empty, or has this text, whatever the agent answered.
    def wrote(run, payload)
      @detail = payload["detail"]
      doc = run.attempt&.report.to_h["filled"] || id
      @seals[doc] = Doors::OnePager.seal(Doors::OnePager::Layout.new(payload).text) if @seals.key?(doc)
    end
end
