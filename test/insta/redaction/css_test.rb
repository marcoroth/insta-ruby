# frozen_string_literal: true

require_relative "../../test_helper"
require "json"
require "open3"
require "rbconfig"

class RedactionCSSTest < Minitest::Spec
  def serialize(value, redact: nil, serializer: :to_s)
    Insta::Redaction::Serializer.serialize(value, serializer: serializer, redact: redact)
  end

  def css(...) = Insta.css(...)

  test "redacts attributes" do
    html = %(<meta content="abc" name="csrf-token"><meta name="description" content="Hi">)

    assert_equal %(<meta content="[token]" name="csrf-token"><meta name="description" content="Hi">),
                 serialize(html, redact: { css('meta[name="csrf-token"]', attribute: "content") => "[token]" })
  end

  test "redacts the content of every matching element" do
    assert_equal "<time>[time]</time><p><time>[time]</time></p>",
                 serialize("<time>10:00</time><p><time><b>11</b>:00</time></p>", redact: { css("time") => "[time]" })
  end

  test "accepts the attribute as a symbol and ignores elements without it" do
    assert_equal %(<a href="[url]">x</a><a>y</a>), serialize(%(<a href="/1">x</a><a>y</a>), redact: { css("a", attribute: :href) => "[url]" })
  end

  test "passes the current value to procs" do
    redact = { css("a", attribute: "href") => ->(href) { href.sub(/\d+/, "[id]") }, css("a") => lambda(&:upcase) }

    assert_equal %(<a href="/users/[id]">ADA</a>), serialize(%(<a href="/users/42">Ada</a>), redact: redact)
  end

  test "escapes the replacement" do
    assert_equal %(<p title="&quot;">&lt;b&gt;</p>), serialize(%(<p title="x">y</p>), redact: { css("p") => "<b>", css("p", attribute: "title") => '"' })
  end

  test "keeps partial markup like table rows" do
    assert_equal "<tr><td>[id]</td></tr>", serialize("<tr><td>1</td></tr>", redact: { css("td") => "[id]" })
  end

  test "redacts inside of templates" do
    html = %(<turbo-stream action="append"><template><p id="message_1">Hi</p></template></turbo-stream>)

    assert_equal html.sub("message_1", "[id]"), serialize(html, redact: { css("p", attribute: "id") => "[id]" })
  end

  test "keeps the doctype, html, head, and body of full pages" do
    html = "<!DOCTYPE html>\n<html lang=\"en\"><head><title>1</title></head><body class=\"a\"><p>é</p></body></html>"

    assert_equal %(<!DOCTYPE html><html lang="en"><head><title>[title]</title></head><body class="a"><p>é</p></body></html>),
                 serialize(html, redact: { css("title") => "[title]" })
    assert_includes serialize(%(<body class="a"><p>1</p></body>), redact: { css("p") => "[p]" }), %(<body class="a"><p>[p]</p></body>)
  end

  test "treats binary strings as UTF-8" do
    assert_equal "<p>é</p><i>[i]</i>", serialize("<p>é</p><i>1</i>".b, redact: { css("i") => "[i]" })
  end

  test "leaves the markup untouched when nothing matches" do
    html = "<input disabled><P>a < b"

    assert_equal html, serialize(html, redact: { css(".missing") => "x", css("input", attribute: "value") => "x" })
    assert_equal "a < b", serialize("a < b", redact: { css("p") => "x" })
  end

  test "redacts before serializing, with every serializer" do
    redact = { css("p", attribute: "id") => "[id]" }

    assert_equal %(<p id="[id]">x</p>).inspect, serialize(%(<p id="1">x</p>), serializer: :inspect, redact: redact)
    assert_equal %(<p id="[id]">x</p>), JSON.parse(serialize(%(<p id="1">x</p>), serializer: :json, redact: redact))
  end

  test "redacts objects that render to HTML" do
    component = Class.new { def to_s = %(<p id="1">x</p>) }.new
    redact = { css("p", attribute: "id") => "[id]" }

    assert_equal %(<p id="[id]">x</p>), serialize(component, redact: redact)
    assert_raises(ArgumentError) { serialize(component, serializer: :inspect, redact: redact) }
  end

  test "combines with patterns" do
    assert_equal %(<p id="[id]">[n]</p>), serialize(%(<p id="1">2</p>), redact: { /\d+/ => "[n]", css("p", attribute: "id") => "[id]" })
  end

  test "the first matching redaction wins" do
    assert_equal "<p>[first]</p>", serialize("<p>1</p>", redact: { css("p") => "[first]", css("p:first-child") => "[second]" })
  end

  test "removes elements and attributes" do
    html = %(<div><script>1</script><input value="1"><meta name="a"><p>x</p></div>)
    redact = { css("script") => :remove, css("meta") => :remove, css("input", attribute: "value") => :remove }

    assert_equal "<div><input><p>x</p></div>", serialize(html, redact: redact)
  end

  test "removes nested matches and top-level elements" do
    assert_equal "<p>x</p>", serialize("<div>1<div>2</div></div><p>x</p>", redact: { css("div") => :remove })
    assert_equal "", serialize("<p>x</p>", redact: { css("p") => :remove })
  end

  test "removes elements after redacting their attributes" do
    redact = { css("a", attribute: "href") => "[url]", css("a") => :remove }

    assert_equal "<p></p>", serialize(%(<p><a href="/1">x</a></p>), redact: redact)
  end

  test "keeps elements for empty strings and doesn't accept nil" do
    assert_equal "<p></p>", serialize("<p>x</p>", redact: { css("p") => "" })
    assert_raises(ArgumentError) { serialize("<p>x</p>", redact: { css("p") => nil }) }
  end

  test "raises for structured data" do
    error = assert_raises(ArgumentError) { serialize({ a: 1 }, serializer: :json, redact: { css("p") => "x" }) }

    assert_includes error.message, %(Insta.css("p"))
  end

  test "raises when redacting the content of an element without content" do
    error = assert_raises(ArgumentError) { serialize(%(<input value="1">), redact: { css("input") => "x" }) }

    assert_includes error.message, "attribute:"
  end

  test "raises for replacements that aren't a String or Proc" do
    assert_raises(ArgumentError) { serialize("<p>1</p>", redact: { css("p") => :sorted }) }
  end

  test "supports global redactions" do
    Insta.configure do |config|
      config.redact({ css("p") => "[every]", css("i") => "[every]" })
      config.redact({ css("p") => "[limited]" }, serializer: :to_s)
      config.redact({ css("b") => "[nope]" }, files: "test/nope/**/*_test.rb")
    end

    assert_equal "<p>[limited]</p><i>[every]</i><b>1</b>", serialize("<p>1</p><i>1</i><b>1</b>")
    assert_equal "<p>[local]</p>", serialize("<p>1</p>", redact: { css("p:first-child") => "[local]" })
    assert_equal({ "a" => "<p>1</p>" }, JSON.parse(serialize({ a: "<p>1</p>" }, serializer: :json)))
    assert_equal "nil", serialize(nil, serializer: :inspect)
  end

  test "works with assert_inline_snapshot" do
    assert_inline_snapshot("<p>1</p>", "<p>[p]</p>", redact: { css("p") => "[p]" })
  end

  test "only needs Nokogiri when a CSS redaction is applied" do
    code = <<~RUBY
      require "insta"
      module Kernel
        alias original_require require
        def require(name) = name == "nokogiri" ? raise(LoadError, "missing") : original_require(name)
      end

      serialize = ->(redact) { Insta::Redaction::Serializer.serialize("<p>1</p>", serializer: :to_s, redact: redact) }
      abort "pattern" unless serialize.call({ /1/ => "x" }) == "<p>x</p>"
      abort "loaded" if defined?(Nokogiri)

      begin
        serialize.call({ Insta.css("p") => "x" })
        abort "no error"
      rescue LoadError => e
        abort e.message unless e.message.include?('gem "nokogiri"')
      end
    RUBY

    _stdout, stderr, status = Open3.capture3(RbConfig.ruby, "-I", File.expand_path("../../../lib", __dir__), "-e", code)

    assert status.success?, stderr
  end
end
