# frozen_string_literal: true

require_relative "../../test_helper"
require "json"
require "open3"
require "rbconfig"

class RedactionSerializerTest < Minitest::Spec
  HTML = <<~HTML
    <meta name="csrf-token" content="aB3/x+Zz==">
    <link rel="stylesheet" href="/assets/application-8b441ae0.css">
    <script src="/assets/application-3f2b9a10.js"></script>
  HTML

  REDACT = {
    /(?<=name="csrf-token" content=")[^"]*/ => "[token]",
    /-\h{8,64}(?=\.(?:css|js))/ => "-[digest]",
  }.freeze

  REDACTED = <<~HTML
    <meta name="csrf-token" content="[token]">
    <link rel="stylesheet" href="/assets/application-[digest].css">
    <script src="/assets/application-[digest].js"></script>
  HTML

  def serialize(value, redact:, serializer: :to_s)
    Insta::Redaction::Serializer.serialize(value, serializer: serializer, redact: redact)
  end

  test "serializes without redactions" do
    assert_equal HTML, serialize(HTML, redact: nil)
    assert_equal HTML, serialize(HTML, redact: {})
  end

  test "redacts every match of a pattern in text" do
    assert_equal REDACTED, serialize(HTML, redact: REDACT)
  end

  test "does not modify the original value" do
    value = +"id: 123"

    serialize(value, redact: { /\d+/ => "[id]" })

    assert_equal "id: 123", value
  end

  test "supports capture groups and procs as replacements" do
    assert_equal "id=[id]", serialize("id=123", redact: { /(id=)\d+/ => '\1[id]' })
    assert_equal "id=***", serialize("id=123", redact: { /\d+/ => ->(match) { "*" * match.length } })
  end

  test "applies patterns in order" do
    assert_equal "c", serialize("a", redact: { /a/ => "b", /b/ => "c" })
  end

  test "redacts objects that render to text" do
    component = Class.new { def to_s = %(<div id="component-42"></div>) }.new

    assert_equal %(<div id="component-[id]"></div>), serialize(component, redact: { /(?<=component-)\d+/ => "[id]" })
  end

  test "combines selectors and patterns" do
    result = serialize(
      { "id" => 1, "url" => "/users/99" },
      serializer: :json,
      redact: { ".id" => "[id]", %r{(?<=/users/)\d+} => "[user]" }
    )

    assert_equal({ "id" => "[id]", "url" => "/users/[user]" }, JSON.parse(result))
  end

  test "selectors still require structured data" do
    error = assert_raises(ArgumentError) { serialize("text", redact: { ".id" => "[id]", /text/ => "x" }) }

    assert_includes error.message, "Regexp"
  end

  test "raises for replacements that can't be used with a pattern" do
    assert_raises(ArgumentError) { serialize("text", redact: { /text/ => :sorted }) }
  end

  test "applies globally configured patterns" do
    Insta.configure { |config| config.redact(REDACT) }

    assert_equal REDACTED, serialize(HTML, redact: nil)
    assert_inline_snapshot(HTML, REDACTED)
  end

  test "applies globally configured selectors to structured data only" do
    Insta.configure { |config| config.redact({ ".**.id" => "[id]" }) }

    assert_equal({ "user" => { "id" => "[id]" } }, JSON.parse(serialize({ "user" => { "id" => 1 } }, serializer: :json, redact: nil)))
    assert_equal "id: 1", serialize("id: 1", redact: nil)
  end

  test "combines global and local redactions" do
    Insta.configure { |config| config.redact({ /\d+/ => "[number]" }) }

    assert_equal "[name] [number]", serialize("Ada 42", redact: { /Ada/ => "[name]" })
  end

  test "local redactions take precedence over global ones" do
    Insta.configure { |config| config.redact({ ".**.id" => "[global]", /\d+/ => "[global]" }) }

    assert_equal({ "id" => "[local]" }, JSON.parse(serialize({ "id" => "a" }, serializer: :json, redact: { ".id" => "[local]" })))
    assert_equal "[local]", serialize("42", redact: { /\d+/ => "[local]" })
    assert_equal "[local]", serialize("42", redact: { /42/ => "[local]" })
  end

  test "limits redactions to test files matching a glob" do
    Insta.configure do |config|
      config.redact({ /a/ => "[a]" }, files: "test/insta/redaction/**/*_test.rb")
      config.redact({ /b/ => "[b]" }, files: ["test/nope/**/*_test.rb", "./test/insta/{redaction,other}/*_test.rb"])
      config.redact({ /c/ => "[c]" }, files: __FILE__.sub("serializer_test", "other_test"))
      config.redact({ /d/ => "[d]" }, files: "test/*_test.rb")
    end

    assert_equal "[a] [b] c d", serialize("a b c d", redact: nil)
  end

  test "limits redactions to serializers" do
    Insta.configure do |config|
      config.redact({ /a/ => "[a]" }, serializer: :to_s)
      config.redact({ /b/ => "[b]" }, serializer: [:inspect, :json])
    end

    assert_equal "[a] b", serialize("a b", redact: nil)
    assert_equal '"a [b]"', serialize("a b", serializer: :inspect, redact: nil)
  end

  test "requires both the files and the serializer to match" do
    Insta.configure do |config|
      config.redact({ /a/ => "[a]" }, files: "test/insta/**/*_test.rb", serializer: :to_s)
      config.redact({ /b/ => "[b]" }, files: "test/insta/**/*_test.rb", serializer: :json)
      config.redact({ /c/ => "[c]" }, files: "test/nope/**/*_test.rb", serializer: :to_s)
    end

    assert_equal "[a] b c", serialize("a b c", redact: nil)
  end

  test "limits redactions to the default serializer of assertions" do
    Insta.configure do |config|
      config.default_serializer = :inspect
      config.redact({ /\d+/ => "[id]" }, serializer: :inspect)
    end

    assert_inline_snapshot("id: 1", '"id: [id]"')
    assert_inline_snapshot("id: 1", "id: 1", serializer: :to_s)
  end

  test "serializer redactions take precedence over ones for every serializer" do
    Insta.configure do |config|
      config.redact({ /\d+/ => "[limited]" }, serializer: :to_s)
      config.redact({ /\d+/ => "[every]" })
    end

    assert_equal "[limited]", serialize("42", redact: nil)
  end

  test "file redactions take precedence over ones for every file" do
    Insta.configure do |config|
      config.redact({ /\d+/ => "[file]" }, files: "test/insta/**/*_test.rb")
      config.redact({ /\d+/ => "[every]" })
    end

    assert_equal "[file]", serialize("42", redact: nil)
    assert_equal "[local]", serialize("42", redact: { /\d+/ => "[local]" })
  end

  test "later redactions take precedence over earlier ones" do
    Insta.configure do |config|
      config.redact({ /\d+/ => "[first]" })
      config.redact({ /\d+/ => "[second]" })
    end

    assert_equal "[second]", serialize("42", redact: nil)
  end

  test "works with assert_inline_snapshot" do
    assert_inline_snapshot(HTML, REDACTED, redact: REDACT)
  end

  test "works with the RSpec inline matcher" do
    code = <<~'RUBY'
      require "rspec/core"
      require "insta/rspec"

      matcher = Insta::RSpec::Matchers::MatchInlineSnapshot.new("id: [id]", redact: { /\d+/ => "[id]" })
      abort matcher.failure_message.to_s unless matcher.matches?("id: 123")
    RUBY

    _stdout, stderr, status = Open3.capture3(RbConfig.ruby, "-I", File.expand_path("../../../lib", __dir__), "-e", code)

    assert status.success?, stderr
  end
end
