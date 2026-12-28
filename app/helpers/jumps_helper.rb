# The jump menu's results (⌘K, E-04): in its dialog each one is an option the keys walk; Perguntar ao Brain loads the
# /ask panel's frame over the page instead of leaving it, and carries what was typed into the panel's box (O-02).
module JumpsHelper
  def jump_result_data(result, query:, listbox:)
    data = listbox ? { navigable_list_target: "item", action: "mouseenter->navigable-list#hoverSelect" } : {}

    if result.kind == :ask
      data.merge(command: "jump-ask", turbo_frame: "ask_panel", ask_question: query.to_s.squish.presence, action: [ data[:action], "click->jump#close" ].compact.join(" "))
    else
      data
    end
  end
end
