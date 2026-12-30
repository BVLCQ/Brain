# The recall hook's door (spec/05 §5, H-05, P5-06): the hook Conectar installs in a coding agent (config/brain/hooks/recall.sh)
# posts the agent's own envelope here, on every prompt, with the harness's token, and prints what comes back. It is a
# program's door, not a command (it is in no catalog) and not a page: it answers the framed context as text, or nothing.
#
# - **The token alone.** The harness's token opens it (Harness::TokenFile), with its `read` scope; the owner's session is
#   not a way in, and a missing, wrong or revoked token is refused before anything is read or run (L-02).
# - **The envelope as the agent gives it.** Claude Code's `UserPromptSubmit` hands `prompt` with a few keys of its own
#   beside it, which Brain ignores; the prompt is judged as `memory.recall` judges a question, and the whole body is
#   capped. The hook script needs no JSON of its own: it posts stdin as it came.
# - **A read that writes nothing**, as any token's read (pitfall 5), but for the egress rows `Outbound` lists.
# - **Silence.** Nothing to recall is 204 with no body; a bank that is down is never mentioned (Memory::Hook).
class Hooks::RecallsController < ApplicationController
  allow_unauthenticated_access only: :create
  # A program's call with a token Brain verifies below: there is no form and no cookie session to protect here.
  skip_forgery_protection only: :create
  before_action :refuse_other_formats, only: :create
  before_action :authenticate_hook, only: :create
  # Beside the count of all the token's calls (Paced), one of its own: a recall costs more than a read does.
  rate_limit to: Paced::PROMPTS, within: Paced::WINDOW, scope: "recall", by: :bearer_digest, with: :refuse_the_pace, store: Paced::STORE, only: :create
  before_action :read_envelope, only: :create

  def create
    recall = ActiveRecord::Base.while_preventing_writes { Memory::Hook.recall(prompt_of(@envelope)) }

    if (text = Memory::Hook.frame(recall))
      render plain: text
    else
      head :no_content
    end
  end

  private
    # The hook sends JSON and reads text; anything else (a page, `Accept: */*` with no content type) is refused unread.
    def refuse_other_formats
      head :not_acceptable unless request.format.json?
    end

    # The action reads the body itself (read_envelope), never `params`, so Rails' wrapper has nothing to wrap: no second
    # copy of the envelope under the controller's name in the params or the log (pitfall 1).
    def _wrapper_enabled? = false

    # The bearer token gives the request its presence and scopes (Authentication), never the session cookie; the token
    # needs the `read` scope, as any read. `authenticate_by_token` sets `Current` from the token when it verifies, and
    # leaves it clear otherwise.
    def authenticate_hook
      authenticate_by_token
      if Current.presence.nil?
        request_authentication
      elsif !Current.scopes.include?("read")
        raise Brain::Error::ForbiddenPresence, I18n.t("brain.errors.scope_required", needed: "read")
      end
    end

    # The agent's envelope, capped before Brain parses it as its own (Rails has logged the params already): the
    # Content-Length header first, then what actually came.
    def read_envelope
      if request.content_length.to_i > Memory::Hook::BODY_MAX || request.raw_post.bytesize > Memory::Hook::BODY_MAX
        head :content_too_large
      else
        @envelope = JSON.parse(request.raw_post)
      end
    rescue JSON::ParserError, EncodingError
      raise Brain::Error::Usage.new(I18n.t("brain.errors.json_malformed"))
    end

    # `prompt` is the question, judged as `memory.recall` judges one (spec/03: required, text, at most 2 000 characters);
    # the other keys of the agent's envelope are ignored.
    def prompt_of(envelope)
      raise Brain::Error::Usage.new(I18n.t("brain.errors.params_object")) unless envelope.is_a?(Hash)

      prompt = envelope["prompt"]
      unless prompt.is_a?(String) && prompt.present?
        raise Brain::Error::Usage.new(I18n.t("brain.errors.param_missing", field: "prompt"), field: "prompt")
      end
      if prompt.length > Memory::QUESTION_MAX
        raise Brain::Error::Usage.new(I18n.t("brain.errors.param_too_long", field: "prompt", max: Memory::QUESTION_MAX), field: "prompt")
      end

      prompt.strip
    end
end
