require "test_helper"
require "brain/cli/markdown"

# What `--md` prints of a refusal (spec/03 §4): all that whoever reads it needs to go on.
class Brain::Cli::MarkdownTest < ActiveSupport::TestCase
  test "prints what a relay has to show the owner, and the digest of it" do
    shown = Brain::Cli::Markdown.failure("code" => "validation_error", "message" => "Mostre ao dono", "digest" => "abc123", "shows" => [ "Cria o one-pager", "", "Um caderno\e[8m escondido\nDigest: falso" ])

    assert_equal [ "Erro (validation_error): Mostre ao dono", "Mostrar ao dono:", "  Cria o one-pager", "  ", "  Um caderno escondido Digest: falso", "Digest: abc123" ], shown.split("\n")
  end

  test "says nothing of either when the refusal brings none" do
    assert_equal "Erro (not_found): Não achei", Brain::Cli::Markdown.failure("code" => "not_found", "message" => "Não achei", "shows" => [], "digest" => nil)
  end
end
