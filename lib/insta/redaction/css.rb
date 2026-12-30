# frozen_string_literal: true

module Insta
  module Redaction
    class CSS
      attr_reader :selector #: String
      attr_reader :attribute #: String?

      #: (String, ?attribute: (String | Symbol)?) -> void
      def initialize(selector, attribute: nil)
        @selector = selector
        @attribute = attribute&.to_s
      end

      #: (untyped) -> bool
      def ==(other)
        other.is_a?(CSS) && selector == other.selector && attribute == other.attribute
      end

      alias eql? ==

      #: () -> Integer
      def hash
        [self.class, selector, attribute].hash
      end

      #: () -> String
      def inspect
        attribute ? "Insta.css(#{selector.inspect}, attribute: #{attribute.inspect})" : "Insta.css(#{selector.inspect})"
      end
    end
  end
end
