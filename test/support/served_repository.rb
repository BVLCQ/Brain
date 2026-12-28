require "support/git_fixtures"

# Public repositories of others in tests (P7-06): real ones, in a temporary folder, whose answers are git's own (`git upload-pack`, as
# GitHub runs it), given to Brain's request by WebMock. Nothing leaves, and what Brain reads is what git really writes.
module ServedRepository
  extend ActiveSupport::Concern
  include GitFixtures

  REPO = "https://github.com/padaria-demo/pedidos"

  included do
    setup { @repositories = Pathname(File.realpath(Dir.mktmpdir("repositorios-demo"))) }
    teardown { FileUtils.rm_rf(@repositories) }
  end

  # A repository whose commit has the files of `folder` under `subdir`, and `beside` them others. Answers the commit's sha. The same
  # `repo` again is one more commit.
  def commit_package(folder, repo: REPO, subdir: "extensao", beside: { "README.md" => "# Pedidos\n" }, message: "Uma versão")
    work = repository(repo)
    FileUtils.rm_rf(work.join(subdir))
    FileUtils.mkpath(work.join(subdir))
    FileUtils.cp_r("#{folder}/.", work.join(subdir))
    beside.each { |path, text| work.join(path).tap { it.dirname.mkpath }.binwrite(text) }
    commit_all(work, message)
  end

  def repository(repo)
    @repositories.join(repo.delete_prefix("https://").tr("/", "-")).tap { |work| git!(@repositories, "init", "--quiet", work) unless work.exist? }
  end

  def commit_all(work, message = "Uma versão")
    git!(work, "add", "--all", "--force")
    git!(work, "commit", "--quiet", "--allow-empty", "-m", message)
    git!(work, "rev-parse", "HEAD").strip
  end

  # The repository answers from here on; with a block, what it gives for git's answer goes.
  def serve(repo = REPO, &change)
    stub_request(:post, "#{repo}.git/git-upload-pack").to_return do |request|
      answer = upload_pack(repository(repo), request.body)
      { status: 200, headers: { "Content-Type" => "application/x-git-upload-pack-result" }, body: change ? change.call(answer) : answer }
    end
  end

  # A pack made by hand of objects ([ kind, text ]), for what git would not write.
  def pack_of(*objects)
    signed([ "PACK", 2, objects.size ].pack("a4NN") + objects.map { |kind, text| header_of(kind, text.bytesize) + Zlib::Deflate.deflate(text) }.join.b + "\0" * 20)
  end

  def signed(pack) = pack.byteslice(0...-20).then { it + [ OpenSSL::Digest.hexdigest("SHA1", it) ].pack("H*") }

  # Git's answer with that pack in it.
  def answer_with(pack)
    [ "000dpackfile\n", *pack.scan(/.{1,60000}/mn).map { format("%04x\x01", it.bytesize + 5).b + it }, "0000" ].join.b
  end

  def header_of(kind, size)
    bytes = [ Extension::Commit::Pack::KINDS.key(kind) << 4 | size & 15 ]
    size >>= 4
    while size.positive?
      bytes[-1] |= 128
      bytes << (size & 127)
      size >>= 7
    end
    bytes.pack("C*")
  end

  def upload_pack(work, question)
    answer, status = Open3.capture2(ENVIRONMENT.merge("GIT_PROTOCOL" => "version=2"), "git", "-c", "uploadpack.allowFilter=true", "upload-pack", "--stateless-rpc", work.to_s, stdin_data: question, binmode: true, err: File::NULL)
    status.success? ? answer : raise("git upload-pack failed")
  end
end
