# frozen_string_literal: true

module Insta
  module Redaction
    module Serializer
      #: (untyped, serializer: Symbol, ?redact: Hash[String | Regexp | CSS, untyped]?) -> String
      def self.serialize(value, serializer:, redact: nil)
        selectors, patterns, css = split(redact || {})
        global_selectors, global_patterns, global_css = split(configured_redactions(serializer))

        if value.is_a?(Hash) || value.is_a?(Array)
          raise ArgumentError, "Redacting with #{css.keys.first.inspect} requires HTML, got #{value.class}." if css.any?

          selectors = merge(selectors, global_selectors)
        end

        value = Applicator.apply(value, selectors)
        value = redact_html(value, css, global_css, serializer) unless css.empty? && global_css.empty?
        text = Serializers.serialize(serializer, value)

        merge(patterns, global_patterns).each do |pattern, replacement|
          text = redact_pattern(text, pattern, replacement)
        end

        text
      end

      #: (Symbol) -> Hash[String | Regexp | CSS, untyped]
      def self.configured_redactions(serializer)
        rules = Insta.configuration.redactions
        paths = rules.any?(&:limited_to_files?) ? caller_paths : [] #: Array[String]
        matching = rules.select { |rule| rule.applies_to?(serializer: serializer, paths: paths) }
        limited, general = matching.partition(&:limited?)

        result = {} #: Hash[String | Regexp | CSS, untyped]
        [*limited.reverse, *general.reverse].each { |rule| result = merge(result, rule.redactions) }
        result
      end

      #: () -> Array[String]
      def self.caller_paths
        (caller_locations || []).filter_map(&:absolute_path).uniq
      end

      #: [K] (Hash[K, untyped], Hash[K, untyped]) -> Hash[K, untyped]
      def self.merge(preferred, other)
        preferred.merge(other) { |_key, value, _other| value }
      end

      #: (Hash[String | Regexp | CSS, untyped]) -> [Hash[String, untyped], Hash[Regexp, untyped], Hash[CSS, untyped]]
      def self.split(redactions)
        selectors = {} #: Hash[String, untyped]
        patterns = {} #: Hash[Regexp, untyped]
        css = {} #: Hash[CSS, untyped]

        redactions.each do |key, replacement|
          case key
          when Regexp then patterns[key] = replacement
          when CSS then css[key] = replacement
          else selectors[key] = replacement
          end
        end

        [selectors, patterns, css]
      end

      #: (untyped, Hash[CSS, untyped], Hash[CSS, untyped], Symbol) -> untyped
      def self.redact_html(value, css, global_css, serializer)
        return HTML.redact(value, merge(css, global_css)) if value.is_a?(String)
        return HTML.redact(value.to_s, merge(css, global_css)) if serializer == :to_s && !value.is_a?(Hash) && !value.is_a?(Array)
        return value if css.empty?

        raise ArgumentError, "Redacting with #{css.keys.first.inspect} requires a String, got #{value.class}. Call `to_s` on it first."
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

      private_class_method :configured_redactions, :caller_paths, :merge, :split, :redact_html, :redact_pattern
    end
  end
end
