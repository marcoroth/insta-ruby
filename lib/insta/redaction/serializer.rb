# frozen_string_literal: true

module Insta
  module Redaction
    module Serializer
      #: (untyped, serializer: Symbol, ?redact: Hash[String | Regexp, untyped]?) -> String
      def self.serialize(value, serializer:, redact: nil)
        selectors, patterns = split(redact || {})
        global_selectors, global_patterns = split(configured_redactions(serializer))

        structured = value.is_a?(Hash) || value.is_a?(Array)
        selectors = merge(selectors, global_selectors) if structured

        text = Serializers.serialize(serializer, Applicator.apply(value, selectors))

        merge(patterns, global_patterns).each do |pattern, replacement|
          text = redact_pattern(text, pattern, replacement)
        end

        text
      end

      #: (Symbol) -> Hash[String | Regexp, untyped]
      def self.configured_redactions(serializer)
        rules = Insta.configuration.redactions
        paths = rules.any?(&:limited_to_files?) ? caller_paths : [] #: Array[String]
        matching = rules.select { |rule| rule.applies_to?(serializer: serializer, paths: paths) }
        limited, general = matching.partition(&:limited?)

        result = {} #: Hash[String | Regexp, untyped]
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

      #: (Hash[String | Regexp, untyped]) -> [Hash[String, untyped], Hash[Regexp, untyped]]
      def self.split(redactions)
        selectors = {} #: Hash[String, untyped]
        patterns = {} #: Hash[Regexp, untyped]

        redactions.each do |key, replacement|
          if key.is_a?(Regexp)
            patterns[key] = replacement
          else
            selectors[key] = replacement
          end
        end

        [selectors, patterns]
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

      private_class_method :configured_redactions, :caller_paths, :merge, :split, :redact_pattern
    end
  end
end
