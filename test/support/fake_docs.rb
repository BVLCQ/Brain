# Google Drive and an agent that does with it exactly what the `drive_doc` prompt asks, for exports sent to Drive (P6-03d): no
# connector is ever called. `docs` is what is there ({ id => { revision:, text:, trashed: } }). `dies` stops the agent right
# `:before` or right `:after` it wrote; `bends` changes its answer on the way back.
module FakeDocs
  include ConnectedAgent, ExportFixtures

  FOLDER_ID = "1PastaDaPadaria_demo"
  LINK = "https://drive.google.com/drive/folders/#{FOLDER_ID}?usp=sharing".freeze

  attr_accessor :dies, :bends

  def docs = @docs ||= {}
  def doc = docs.values.sole

  # The Google extension on, its Docs door his, and Claude Code connected and answering for the fake Drive.
  def open_the_drive
    @harness_machine.install_program("claude-code")
    connect_agent
    acting_as(:owner) { Extension.turn_on("google", consent: %w[ docs ]) } unless Brain::Extensions.on?("google")
    @harness_machine.answer = ->(call) { answered(writing(JSON.parse(call.argv[2][/^\{.*\z/m]))) }
  end

  def runs_of_the_agent = @harness_machine.calls.count { it.argv.first.end_with?("/claude") }

  # An export he asked to send, his yes to it, and its run to the end.
  def to_drive(title = nil, **) = export(title, drive: LINK, **)

  def send_it(export) = approve(export).tap(&:execute_now).reload

  def approve(export, as: :owner, quote: nil, **)
    acting_as(as) { Current.set(via: as == :owner ? "ui" : "mcp", quote:) { fresh(export).approve(**) } }
  end

  # As another request reads it: nothing remembered.
  def fresh(export) = Export.find(export.id).drive
  def text_of(export) = export.kept_text("md").force_encoding("UTF-8")

  private
    def writing(asked)
      raise Interrupt if dies == :before

      id = asked["document"]
      there = docs[id] unless id && docs[id]&.fetch(:trashed, false)
      if id && there.nil? && !asked["create_if_gone"]
        { status: "falhou", reason: "sumiu" }
      elsif there && there[:revision] != asked["expects"]
        { status: "falhou", reason: "mudou", file: read(id) }
      else
        id = "1DocDaPadaria_demo_#{docs.size + 1}" unless there
        (docs[id] ||= { folder: asked["folder"], title: asked["title"] }).merge!(revision: "rev-#{SecureRandom.hex(4)}", text: asked["content"].chomp + "\n\n")
        raise Interrupt if dies == :after

        { status: "ok", file: read(id) }
      end
    end

    def read(id) = { id:, revision: docs[id][:revision], text: docs[id][:text] }

    def answered(document)
      document = bends.call(document) if bends
      out = JSON.generate({ type: "result", subtype: "success", session_id: SecureRandom.uuid, is_error: false, permission_denials: [], result: JSON.generate(document) })
      FakeHarnessMachine::Result.new(ok: true, out:, code: 0, timed_out: false)
    end
end
