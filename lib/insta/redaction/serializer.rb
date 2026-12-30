# frozen_string_literal: true

module Insta
  module Redaction
    module Serializer
      #: (untyped, serializer: Symbol, ?redact: Hash[String | Regexp, untyped]?) -> String
      def self.serialize(value, serializer:, redact: nil)
        selectors = {} #: Hash[String, untyped]
        patterns = {} #: Hash[Regexp, untyped]

        redact&.each do |key, replacement|
          if key.is_a?(Regexp)
            patterns[key] = replacement
          else
            selectors[key] = replacement
          end
        end

        text = Serializers.serialize(serializer, Applicator.apply(value, selectors))

        patterns.each { |pattern, replacement| text = redact_pattern(text, pattern, replacement) }

        text
      end

      #: (String, Regexp, untyped) -> String
      def self.redact_pattern(text, pattern, replacement)
        case replacement
        when String
          text.gsub(pattern, replacement)
        when Proc
          text.gsub(pattern) { |match| replacement.call(match).to_s }
        else
          raise ArgumentError,
                "Redacting the pattern #{pattern.inspect} requires a String or Proc, got #{replacement.class}."
        end
      end

      private_class_method :redact_pattern
    end
  end
end
