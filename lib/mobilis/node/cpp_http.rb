# frozen_string_literal: true

module Mobilis
  module Node
    class CppHTTP < Mobilis::Base::Node
      attr_reader :port, :publish_port

      def initialize(name, port: 12333, publish_port: true, **args)
        super(name, **args)
        raise ArgumentError, "Invalid HTTP port" unless port.is_a?(Integer) && (1..65535).cover?(port)
        raise ArgumentError, "Invalid service name" unless self.name.match?(/\A[a-z][a-z0-9-]*\z/)

        @port = port
        @publish_port = publish_port
      end

      def to_h
        super.merge(port: port, publish_port: publish_port)
      end
    end
  end
end
