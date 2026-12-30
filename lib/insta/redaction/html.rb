# frozen_string_literal: true

module Insta
  module Redaction
    module HTML
      DOCUMENT = /\A(?:\s|<!--.*?-->)*<(?:!doctype|html|head|body)\b/im #: Regexp
      VOID_ELEMENTS = ["area", "base", "br", "col", "embed", "hr", "img", "input", "link", "meta", "source", "track", "wbr"].freeze #: Array[String]

      #: (String, Hash[CSS, untyped]) -> String
      def self.redact(text, redactions)
        return text if redactions.empty? || !text.include?("<")

        document = parse(text)
        redacted = {} #: Hash[untyped, bool]

        redactions.each do |css, replacement|
          document.css(css.selector).each do |element|
            key = [element.pointer_id, css.attribute]
            next if redacted[key] || (css.attribute && !element.key?(css.attribute))

            redact_element(element, css, replacement)
            redacted[key] = true
          end
        end

        redacted.empty? ? text : document.to_html
      end

      #: (String) -> untyped
      def self.parse(text)
        require "nokogiri"

        text = text.dup.force_encoding(Encoding::UTF_8) if text.encoding == Encoding::BINARY
        html = ::Nokogiri::HTML5 # steep:ignore UnknownConstant

        return html.parse(text) if text.match?(DOCUMENT)

        html::DocumentFragment.new(html::Document.new, text, "template")
      rescue LoadError
        raise LoadError, "Redacting with `Insta.css` requires Nokogiri. Add `gem \"nokogiri\"` to your Gemfile."
      end

      #: (untyped, CSS, untyped) -> void
      def self.redact_element(element, css, replacement)
        attribute = css.attribute

        if replacement == :remove
          attribute ? element.remove_attribute(attribute) : element.remove
        elsif attribute
          element[attribute] = replace(element[attribute], css, replacement)
        elsif VOID_ELEMENTS.include?(element.name)
          raise ArgumentError, "#{css.inspect} matched a <#{element.name}>, which has no content. " \
                               "Use `attribute:` to redact an attribute, or `:remove` to remove the element."
        else
          element.content = replace(element.content, css, replacement)
        end
      end

      #: (String, CSS, untyped) -> String
      def self.replace(value, css, replacement)
        case replacement
        when String then replacement
        when Proc then replacement.call(value).to_s
        else raise ArgumentError, "Redacting #{css.inspect} requires a String, a Proc, or `:remove`, got #{replacement.class}."
        end
      end

      private_class_method :parse, :redact_element, :replace
    end
  end
end
