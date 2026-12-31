# The tree in Objetivos e projetos' editor as he sent it, for what acts on it: its creation, and a draft that joins it.
module Setup::TypedTree
  extend ActiveSupport::Concern

  KEYS = %w[ goals onward reason ].freeze

  private
    def setup = @setup ||= Setup.new
    def step = setup.find("planejamento")

    def tree
      @typed_tree ||= Setup::Tree.new(goals: given["goals"])
    rescue ArgumentError
      raise ActionController::BadRequest
    end

    # An editor with no line in it sends no tree at all.
    def given
      @sent ||= params.fetch(:tree) { ActionController::Parameters.new }.then do |sent|
        raise ActionController::BadRequest unless sent.is_a?(ActionController::Parameters) && (sent.keys - KEYS).empty?
        sent.to_unsafe_h
      end
    end

    # The editor in sight, with the lines of `@tree` in it, and what was refused of them or the draft that joined them.
    def editor_streams(refusal: nil, joined: nil)
      [ turbo_stream.replace("setup-ways", partial: "setup/steps/plan_ways", locals: { way: "mao" }),
        turbo_stream.replace("setup-tree", partial: "setup/steps/tree", locals: { tree: @tree, refusal:, joined: }) ]
    end
end
