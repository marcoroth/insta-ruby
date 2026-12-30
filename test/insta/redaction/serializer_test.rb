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
