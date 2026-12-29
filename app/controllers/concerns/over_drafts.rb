# Criar com seu agente (P7-06d), and the dialogs and refusals over it: the drafts his agent wrote, the one he is at (`rascunho`, by its
# name), and what its files say now.
module OverDrafts
  extend ActiveSupport::Concern

  included { helper_method :draft_name, :draft_page }

  private
    # The name the page's address has, or that a dialog of the page's gives back.
    def draft_name = params[:rascunho].to_s.then { it if Brain::Extensions::Declarative.name?(it) }
    def draft_page = settings_extension_request_path(rascunho: draft_name)

    # What the page watches is taken before it reads, so what changes meanwhile is seen by its next look.
    def set_drafts
      @signature = drafts_signature
      @request = t("configurations.extension_requests.show.request")
      @drafts, @left_out, @draft = Extension::Draft.all, Extension::Draft.left_out, Extension::Draft.find(draft_name)
      @reading, @standing = @draft&.reading, @draft&.standing
    end

    # Which drafts there are, and what the disk says of each one's files.
    def drafts_signature
      drafts = [ *Extension::Draft.all, Extension::Draft.find(draft_name) ].compact.uniq(&:name)
      Digest::SHA256.hexdigest(JSON.generate(drafts.map { [ it.name, it.stamp ] }))
    end

    def show_drafts(**)
      set_drafts
      render("configurations/extension_requests/show", **)
    end
end
