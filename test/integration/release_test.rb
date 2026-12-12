require "test_helper"

# The preview's deploy check reads /release (ADR-0009 §7): the build's SHA as plain text, outside any session.
class ReleaseTest < ActionDispatch::IntegrationTest
  test "answers the release SHA as plain text and nothing else" do
    with_release_sha("0123456789abcdef0123456789abcdef01234567") do
      get "/release"

      assert_response :success
      assert_equal "text/plain", response.media_type
      assert_equal "0123456789abcdef0123456789abcdef01234567", response.body
    end
  end

  test "says dev when the build carries no release" do
    with_release_sha(nil) do
      get "/release"

      assert_equal "dev", response.body
    end
  end

  test "needs no session, no token and no modern browser" do
    with_release_sha("abc") do
      get "/release", headers: { "User-Agent" => "curl/8.7.1" }

      assert_response :success
      assert_nil response.headers["Set-Cookie"]
    end
  end

  test "leaves /up as Rails' plain health check" do
    get "/up"

    assert_response :success
    refute_equal "dev", response.body
  end

  private
    def with_release_sha(value)
      before = ENV["RELEASE_SHA"]
      value ? ENV["RELEASE_SHA"] = value : ENV.delete("RELEASE_SHA")
      yield
    ensure
      before ? ENV["RELEASE_SHA"] = before : ENV.delete("RELEASE_SHA")
    end
end
